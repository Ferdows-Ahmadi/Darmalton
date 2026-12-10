package com.darmalton.pharmacy

import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import io.flutter.plugin.common.EventChannel
import android.Manifest
import android.app.NotificationManager
import android.content.Intent
import android.content.pm.PackageManager
import android.os.Build
import com.google.firebase.FirebaseApp
import com.google.firebase.messaging.FirebaseMessaging
import java.util.UUID

class MainActivity : FlutterActivity() {
    private var permissionResult: MethodChannel.Result? = null
    private fun configured(): Boolean = try {
        FirebaseApp.initializeApp(this) != null &&
            packageManager.getPackageInfo("com.google.android.gms", 0) != null
    } catch (_: Exception) { false }
    private fun status(): Map<String, Any> {
        PushState.channels(this)
        val manager = getSystemService(NotificationManager::class.java)
        val permission = Build.VERSION.SDK_INT < 33 || checkSelfPermission(Manifest.permission.POST_NOTIFICATIONS) == PackageManager.PERMISSION_GRANTED
        val channels = Build.VERSION.SDK_INT < 26 || listOf("darmalton_updates", "darmalton_attention")
            .all { manager.getNotificationChannel(it)?.importance != NotificationManager.IMPORTANCE_NONE }
        val permissionDenied = if (Build.VERSION.SDK_INT >= 33) {
            !permission && (PushState.prefs(this).getBoolean("asked", false) ||
                shouldShowRequestPermissionRationale(Manifest.permission.POST_NOTIFICATIONS))
        } else !manager.areNotificationsEnabled()
        return mapOf("configured" to configured(), "allowed" to (permission && manager.areNotificationsEnabled()),
            "channels" to channels, "permissionDenied" to permissionDenied,
            "asked" to (PushState.prefs(this).getBoolean("asked", false) || permissionDenied))
    }
    override fun configureFlutterEngine(engine: FlutterEngine) {
        super.configureFlutterEngine(engine)
        MethodChannel(engine.dartExecutor.binaryMessenger, "darmalton/mail")
            .setMethodCallHandler { call, result ->
                if (call.method != "openInbox") { result.notImplemented(); return@setMethodCallHandler }
                try {
                    startActivity(Intent.makeMainSelectorActivity(Intent.ACTION_MAIN, Intent.CATEGORY_APP_EMAIL))
                    result.success(true)
                } catch (_: android.content.ActivityNotFoundException) { result.success(false) }
            }
        MethodChannel(engine.dartExecutor.binaryMessenger, "darmalton/share")
            .setMethodCallHandler { call, result ->
                if (call.method != "pack") { result.notImplemented(); return@setMethodCallHandler }
                val text = call.arguments as? String
                if (text.isNullOrBlank()) { result.error("EMPTY", "No pack selected", null); return@setMethodCallHandler }
                try {
                    val intent = Intent(Intent.ACTION_SEND).apply { type = "text/plain"; putExtra(Intent.EXTRA_TEXT, text) }
                    startActivity(Intent.createChooser(intent, null))
                    result.success(null)
                } catch (_: android.content.ActivityNotFoundException) { result.error("UNAVAILABLE", "Sharing unavailable", null) }
            }
        EventChannel(engine.dartExecutor.binaryMessenger, "darmalton/push_events")
            .setStreamHandler(object : EventChannel.StreamHandler {
                override fun onListen(arguments: Any?, events: EventChannel.EventSink?) { PushState.sink = events }
                override fun onCancel(arguments: Any?) { PushState.sink = null }
            })
        MethodChannel(engine.dartExecutor.binaryMessenger, "darmalton/push")
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "status" -> result.success(status())
                    "identity" -> {
                        val prefs = PushState.prefs(this)
                        val id = prefs.getString("installation", null) ?: UUID.randomUUID().toString()
                        val secret = prefs.getString("secret", null) ?: UUID.randomUUID().toString() + UUID.randomUUID().toString()
                        prefs.edit().putString("installation", id).putString("secret", secret).commit()
                        result.success(mapOf("installation_id" to id, "secret" to secret,
                            "binding" to prefs.getString("binding", null), "owner" to prefs.getString("owner", null)))
                    }
                    "bind" -> {
                        PushState.prefs(this).edit().putString("binding", call.argument<String>("binding"))
                            .putString("owner", call.argument<String>("owner"))
                            .putString("language", call.argument<String>("language") ?: "fa").commit()
                        PushState.channels(this)
                        result.success(null)
                    }
                    "token" -> {
                        if (!configured()) result.error("unavailable", "Push configuration unavailable", null)
                        else {
                            FirebaseMessaging.getInstance().isAutoInitEnabled = true
                            FirebaseMessaging.getInstance().token.addOnCompleteListener {
                                if (it.isSuccessful) result.success(it.result)
                                else result.error("unavailable", "Push service unavailable", null)
                            }
                        }
                    }
                    "clear" -> { PushState.clear(this); result.success(null) }
                    "deleteToken" -> {
                        PushState.clear(this)
                        if (!configured()) result.success(null)
                        else {
                            FirebaseMessaging.getInstance().isAutoInitEnabled = false
                            FirebaseMessaging.getInstance().deleteToken().addOnCompleteListener { result.success(null) }
                        }
                    }
                    "requestPermission" -> {
                        if (Build.VERSION.SDK_INT >= 33 && permissionResult == null) {
                            permissionResult = result
                            PushState.prefs(this).edit().putBoolean("asked", true).commit()
                            requestPermissions(arrayOf(Manifest.permission.POST_NOTIFICATIONS), 701)
                        } else {
                            if (Build.VERSION.SDK_INT < 33 && !getSystemService(NotificationManager::class.java).areNotificationsEnabled()) {
                                PushState.prefs(this).edit().putBoolean("asked", true).commit()
                                startActivity(Intent("android.settings.APP_NOTIFICATION_SETTINGS")
                                    .putExtra("android.provider.extra.APP_PACKAGE", packageName))
                            }
                            result.success(status())
                        }
                    }
                    "settings" -> {
                        startActivity(Intent("android.settings.APP_NOTIFICATION_SETTINGS")
                            .putExtra("android.provider.extra.APP_PACKAGE", packageName))
                        result.success(null)
                    }
                    "initialTap" -> {
                        result.success(tapData(intent))
                        intent.removeExtra("notification_id")
                        intent.removeExtra("binding")
                    }
                    else -> result.notImplemented()
                }
            }
    }
    private fun tapData(intent: Intent): Map<String, String>? {
        val id = intent.getStringExtra("notification_id") ?: return null
        val binding = intent.getStringExtra("binding") ?: return null
        return mapOf("type" to "tap", "notification_id" to id, "binding" to binding)
    }
    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
        tapData(intent)?.let { PushState.emit(it) }
    }
    override fun onResume() { super.onResume(); PushState.foreground = true }
    override fun onPause() { PushState.foreground = false; super.onPause() }
    override fun onDestroy() { PushState.foreground = false; PushState.sink = null; super.onDestroy() }
    override fun onRequestPermissionsResult(code: Int, permissions: Array<out String>, results: IntArray) {
        super.onRequestPermissionsResult(code, permissions, results)
        if (code == 701) { permissionResult?.success(status()); permissionResult = null }
    }
}
