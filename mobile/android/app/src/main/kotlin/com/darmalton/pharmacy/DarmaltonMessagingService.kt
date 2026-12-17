package com.darmalton.pharmacy

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import android.os.Build
import android.os.Handler
import android.os.Looper
import com.google.firebase.messaging.FirebaseMessagingService
import com.google.firebase.messaging.RemoteMessage
import io.flutter.plugin.common.EventChannel

object PushState {
    @Volatile var foreground = false
    var sink: EventChannel.EventSink? = null
    fun prefs(context: Context) = context.getSharedPreferences("darmalton_push", Context.MODE_PRIVATE)
    fun emit(value: Map<String, String>) {
        Handler(Looper.getMainLooper()).post { sink?.success(value) }
    }
    fun channels(context: Context) {
        val manager = context.getSystemService(NotificationManager::class.java)
        val en = prefs(context).getString("language", "fa") == "en"
        if (Build.VERSION.SDK_INT >= 26) {
            listOf(
                Triple("darmalton_updates", if (en) "Order and request updates" else "به‌روزرسانی سفارش و درخواست", NotificationManager.IMPORTANCE_DEFAULT),
                Triple("darmalton_attention", if (en) "Delivery and action needed" else "ارسال و موارد نیازمند توجه", NotificationManager.IMPORTANCE_HIGH)
            ).forEach { (id, name, importance) ->
                manager.createNotificationChannel(NotificationChannel(id, name, importance).apply {
                    lockscreenVisibility = Notification.VISIBILITY_PRIVATE
                })
            }
        }
    }
    @Synchronized fun clear(context: Context) {
        prefs(context).edit().remove("binding").remove("owner").commit()
        context.getSystemService(NotificationManager::class.java).cancelAll()
    }
}

class DarmaltonMessagingService : FirebaseMessagingService() {
    override fun onNewToken(token: String) {
        // Flutter obtains the SDK token; never put it in logs or stream payloads.
        PushState.emit(mapOf("type" to "token_changed"))
    }

    override fun onMessageReceived(message: RemoteMessage) {
        synchronized(PushState) {
            val data = message.data
            val prefs = PushState.prefs(this)
            val binding = prefs.getString("binding", null) ?: return
            val id = data["notification_id"] ?: return
            val seen = prefs.getString("seen", "")!!.split(",").filter { it.isNotEmpty() }
            if (!PushEnvelope.accepts(data, binding, seen)) return
            prefs.edit().putString("seen", (seen.takeLast(127) + id).joinToString(",")).commit()
            // Ignore supplied prose: system alerts remain generic and privacy-safe
            // even when a server message is delayed across language/session changes.
            val (title, body) = PushEnvelope.privacyCopy(prefs.getString("language", "fa"))
            val event = mapOf("type" to "received", "notification_id" to id, "binding" to binding)
            if (PushState.foreground && PushState.sink != null) {
                PushState.emit(event)
                return
            }
            PushState.channels(this)
            val channel = PushEnvelope.channel(data)
            val intent = Intent(this, MainActivity::class.java).apply {
                flags = Intent.FLAG_ACTIVITY_CLEAR_TOP or Intent.FLAG_ACTIVITY_SINGLE_TOP
                putExtra("notification_id", id)
                putExtra("binding", binding)
            }
            val pending = PendingIntent.getActivity(this, id.hashCode(), intent,
                PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE)
            val notification = Notification.Builder(this, channel)
                .setSmallIcon(R.drawable.ic_notification)
                .setContentTitle(title).setContentText(body)
                .setContentIntent(pending).setAutoCancel(true).setOnlyAlertOnce(true)
                .setVisibility(Notification.VISIBILITY_PRIVATE)
                .setPublicVersion(Notification.Builder(this, channel)
                    .setSmallIcon(R.drawable.ic_notification).setContentTitle("Darmalton").build())
                .build()
            getSystemService(NotificationManager::class.java).notify(id, 0, notification)
        }
    }
}
