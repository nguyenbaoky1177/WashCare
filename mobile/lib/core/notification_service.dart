import 'package:flutter/foundation.dart';

import '../models/notification_model.dart';
import 'api_client.dart';

/// Trung tâm thông báo: lịch sử và trạng thái đọc lưu trên máy chủ, đồng bộ với Web và các thiết bị khác.
class NotificationService {
  /// Số chưa đọc hiện tại; màn hình lắng nghe để cập nhật huy hiệu chuông.
  static final ValueNotifier<int> unread = ValueNotifier(0);

  static Future<List<NotificationModel>> getNotifications({
    int limit = 50,
    int? before,
  }) async {
    if (!ApiClient.instance.isLoggedIn) return [];
    final res = await ApiClient.instance.get(
      '/notifications?limit=$limit${before != null ? '&before=$before' : ''}',
    ) as Map<String, dynamic>;
    unread.value = (res['unread'] as num?)?.toInt() ?? 0;
    return (res['items'] as List<dynamic>? ?? [])
        .whereType<Map<String, dynamic>>()
        .map(NotificationModel.fromApi)
        .toList();
  }

  static Future<void> markAsRead(String id) async {
    final res = await ApiClient.instance.post(
      '/notifications/$id/read',
    ) as Map<String, dynamic>;
    unread.value = (res['unread'] as num?)?.toInt() ?? unread.value;
  }

  static Future<void> markAllAsRead() async {
    final res = await ApiClient.instance.post(
      '/notifications/read-all',
    ) as Map<String, dynamic>;
    unread.value = (res['unread'] as num?)?.toInt() ?? 0;
  }

  /// Làm mới số chưa đọc (khi mở app, quay lại app, có push/realtime). Lỗi mạng thì giữ số cũ.
  static Future<int> refreshUnread() async {
    try {
      await getNotifications(limit: 1);
    } catch (error) {
      debugPrint('Unread refresh failed: $error');
    }
    return unread.value;
  }

  static Future<int> getUnreadCount() => refreshUnread();
}
