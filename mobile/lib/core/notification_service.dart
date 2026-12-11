import 'package:flutter/foundation.dart';

import '../models/notification_model.dart';
import 'api_client.dart';

class NotificationService {
  static int _lastSeenHistoryId = 0;

  static Future<List<NotificationModel>> getNotifications() async {
    if (!ApiClient.instance.isLoggedIn) return [];
    try {
      final res =
          await ApiClient.instance.get('/orders/updates')
              as Map<String, dynamic>;
      _lastSeenHistoryId = (res['lastSeenHistoryId'] as num?)?.toInt() ?? 0;
      final items = res['items'] as List<dynamic>? ?? [];
      return items.whereType<Map<String, dynamic>>().map((row) {
        final id = (row['id'] as num?)?.toInt() ?? 0;
        final orderId = (row['orderId'] as num?)?.toInt();
        final code = row['code']?.toString() ?? 'Đơn #$orderId';
        final note = row['note']?.toString() ?? 'Đơn hàng có cập nhật mới';
        final at =
            DateTime.tryParse(row['at']?.toString() ?? '')?.toLocal() ??
            DateTime.now();
        return NotificationModel(
          id: id.toString(),
          title: 'Đơn $code',
          message: note,
          type: 'order_update',
          orderId: orderId,
          createdAt: at,
          isRead: id <= _lastSeenHistoryId,
        );
      }).toList();
    } catch (error) {
      debugPrint('Notification fetch failed: $error');
      return [];
    }
  }

  static Future<void> addNotification(NotificationModel notification) async {}

  static Future<void> markAsRead(String id) async {
    final parsed = int.tryParse(id);
    if (parsed == null || parsed <= _lastSeenHistoryId) return;
    _lastSeenHistoryId = parsed;
    try {
      await ApiClient.instance.post(
        '/orders/updates/seen',
        body: {'lastHistoryId': parsed},
      );
    } catch (_) {}
  }

  static Future<void> markAllAsRead() async {
    final list = await getNotifications();
    if (list.isEmpty) return;
    final newest = int.tryParse(list.first.id) ?? 0;
    if (newest > _lastSeenHistoryId) {
      await markAsRead(newest.toString());
    }
  }

  static Future<void> clearAll() async {
    await markAllAsRead();
  }

  static Future<int> getUnreadCount() async {
    try {
      final list = await getNotifications();
      return list.where((n) => !n.isRead).length;
    } catch (_) {
      return 0;
    }
  }

  static Future<void> notifyOrderStatusChange(
    int orderId,
    String newStatus,
  ) async {}
}
