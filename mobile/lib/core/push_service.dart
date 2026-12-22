import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import 'api_client.dart';
import 'app_nav.dart';
import 'notification_service.dart';
import 'realtime_service.dart';

/// Thông báo hệ thống gửi khi app chạy nền / đã đóng: Android tự hiển thị phần "notification" của tin FCM.
@pragma('vm:entry-point')
Future<void> _onBackgroundMessage(RemoteMessage message) async {}

// API getToken/onTokenRefresh bị đánh dấu deprecated nhưng register()/onRegistered mới chỉ chạy
// trên Android khi bật "registration by FID"; giữ API cũ (vẫn hoạt động mặc định).
// ignore_for_file: deprecated_member_use

/// Push Notification qua Firebase Cloud Messaging.
///
/// Cấu hình Firebase qua --dart-define (không cần google-services.json, không commit khóa):
///   FIREBASE_API_KEY, FIREBASE_APP_ID, FIREBASE_SENDER_ID, FIREBASE_PROJECT_ID.
/// Thiếu cấu hình thì push tắt; thông báo vẫn có trong app (trung tâm thông báo + realtime).
class PushService {
  static const _apiKey = String.fromEnvironment('FIREBASE_API_KEY');
  static const _appId = String.fromEnvironment('FIREBASE_APP_ID');
  static const _senderId = String.fromEnvironment('FIREBASE_SENDER_ID');
  static const _projectId = String.fromEnvironment('FIREBASE_PROJECT_ID');

  static bool get configured =>
      _apiKey.isNotEmpty &&
      _appId.isNotEmpty &&
      _senderId.isNotEmpty &&
      _projectId.isNotEmpty;
  static bool _ready = false;

  /// Lần xóa token khi đăng xuất chạy nền (mất vài giây vì gọi máy chủ Firebase);
  /// lần đăng nhập sau chờ nó xong để không đăng ký nhầm token sắp bị hủy.
  static Future<void> _tokenDeletion = Future.value();

  /// Người dùng đã từ chối quyền thông báo (hiện gợi ý bật lại trong phần Tài khoản).
  static final ValueNotifier<bool> denied = ValueNotifier(false);

  static const _system = MethodChannel('washcare/system');

  /// Mở trang cài đặt thông báo của app (Android không hỏi lại quyền sau khi người dùng đã từ chối).
  static Future<void> openSettings() =>
      _system.invokeMethod('openNotificationSettings');

  /// Khách đã xem trạng thái mới nhất của đơn: gỡ thông báo cũ của đơn đó khỏi thanh thông báo.
  static Future<void> clearOrder(int orderId) async {
    if (!_ready) return;
    try {
      await _system.invokeMethod('clearOrderNotification', {
        'orderId': orderId,
      });
    } on PlatformException catch (_) {}
  }

  /// Đọc lại quyền khi quay về app (người dùng có thể vừa bật/tắt trong Cài đặt), không hiện hộp thoại.
  static Future<void> recheck() async {
    if (!_ready) return;
    final s = await FirebaseMessaging.instance.getNotificationSettings();
    denied.value = !_allowed(s.authorizationStatus);
  }

  // Android trả notDetermined khi quyền đã bị từ chối hẳn (không hỏi lại được) nên không so sánh với denied.
  static bool _allowed(AuthorizationStatus s) =>
      s == AuthorizationStatus.authorized ||
      s == AuthorizationStatus.provisional;

  static Future<void> init() async {
    ApiClient.instance.beforeSignOut = onLogout;
    if (!configured) return;
    try {
      await Firebase.initializeApp(
        options: const FirebaseOptions(
          apiKey: _apiKey,
          appId: _appId,
          messagingSenderId: _senderId,
          projectId: _projectId,
        ),
      );
      FirebaseMessaging.onBackgroundMessage(_onBackgroundMessage);
      // Nhấn thông báo khi app chạy nền.
      FirebaseMessaging.onMessageOpenedApp.listen(_open);
      // Nhấn thông báo khi app đã đóng: mở app rồi điều hướng.
      final initial = await FirebaseMessaging.instance.getInitialMessage();
      if (initial != null) _open(initial);
      // App đang mở: realtime đã hiện banner; nếu realtime đang rớt thì hiện từ push.
      FirebaseMessaging.onMessage.listen((m) {
        NotificationService.refreshUnread();
        RealtimeService.orderTick.value++;
        if (!RealtimeService.connected) {
          AppNav.banner(
            m.notification?.title ?? 'Đơn hàng có cập nhật',
            m.notification?.body ?? '',
            int.tryParse(m.data['orderId'] ?? ''),
          );
        }
      });
      FirebaseMessaging.instance.onTokenRefresh.listen(_register);
      _ready = true;
    } catch (e) {
      debugPrint('Firebase init failed: $e');
    }
  }

  static String? _lastOpened;

  static void _open(RemoteMessage m) {
    // Khởi động lạnh: plugin có thể báo cùng một lần nhấn qua cả getInitialMessage và onMessageOpenedApp.
    final key = m.messageId ?? m.data['notificationId'];
    if (key != null && key == _lastOpened) return;
    _lastOpened = key;
    final id = int.tryParse(m.data['orderId'] ?? '');
    if (id != null) AppNav.openOrder(id);
  }

  /// Sau khi đăng nhập / mở app đã đăng nhập: xin quyền và đăng ký token của máy cho tài khoản hiện tại.
  static Future<void> onLogin() async {
    if (!_ready) return;
    try {
      await _tokenDeletion;
      final s = await FirebaseMessaging.instance.requestPermission();
      denied.value = !_allowed(s.authorizationStatus);
      final token = await FirebaseMessaging.instance.getToken();
      if (token != null) await _register(token);
    } catch (e) {
      debugPrint('Push register failed: $e');
    }
  }

  static Future<void> _register(String token) async {
    if (!ApiClient.instance.isLoggedIn) return;
    await ApiClient.instance.post(
      '/devices',
      body: {'token': token, 'platform': defaultTargetPlatform.name},
    );
  }

  /// Đăng xuất / đổi tài khoản: gỡ token khỏi tài khoản cũ và hủy token trên máy,
  /// để máy này không nhận thông báo của tài khoản cũ nữa (kể cả khi phiên đã hết hạn).
  static Future<void> onLogout() async {
    if (!_ready) return;
    try {
      final token = await FirebaseMessaging.instance.getToken();
      if (token != null && ApiClient.instance.token != null) {
        await ApiClient.instance
            .post('/devices/remove', body: {'token': token})
            .timeout(const Duration(seconds: 5));
      }
    } catch (_) {}
    _tokenDeletion = FirebaseMessaging.instance.deleteToken().catchError(
      (_) {},
    );
    // Thông báo của tài khoản cũ không được ở lại trên máy cho người đăng nhập sau.
    try {
      await _system.invokeMethod('clearAllNotifications');
    } on PlatformException catch (_) {}
  }
}
