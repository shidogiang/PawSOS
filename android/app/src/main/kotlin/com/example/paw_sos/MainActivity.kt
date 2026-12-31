package com.example.paw_sos

import android.Manifest
import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.media.AudioAttributes
import android.media.RingtoneManager
import android.os.Build
import android.os.Bundle
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    companion object {
        private const val CHANNEL_NAME = "com.example.paw_sos/device_notifications"
        private const val CHAT_CHANNEL_ID = "paw_sos_chat_channel"
        private const val ALERTS_CHANNEL_ID = "paw_sos_alerts_channel"
        private const val REQ_POST_NOTIFICATIONS = 4102

        private const val EXTRA_FROM_NOTIFICATION = "paw_sos_from_notification"
        private const val EXTRA_REPORT_ID = "paw_sos_report_id"
        private const val EXTRA_SENDER_NAME = "paw_sos_sender_name"
        private const val EXTRA_TYPE = "paw_sos_noti_type"
    }

    private var notificationChannel: MethodChannel? = null
    private var pendingTapPayload: Map<String, String>? = null

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        extractNotificationIntent(intent)?.let { pendingTapPayload = it }
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        createNotificationChannels()

        val channel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, CHANNEL_NAME)
        notificationChannel = channel

        channel.setMethodCallHandler { call, result ->
            when (call.method) {
                "initialize" -> {
                    createNotificationChannels()
                    requestPostNotificationPermissionIfNeeded()
                    val payload = pendingTapPayload
                    pendingTapPayload = null
                    result.success(payload)
                }

                "showNotification" -> {
                    val id = (call.argument<Number>("id")?.toInt())
                        ?: (System.currentTimeMillis() % Int.MAX_VALUE).toInt()
                    val channelId = call.argument<String>("channelId") ?: CHAT_CHANNEL_ID
                    val title = call.argument<String>("title") ?: "Paws SOS"
                    val body = call.argument<String>("body") ?: ""
                    val reportId = call.argument<String>("reportId")
                    val senderName = call.argument<String>("senderName")
                    val type = call.argument<String>("type") ?: "CHAT"

                    val shown = showSystemNotification(
                        id = id,
                        channelId = channelId,
                        title = title,
                        body = body,
                        reportId = reportId,
                        senderName = senderName,
                        type = type,
                    )
                    result.success(shown)
                }

                "cancelNotification" -> {
                    val id = call.argument<Number>("id")?.toInt()
                    if (id != null) {
                        val manager = getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
                        manager.cancel(id)
                    }
                    result.success(true)
                }

                else -> result.notImplemented()
            }
        }
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
        val payload = extractNotificationIntent(intent) ?: return
        val channel = notificationChannel
        if (channel != null) {
            channel.invokeMethod("onNotificationTapped", payload)
        } else {
            pendingTapPayload = payload
        }
    }

    private fun extractNotificationIntent(intent: Intent?): Map<String, String>? {
        if (intent == null || !intent.getBooleanExtra(EXTRA_FROM_NOTIFICATION, false)) {
            return null
        }
        val reportId = intent.getStringExtra(EXTRA_REPORT_ID) ?: ""
        val senderName = intent.getStringExtra(EXTRA_SENDER_NAME) ?: ""
        val type = intent.getStringExtra(EXTRA_TYPE) ?: "CHAT"
        return mapOf(
            "reportId" to reportId,
            "senderName" to senderName,
            "type" to type,
        )
    }

    private fun requestPostNotificationPermissionIfNeeded() {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            val granted = checkSelfPermission(Manifest.permission.POST_NOTIFICATIONS) ==
                PackageManager.PERMISSION_GRANTED
            if (!granted) {
                requestPermissions(
                    arrayOf(Manifest.permission.POST_NOTIFICATIONS),
                    REQ_POST_NOTIFICATIONS,
                )
            }
        }
    }

    private fun createNotificationChannels() {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) return
        val manager = getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
        val soundUri = RingtoneManager.getDefaultUri(RingtoneManager.TYPE_NOTIFICATION)
        val audioAttrs = AudioAttributes.Builder()
            .setUsage(AudioAttributes.USAGE_NOTIFICATION)
            .setContentType(AudioAttributes.CONTENT_TYPE_SONIFICATION)
            .build()

        val chatChannel = NotificationChannel(
            CHAT_CHANNEL_ID,
            "Tin nhắn cứu hộ Paws SOS",
            NotificationManager.IMPORTANCE_HIGH,
        ).apply {
            description = "Thông báo đẩy tức thì khi Người báo cáo hoặc Hiệp sĩ nhắn tin"
            enableVibration(true)
            vibrationPattern = longArrayOf(0, 220, 120, 220)
            setSound(soundUri, audioAttrs)
            lockscreenVisibility = Notification.VISIBILITY_PUBLIC
        }

        val alertsChannel = NotificationChannel(
            ALERTS_CHANNEL_ID,
            "Cảnh báo khẩn cấp & Hệ thống",
            NotificationManager.IMPORTANCE_HIGH,
        ).apply {
            description = "Thông báo trạng thái cứu hộ, KYC và cảnh báo điểm tín nhiệm"
            enableVibration(true)
            setSound(soundUri, audioAttrs)
            lockscreenVisibility = Notification.VISIBILITY_PUBLIC
        }

        manager.createNotificationChannel(chatChannel)
        manager.createNotificationChannel(alertsChannel)
    }

    @Suppress("DEPRECATION")
    private fun showSystemNotification(
        id: Int,
        channelId: String,
        title: String,
        body: String,
        reportId: String?,
        senderName: String?,
        type: String,
    ): Boolean {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            val granted = checkSelfPermission(Manifest.permission.POST_NOTIFICATIONS) ==
                PackageManager.PERMISSION_GRANTED
            if (!granted) return false
        }

        val manager = getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
        val tapIntent = Intent(this, MainActivity::class.java).apply {
            flags = Intent.FLAG_ACTIVITY_SINGLE_TOP or Intent.FLAG_ACTIVITY_CLEAR_TOP
            putExtra(EXTRA_FROM_NOTIFICATION, true)
            putExtra(EXTRA_REPORT_ID, reportId ?: "")
            putExtra(EXTRA_SENDER_NAME, senderName ?: "")
            putExtra(EXTRA_TYPE, type)
        }

        val pendingFlags = PendingIntent.FLAG_UPDATE_CURRENT or
            (if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) PendingIntent.FLAG_IMMUTABLE else 0)
        val pendingIntent = PendingIntent.getActivity(this, id, tapIntent, pendingFlags)

        val builder = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            Notification.Builder(this, channelId)
        } else {
            Notification.Builder(this)
                .setPriority(Notification.PRIORITY_HIGH)
                .setDefaults(Notification.DEFAULT_ALL)
        }

        builder
            .setSmallIcon(R.mipmap.ic_launcher)
            .setContentTitle(title)
            .setContentText(body)
            .setStyle(Notification.BigTextStyle().bigText(body))
            .setAutoCancel(true)
            .setCategory(if (type == "CHAT") Notification.CATEGORY_MESSAGE else Notification.CATEGORY_STATUS)
            .setContentIntent(pendingIntent)

        manager.notify(id, builder.build())
        return true
    }
}
