import 'package:flutter/material.dart';

import '../pages/customer_order_detail_page.dart';
import '../widgets/washcare_ui.dart';
import 'api_client.dart';
import 'order_service.dart';

/// Điều hướng toàn cục cho thông báo đẩy / realtime (không có BuildContext của màn hình).
class AppNav {
  static final navigatorKey = GlobalKey<NavigatorState>();
  static final messengerKey = GlobalKey<ScaffoldMessengerState>();

  /// Đơn cần mở sau khi đăng nhập xong (người dùng nhấn thông báo khi phiên đã hết).
  static int? pendingOrderId;

  /// Mở chi tiết đơn với dữ liệu mới nhất từ máy chủ (không dùng dữ liệu trong thông báo).
  static Future<void> openOrder(int orderId) async {
    if (!ApiClient.instance.isLoggedIn) {
      pendingOrderId = orderId;
      return;
    }
    final nav = navigatorKey.currentState;
    if (nav == null) {
      pendingOrderId = orderId;
      return;
    }
    try {
      final order = await OrderService.getOrderDetail(orderId);
      if (order != null) {
        nav.push(washCareRoute(CustomerOrderDetailPage(order: order)));
      }
    } on ApiException catch (e) {
      // 404: đơn không thuộc tài khoản đang đăng nhập (VD đã đổi tài khoản).
      messengerKey.currentState?.showSnackBar(
        SnackBar(
          content: Text(
            e.statusCode == 404
                ? 'Đơn hàng không thuộc tài khoản này.'
                : e.message,
          ),
        ),
      );
    }
  }

  static void consumePending() {
    final id = pendingOrderId;
    pendingOrderId = null;
    if (id != null) openOrder(id);
  }

  /// Banner trong app khi có thông báo mới lúc người dùng đang mở ứng dụng.
  static void banner(String title, String body, int? orderId) {
    messengerKey.currentState
      ?..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          behavior: SnackBarBehavior.floating,
          // Thanh điều hướng nổi của app không thuộc Scaffold nên SnackBar không tự né: chừa chỗ phía dưới.
          margin: const EdgeInsets.fromLTRB(12, 0, 12, 96),
          duration: const Duration(seconds: 4),
          // Có nút "Xem" thì Flutter mặc định giữ SnackBar mãi, che nội dung danh sách bên dưới.
          persist: false,
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(title, style: const TextStyle(fontWeight: FontWeight.w700)),
              if (body.isNotEmpty)
                Text(body, maxLines: 2, overflow: TextOverflow.ellipsis),
            ],
          ),
          action: orderId == null
              ? null
              : SnackBarAction(
                  label: 'Xem',
                  onPressed: () => openOrder(orderId),
                ),
        ),
      );
  }
}
