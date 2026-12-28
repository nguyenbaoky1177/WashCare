import 'package:flutter/foundation.dart';
import 'package:signalr_netcore/signalr_client.dart';

import 'api_client.dart';
import 'app_nav.dart';
import 'notification_service.dart';

/// Kết nối SignalR khi app đang mở: thay đổi đơn hàng và thông báo mới hiện ngay, không cần kéo làm mới.
/// Sự kiện chỉ là "gợi ý có thay đổi": màn hình nhận [orderTick] thì tải lại từ API, nên mất sự kiện
/// hay đến sai thứ tự không làm sai dữ liệu. Khi app chạy nền, kết nối bị ngắt và push (FCM) đảm nhiệm.
class RealtimeService {
  static HubConnection? _conn;
  static final ValueNotifier<int> orderTick = ValueNotifier(0);
  static final ValueNotifier<int> chatTick = ValueNotifier(0);
  static bool get connected => _conn?.state == HubConnectionState.Connected;

  static Future<void> start() async {
    if (_conn != null ||
        !ApiClient.instance.isLoggedIn ||
        ApiClient.insecureInRelease) {
      return;
    }
    final conn = HubConnectionBuilder()
        .withUrl(
          '${ApiClient.hostUrl}/hubs/notify',
          options: HttpConnectionOptions(
            accessTokenFactory: () async => ApiClient.instance.token ?? '',
          ),
        )
        .withAutomaticReconnect(retryDelays: [0, 2000, 5000, 10000, 30000])
        .build();
    conn.on('order', (_) => orderTick.value++);
    conn.on('chat', (_) => chatTick.value++);
    conn.on('notification', (args) {
      final n = (args?.isNotEmpty ?? false) && args!.first is Map
          ? Map<String, dynamic>.from(args.first as Map)
          : <String, dynamic>{};
      NotificationService.unread.value++;
      orderTick.value++;
      AppNav.banner(
        n['title']?.toString() ?? 'Đơn hàng có cập nhật',
        n['body']?.toString() ?? '',
        (n['orderId'] as num?)?.toInt(),
      );
    });
    conn.on('notifications-read', (args) {
      final m = (args?.isNotEmpty ?? false) && args!.first is Map
          ? args.first as Map
          : const {};
      NotificationService.unread.value =
          (m['unread'] as num?)?.toInt() ?? NotificationService.unread.value;
    });
    // Kết nối lại xong: tải lại để bù các sự kiện bị lỡ.
    conn.onreconnected(({connectionId}) {
      orderTick.value++;
      NotificationService.refreshUnread();
    });
    _conn = conn;
    try {
      await conn.start();
    } catch (e) {
      debugPrint('Realtime connect failed: $e');
      // Lần đầu có thể hỏng do token vừa hết hạn hoặc mất mạng; thư viện chỉ tự nối lại khi đã từng nối được.
      Future.delayed(const Duration(seconds: 15), () {
        if (_conn != conn) return;
        _conn = null;
        start();
      });
    }
  }

  static Future<void> stop() async {
    final c = _conn;
    _conn = null;
    try {
      await c?.stop();
    } catch (_) {}
  }

  /// Gọi khi app quay lại foreground: kết nối lại (nếu đã rớt) và đồng bộ dữ liệu bị lỡ khi chạy nền.
  static Future<void> resume() async {
    if (_conn != null && !connected) await stop();
    await start();
    orderTick.value++;
    await NotificationService.refreshUnread();
  }
}
