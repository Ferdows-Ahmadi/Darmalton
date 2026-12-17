package com.darmalton.courier

import android.Manifest
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.location.LocationManager
import android.os.Build
import android.view.WindowManager
import androidx.core.app.NotificationCompat
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import io.flutter.plugin.common.MethodCall
import java.net.URI
import java.util.concurrent.Executors

internal fun Context.permission(p: String) =
    checkSelfPermission(p) == PackageManager.PERMISSION_GRANTED

internal fun Context.notificationsAllowed(): Boolean =
    (Build.VERSION.SDK_INT < 33 || permission(Manifest.permission.POST_NOTIFICATIONS)) &&
        getSystemService(NotificationManager::class.java).areNotificationsEnabled()

internal fun Context.locationAllowed() = permission(Manifest.permission.ACCESS_COARSE_LOCATION) ||
    permission(Manifest.permission.ACCESS_FINE_LOCATION)

internal fun Context.notice(text: String, active: Boolean): android.app.Notification {
    val channel = if (active) "active-route" else "delivery-updates"
    val manager = getSystemService(NotificationManager::class.java)
    if (Build.VERSION.SDK_INT >= 26) {
        manager.createNotificationChannel(NotificationChannel(
            channel,"Darmalton Courier",if (active) NotificationManager.IMPORTANCE_LOW else NotificationManager.IMPORTANCE_DEFAULT))
    }
    val open = PendingIntent.getActivity(this, 0, Intent(this, MainActivity::class.java),
        PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT)
    return NotificationCompat.Builder(this,channel).setSmallIcon(R.drawable.ic_route)
        .setContentTitle("Darmalton Courier").setContentText(text).setContentIntent(open)
        .setVisibility(NotificationCompat.VISIBILITY_PRIVATE)
        .setForegroundServiceBehavior(NotificationCompat.FOREGROUND_SERVICE_IMMEDIATE)
        .setOnlyAlertOnce(active).setOngoing(active).setAutoCancel(!active).build()
}

class MainActivity : FlutterActivity() {
    private val worker = Executors.newSingleThreadExecutor()
    private var pending: MethodChannel.Result? = null
    private var askingLocation = false

    private fun halt() {
        RouteService.requested = null
        stopService(Intent(this, RouteService::class.java))
    }
    private fun checkPermission(): String {
        if (!notificationsAllowed()) return "notification"
        if (!askingLocation) return "ready"
        if (!locationAllowed()) return "denied"
        val manager = getSystemService(LocationManager::class.java)
        if (manager.getProviders(true).none { it == "gps" || it == "network" }) return "disabled"
        return "ready"
    }
    override fun onRequestPermissionsResult(code: Int, permissions: Array<out String>, results: IntArray) {
        super.onRequestPermissionsResult(code, permissions, results)
        if (code == 909) { pending?.success(checkPermission()); pending = null }
    }
    override fun configureFlutterEngine(engine: FlutterEngine) {
        super.configureFlutterEngine(engine)
        window.addFlags(WindowManager.LayoutParams.FLAG_SECURE)
        MethodChannel(engine.dartExecutor.binaryMessenger, "com.darmalton.courier/route")
            .setMethodCallHandler(::handle)
    }
    private fun handle(call: MethodCall, result: MethodChannel.Result) {
        val current = Session.active
        try {
            when (call.method) {
                "readTheme" -> result.success(
                    getSharedPreferences("ui", MODE_PRIVATE).getString("theme", null)
                )
                "saveTheme" -> {
                    val theme = call.argument<String>("theme")
                    require(theme in listOf("system", "dark", "light"))
                    getSharedPreferences("ui", MODE_PRIVATE).edit().putString("theme", theme).apply()
                    result.success(null)
                }
                "readRetry", "saveRetry" -> {
                    require(current != null)
                    val scope = requireNotNull(call.argument<String>("scope"))
                    val payload = call.argument<String>("value")
                    val read = call.method == "readRetry"
                    worker.execute {
                        try {
                            check(current === Session.active)
                            val value = RecoveryStore(applicationContext).update(scope, payload, read)
                            runOnUiThread {
                                if (current !== Session.active) result.error("ended", null, null)
                                else result.success(value)
                            }
                        } catch (_: Exception) {
                            runOnUiThread { result.error("storage", null, null) }
                        }
                    }
                }
                "readLanguage" -> result.success(
                    getSharedPreferences("ui", MODE_PRIVATE).getString("language", null)
                )
                "saveLanguage" -> {
                    val code = call.argument<String>("language")
                    require(code == "fa" || code == "ps" || code == "en")
                    getSharedPreferences("ui", MODE_PRIVATE).edit().putString("language", code).apply()
                    result.success(null)
                }
                "begin", "resume" -> {
                    val root = call.argument<String>("root")!!
                    val uri = URI(root)
                    require(uri.scheme == "https" && uri.host != null && uri.userInfo == null &&
                        uri.path == "/api/v1/" && uri.rawQuery == null && uri.rawFragment == null)
                    val saved = RefreshVault(applicationContext)
                    if (call.method == "begin") halt()
                    Session.changes.execute {
                        try {
                            if (call.method == "resume") {
                                val found = Session.resume(root, saved)
                                runOnUiThread { result.success(found) }
                            } else {
                                val previous = Session.begin(
                                    root, call.argument<String>("access")!!,
                                    call.argument<String>("refresh")!!, saved
                                )
                                runOnUiThread { result.success(null) }
                                if (previous != null) Thread { previous.revoke() }.start()
                            }
                        } catch (_: Exception) {
                            runOnUiThread { result.error("storage", null, null) }
                        }
                    }
                }
                "token" -> worker.execute {
                    try {
                        val token = current?.token() ?: throw Session.Ended()
                        runOnUiThread {
                            if (current !== Session.active) result.error("ended",null,null) else result.success(token)
                        }
                    } catch (_: Session.Ended) { runOnUiThread { result.error("ended",null,null) } }
                    catch (_: Exception) { runOnUiThread { result.error("offline",null,null) } }
                }
                "logout" -> {
                    halt()
                    getSystemService(NotificationManager::class.java).cancel(608)
                    val saved = RefreshVault(applicationContext)
                    Session.changes.execute {
                        try {
                            val previous = Session.forget(saved)
                            runOnUiThread { result.success(null) }
                            if (previous != null) Thread { previous.revoke() }.start()
                        } catch (_: Exception) {
                            runOnUiThread { result.error("storage", null, null) }
                        }
                    }
                }
                "permission" -> {
                    require(current != null && pending == null)
                    askingLocation = call.argument<Boolean>("location") == true
                    val list = mutableListOf<String>()
                    if (!notificationsAllowed() && Build.VERSION.SDK_INT >= 33)
                        list.add(Manifest.permission.POST_NOTIFICATIONS)
                    if (askingLocation && !locationAllowed()) {
                        list.add(Manifest.permission.ACCESS_COARSE_LOCATION)
                        list.add(Manifest.permission.ACCESS_FINE_LOCATION)
                    }
                    if (list.isEmpty()) result.success(checkPermission()) else {
                        pending = result
                        requestPermissions(list.toTypedArray(),909)
                    }
                }
                "start" -> {
                    require(current != null && locationAllowed() && notificationsAllowed() && hasWindowFocus())
                    val id = call.argument<String>("id")!!
                    require(id.matches(Regex("[a-fA-F0-9-]{36}")))
                    val intent = Intent(this, RouteService::class.java).putExtra("id",id)
                        .putExtra("message",call.argument<String>("message"))
                        .putExtra("interval",(call.argument<Int>("interval") ?: 12).coerceIn(10,15))
                    RouteService.requested = id
                    if (Build.VERSION.SDK_INT >= 26) startForegroundService(intent) else startService(intent)
                    result.success(null)
                }
                "stop" -> { halt(); result.success(null) }
                "status" -> result.success(RouteService.status)
                "alert" -> {
                    if (current != null && notificationsAllowed()) {
                        getSystemService(NotificationManager::class.java)
                            .notify(608,notice(call.argument<String>("message")!!,false))
                    }
                    result.success(null)
                }
                else -> result.notImplemented()
            }
        } catch (_: Exception) {
            if (call.method == "permission") pending = null
            if (call.method == "start") halt()
            result.error("unavailable",null,null)
        }
    }
    override fun onDestroy() {
        worker.shutdown()
        super.onDestroy()
    }
}
