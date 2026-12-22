package com.example.washcare

import android.app.NotificationChannel
import android.app.NotificationManager
import android.content.Intent
import android.os.Build
import android.os.Bundle
import android.provider.Settings
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        // Kênh "orders" cho thông báo đơn hàng (FCM gửi kèm channel_id = orders).
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            val channel = NotificationChannel("orders", "Cập nhật đơn hàng", NotificationManager.IMPORTANCE_HIGH).apply {
                description = "Báo giá, trạng thái giặt, giao nhận và thanh toán"
                lockscreenVisibility = android.app.Notification.VISIBILITY_PRIVATE
            }
            getSystemService(NotificationManager::class.java).createNotificationChannel(channel)
        }
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        // Mở trang cài đặt thông báo của app để người dùng bật lại quyền đã từ chối.
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "washcare/system").setMethodCallHandler { call, result ->
            val nm = getSystemService(NotificationManager::class.java)
            when (call.method) {
                // FCM hiển thị thông báo có tag với id 0; tag "o{orderId}" do backend đặt.
                "clearOrderNotification" -> { nm.cancel("o${call.argument<Int>("orderId")}", 0); return@setMethodCallHandler result.success(null) }
                "clearAllNotifications" -> { nm.cancelAll(); return@setMethodCallHandler result.success(null) }
                "openNotificationSettings" -> {}
                else -> return@setMethodCallHandler result.notImplemented()
            }
            val intent = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O)
                Intent(Settings.ACTION_APP_NOTIFICATION_SETTINGS).putExtra(Settings.EXTRA_APP_PACKAGE, packageName)
            else
                Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS, android.net.Uri.fromParts("package", packageName, null))
            startActivity(intent)
            result.success(null)
        }
    }
}
