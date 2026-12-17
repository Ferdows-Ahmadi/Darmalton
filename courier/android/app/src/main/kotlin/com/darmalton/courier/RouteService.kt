package com.darmalton.courier

import android.app.NotificationManager
import android.app.Service
import android.content.Intent
import android.content.pm.ServiceInfo
import android.location.Location
import android.location.LocationListener
import android.location.LocationManager
import android.os.Build
import android.os.Bundle
import android.os.Handler
import android.os.IBinder
import android.os.Looper
import android.os.SystemClock
import org.json.JSONObject
import java.text.SimpleDateFormat
import java.util.Date
import java.util.Locale
import java.util.TimeZone
import java.util.concurrent.Executors

/** The worker checks a fresh assignment before touching a location provider.
 * No sticky restart, no location queue, no GPS outside an authorized trip. */
class RouteService : Service(), LocationListener {
    companion object {
        @Volatile var requested: String? = null
        @Volatile var status: Map<String,Any> = mapOf("state" to "stopped")
    }

    private val handler = Handler(Looper.getMainLooper())
    private val io = Executors.newSingleThreadExecutor()
    private val manager by lazy { getSystemService(LocationManager::class.java) }
    private var current: Location? = null
    private var lastSent = 0L
    private var lastGood = 0L
    private var authorizedAt = 0L
    private var watching = false
    private var attempt = 0
    private var generation = 0
    private lateinit var id: String
    private lateinit var session: Session
    private var delay = 12000L
    private val expire = Runnable {
        // Even a stalled HTTP connection cannot extend an old grant.
        cancelFixes()
        report("stale")
    }

    override fun onBind(intent: Intent?): IBinder? = null

    private fun report(state: String, accuracy: Double? = null) {
        val row = mutableMapOf<String,Any>("id" to id,"state" to state,"last" to lastGood)
        if (accuracy != null) row["accuracy"] = accuracy
        status = row
    }

    private fun cancelFixes() {
        if (watching) runCatching { manager.removeUpdates(this) }
        watching = false
        current = null
    }

    private fun end() {
        generation++
        handler.removeCallbacksAndMessages(null)
        cancelFixes()
        status = mapOf("state" to "stopped")
        stopForeground(STOP_FOREGROUND_REMOVE)
        stopSelf()
    }

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        val key = intent?.getStringExtra("id")
        val user = Session.active
        if (key == null || user == null || key != requested || !locationAllowed() || !notificationsAllowed()) {
            end()
            return START_NOT_STICKY
        }
        generation++
        handler.removeCallbacksAndMessages(null)
        cancelFixes()
        id = key
        session = user
        delay = intent.getIntExtra("interval",12).coerceIn(10,15) * 1000L
        lastGood = 0L
        authorizedAt = 0L
        lastSent = 0L
        attempt = 0
        report("checking")
        try {
            val n = notice(intent.getStringExtra("message") ?: "Location sharing",true)
            if (Build.VERSION.SDK_INT >= 29) startForeground(607,n,ServiceInfo.FOREGROUND_SERVICE_TYPE_LOCATION)
            else startForeground(607,n)
            cycle()
        } catch (_:Exception) { end() }
        return START_NOT_STICKY
    }

    override fun onDestroy() {
        generation++
        cancelFixes()
        handler.removeCallbacksAndMessages(null)
        io.shutdownNow()
        status = mapOf("state" to "stopped")
        super.onDestroy()
    }

    private fun permitted(): Boolean {
        if (id != requested || Session.active !== session || !notificationsAllowed() || !locationAllowed()) return false
        if (Build.VERSION.SDK_INT >= 26 &&
            getSystemService(NotificationManager::class.java).getNotificationChannel("active-route")?.importance == 0) return false
        return true
    }

    @android.annotation.SuppressLint("MissingPermission")
    private fun listen() {
        if (!permitted()) return end()
        val enabled = manager.getProviders(true)
        for (provider in listOf(LocationManager.GPS_PROVIDER, LocationManager.NETWORK_PROVIDER)) {
            if (!enabled.contains(provider) ||
                (provider == LocationManager.GPS_PROVIDER && !permission(android.Manifest.permission.ACCESS_FINE_LOCATION))) continue
            try {
                manager.requestLocationUpdates(provider,delay,0f,this,Looper.getMainLooper())
                watching = true
            } catch (_: SecurityException) { return end() }
            catch (_: IllegalArgumentException) { /* Recheck on next cycle. */ }
        }
        report(if (watching) "waiting" else "disabled")
    }

    override fun onLocationChanged(fix: Location) {
        if (!watching) return
        if (!permitted()) return end()
        @Suppress("DEPRECATION")
        if (!fix.hasAccuracy() || !RoutePolicy.usable(fix.isFromMockProvider, fix.accuracy,
            fix.elapsedRealtimeNanos, lastSent, current?.elapsedRealtimeNanos ?: 0)) return
        current = fix
    }
    override fun onProviderDisabled(provider: String) {
        if (!watching) return
        cancelFixes()
        if (permitted()) listen() else end()
    }
    override fun onProviderEnabled(provider: String) = Unit
    @Deprecated("Legacy platform callback")
    override fun onStatusChanged(provider: String?, status: Int, extras: Bundle?) = Unit

    private fun cycle() {
        if (!permitted()) return end()
        val tick = SystemClock.elapsedRealtime()
        if (tick - authorizedAt >= RoutePolicy.leaseMillis) cancelFixes()
        val fix = current?.takeIf { watching && RoutePolicy.fresh(tick, it.elapsedRealtimeNanos) }
        current = null
        if (fix != null) lastSent = fix.elapsedRealtimeNanos
        val version = generation
        val owner = session
        val key = id
        io.execute {
            if (requested != key || Session.active !== owner) return@execute
            try {
                val path = "$key/"
                val ok = if (fix == null) {
                    val r = owner.request(path)
                    if (r.status != 200) throw java.io.IOException()
                    if (!RoutePolicy.active(key, r.json.optString("id"), r.json.optString("state"),
                        !r.json.isNull("started_at"))) throw Session.Ended()
                    true
                } else {
                    val format = SimpleDateFormat("yyyy-MM-dd'T'HH:mm:ss.SSS'Z'",Locale.US)
                    format.timeZone = TimeZone.getTimeZone("UTC")
                    val payload = JSONObject().put("latitude",RoutePolicy.rounded(fix.latitude,6))
                        .put("longitude",RoutePolicy.rounded(fix.longitude,6))
                        .put("accuracy",RoutePolicy.rounded(fix.accuracy.toDouble(),1))
                        .put("recorded_at",format.format(Date(fix.time)))
                    val r = owner.request(path+"location/",payload)
                    if (r.status != 200 && r.status != 400) throw java.io.IOException()
                    r.status == 200 && !r.json.optBoolean("stale",false)
                }
                handler.post {
                    if (version != generation) return@post
                    if (!permitted()) return@post end()
                    attempt = 0
                    handler.removeCallbacks(expire)
                    if (ok) {
                        authorizedAt = SystemClock.elapsedRealtime()
                        handler.postDelayed(expire, RoutePolicy.leaseMillis)
                    }
                    if (!ok) { cancelFixes(); report("stale") }
                    else if (fix == null) {
                        if (!watching) listen() else report("waiting")
                    } else {
                        lastGood = fix.time
                        report("live",fix.accuracy.toDouble())
                    }
                    schedule(tick,delay)
                }
            } catch (_: Session.Ended) {
                handler.post { if (generation == version) end() }
            } catch (_: Exception) {
                handler.post {
                    if (version != generation) return@post
                    // Stop collecting immediately. Only retry a non-location
                    // authorization check until the server becomes reachable.
                    cancelFixes()
                    report("offline")
                    attempt++
                    handler.removeCallbacks(expire)
                    val wait = RoutePolicy.retryMillis(delay, attempt)
                    if (wait == null) end() else schedule(tick, wait)
                }
            }
        }
    }

    private fun schedule(tick: Long, interval: Long) {
        val elapsed = SystemClock.elapsedRealtime()-tick
        handler.postDelayed({ cycle() }, (interval-elapsed).coerceAtLeast(1000))
    }
}
