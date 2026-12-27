package com.example.teploservice_flutter

import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.Intent
import android.os.Build
import androidx.core.app.NotificationCompat
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    private var installer: PulseApkInstaller? = null
    private var notifications: MethodChannel? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        installer = PulseApkInstaller(this, flutterEngine.dartExecutor.binaryMessenger)
        val manager = getSystemService(NOTIFICATION_SERVICE) as NotificationManager
        val channelId = "pulse_alerts"
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            manager.createNotificationChannel(
                NotificationChannel(channelId, "Уведомления Pulse", NotificationManager.IMPORTANCE_HIGH)
            )
        }
        notifications = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "pulse/notifications")
        notifications?.setMethodCallHandler { call, result ->
            when (call.method) {
                "session" -> result.success(null)
                "clear" -> {
                    manager.cancelAll()
                    result.success(null)
                }
                "show" -> {
                    val id = call.argument<String>("id") ?: return@setMethodCallHandler result.success(null)
                    if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.N && !manager.areNotificationsEnabled()) {
                        return@setMethodCallHandler result.success(null)
                    }
                    // Firebase stores foreground messages too. Its plugin handles the
                    // tap using this ID even if the process has since been killed.
                    val intent = Intent(this, MainActivity::class.java)
                        .setAction("pulse.alert.$id")
                        .addFlags(Intent.FLAG_ACTIVITY_CLEAR_TOP or Intent.FLAG_ACTIVITY_SINGLE_TOP)
                        .putExtra("google.message_id", id)
                    val launch = PendingIntent.getActivity(this, 0, intent,
                        PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT)
                    val alert = NotificationCompat.Builder(this, channelId)
                        .setSmallIcon(R.drawable.ic_pulse_notification)
                        .setContentTitle(call.argument<String>("title") ?: "Pulse")
                        .setContentText(call.argument<String>("body"))
                        .setPriority(NotificationCompat.PRIORITY_HIGH)
                        .setDefaults(NotificationCompat.DEFAULT_ALL)
                        .setVisibility(NotificationCompat.VISIBILITY_PRIVATE)
                        .setContentIntent(launch)
                        .setAutoCancel(true)
                        .build()
                    try {
                        manager.notify(id, 0, alert)
                        result.success(null)
                    } catch (_: SecurityException) {
                        result.error("fcm_denied", null, null)
                    }
                }
                else -> result.notImplemented()
            }
        }
    }

    @Deprecated("FlutterActivity dispatches permission settings through this callback")
    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        if (installer?.onSettingsResult(requestCode) == true) return
        super.onActivityResult(requestCode, resultCode, data)
    }

    override fun cleanUpFlutterEngine(flutterEngine: FlutterEngine) {
        notifications?.setMethodCallHandler(null)
        notifications = null
        installer?.dispose()
        installer = null
        super.cleanUpFlutterEngine(flutterEngine)
    }
}
