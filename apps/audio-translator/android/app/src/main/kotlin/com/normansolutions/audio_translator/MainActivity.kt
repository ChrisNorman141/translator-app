package com.normansolutions.audio_translator

import android.Manifest
import android.app.*
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.os.Build
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

private const val LISTENER = "local_listener"
private const val RESULTS = "local_results"

private fun Context.notification(channel: String, message: String, id: String? = null): Notification {
    val open = Intent(this, MainActivity::class.java)
        .addFlags(Intent.FLAG_ACTIVITY_CLEAR_TOP or Intent.FLAG_ACTIVITY_SINGLE_TOP)
        .putExtra("recording", id)
    val tap = PendingIntent.getActivity(this, id?.hashCode() ?: 0, open,
        PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT)
    val builder = if (Build.VERSION.SDK_INT >= 26) Notification.Builder(this, channel)
                  else Notification.Builder(this)
    return builder.setSmallIcon(android.R.drawable.ic_dialog_info)
        .setContentTitle("Audio Translator").setContentText(message)
        .setVisibility(Notification.VISIBILITY_PRIVATE).setContentIntent(tap)
        .setAutoCancel(id != null).setOngoing(id == null).build()
}

// Keep the signed-in Flutter process eligible for LAN updates when minimised.
// No token is passed to the service or persisted in an intent.
class AlertService : Service() {
    override fun onBind(intent: Intent?) = null
    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        startForeground(1, notification(LISTENER, "Listening for local recording updates"))
        return START_NOT_STICKY
    }
}

class MainActivity : FlutterActivity() {
    private var pending: MethodChannel.Result? = null
    private lateinit var channel: MethodChannel
    private val manager get() = getSystemService(NotificationManager::class.java)

    override fun configureFlutterEngine(engine: FlutterEngine) {
        super.configureFlutterEngine(engine)
        if (Build.VERSION.SDK_INT >= 26) {
            manager.createNotificationChannel(NotificationChannel(
                RESULTS, "Completed recordings", NotificationManager.IMPORTANCE_HIGH))
            manager.createNotificationChannel(NotificationChannel(
                LISTENER, "Local connection", NotificationManager.IMPORTANCE_LOW))
        }
        channel = MethodChannel(engine.dartExecutor.binaryMessenger, "translator/local")
        channel.setMethodCallHandler { call, result ->
            when (call.method) {
                "enable" -> {
                    if (Build.VERSION.SDK_INT >= 33 &&
                        checkSelfPermission(Manifest.permission.POST_NOTIFICATIONS) != PackageManager.PERMISSION_GRANTED) {
                        pending = result
                        requestPermissions(arrayOf(Manifest.permission.POST_NOTIFICATIONS), 7001)
                    } else enable(result)
                }
                "disable" -> {
                    stopService(Intent(this, AlertService::class.java))
                    manager.cancelAll()
                    result.success(null)
                }
                "complete" -> {
                    val id = call.arguments as String
                    manager.notify(id, 2, notification(RESULTS, "A recording is ready to review.", id))
                    result.success(null)
                }
                "initial" -> {
                    result.success(intent.getStringExtra("recording"))
                    intent.removeExtra("recording")
                }
                else -> result.notImplemented()
            }
        }
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        intent.getStringExtra("recording")?.let { channel.invokeMethod("open", it) }
    }

    private fun enable(result: MethodChannel.Result) {
        if (!manager.areNotificationsEnabled() || (Build.VERSION.SDK_INT >= 26 &&
            manager.getNotificationChannel(RESULTS).importance == NotificationManager.IMPORTANCE_NONE)) {
            result.error("permission", "Allow completed recordings in Android notification settings.", null)
            return
        }
        try {
            val service = Intent(this, AlertService::class.java)
            if (Build.VERSION.SDK_INT >= 26) startForegroundService(service) else startService(service)
            result.success(null)
        } catch (e: RuntimeException) {
            result.error("listener", "Open the app and enable local alerts again.", null)
        }
    }

    override fun onRequestPermissionsResult(code: Int, permissions: Array<out String>, grants: IntArray) {
        super.onRequestPermissionsResult(code, permissions, grants)
        if (code != 7001) return
        val result = pending ?: return
        pending = null
        if (grants.firstOrNull() == PackageManager.PERMISSION_GRANTED) enable(result)
        else result.error("permission", "Allow notifications in Android settings.", null)
    }

    override fun onDestroy() {
        stopService(Intent(this, AlertService::class.java))
        super.onDestroy()
    }
}
