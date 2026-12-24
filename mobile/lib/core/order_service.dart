import 'dart:convert';

import '../models/order_model.dart';
import 'account_storage.dart';
import 'api_client.dart';

class OrderService {
  static const _pendingName = 'pending_order';

  /// Khóa Idempotency-Key của lần đặt đơn chưa chắc chắn (mất mạng, tắt app) nếu nội dung [fp] trùng và còn trong 24 giờ.
  static String? reusablePendingKey(String? saved, String fp, DateTime now) {
    if (saved == null || saved.isEmpty) return null;
    try {
      final m = jsonDecode(saved) as Map<String, dynamic>;
      final at = DateTime.parse(m['at'] as String);
      if (m['fp'] == fp && now.difference(at) < const Duration(hours: 24)) {
        return m['key'] as String;
      }
    } catch (_) {}
    return null;
  }

  /// Trả khóa dùng cho lần gửi này: dùng lại khóa đã lưu nếu cùng nội dung, nếu không thì lưu [fresh].
  static Future<String> claimOrderKey(String fp, String fresh) async {
    final st = AccountStorage.current;
    if (st == null) return fresh;
    final reused = reusablePendingKey(
      await st.readString(_pendingName),
      fp,
      DateTime.now(),
    );
    if (reused != null) return reused;
    await st.writeString(
      _pendingName,
      jsonEncode({
        'key': fresh,
        'fp': fp,
        'at': DateTime.now().toIso8601String(),
      }),
    );
    return fresh;
  }

  /// Đơn đã tạo hoặc máy chủ đã từ chối rõ ràng: không cần giữ khóa nữa.
  static Future<void> clearOrderKey() async =>
      AccountStorage.current?.writeString(_pendingName, '');

  /// Thời điểm sớm nhất >= dt nằm trong giờ mở cửa và không rơi vào ngày nghỉ (cùng quy tắc với Web).
  static DateTime inOpenHours(
    DateTime dt, {
    int open = 7,
    int close = 21,
    bool Function(DateTime)? isClosed,
  }) {
    var d = dt;
    if (d.hour > close || (d.hour == close && d.minute > 0)) {
      d = DateTime(d.year, d.month, d.day + 1, open, 0);
    } else if (d.hour < open) {
      d = DateTime(d.year, d.month, d.day, open, 0);
    }
    for (var i = 0; i < 30 && (isClosed?.call(d) ?? false); i++) {
      d = DateTime(d.year, d.month, d.day + 1, open, 0);
    }
    return d;
  }

  /// Giờ giao sớm nhất: giờ lấy + thời gian xử lý lâu nhất của các dịch vụ đã chọn.
  static DateTime earliestDelivery(
    DateTime pickup,
    int hours, {
    int open = 7,
    int close = 21,
    bool Function(DateTime)? isClosed,
  }) => inOpenHours(
    pickup.add(Duration(hours: hours)),
    open: open,
    close: close,
    isClosed: isClosed,
  );

  /// Khách đổi giờ lấy đồ khi đơn còn chờ; máy chủ dời giờ giao tương ứng và báo cho tiệm.
  static Future<OrderModel> reschedulePickup(
    int orderId,
    DateTime pickupAt,
  ) async {
    final res = await ApiClient.instance.put(
      '/orders/$orderId/pickup',
      body: {'pickupAt': _isoLocal(pickupAt)},
    ) as Map<String, dynamic>;
    return OrderModel.fromJson(res);
  }

  static String _isoLocal(DateTime dt) {
    String two(int n) => n.toString().padLeft(2, '0');
    return '${dt.year}-${two(dt.month)}-${two(dt.day)}T${two(dt.hour)}:${two(dt.minute)}:00';
  }

  static Future<List<OrderModel>> getActiveOrders() async {
    final res = await ApiClient.instance.get('/orders/active') as List<dynamic>;
    return res
        .whereType<Map<String, dynamic>>()
        .map(OrderModel.fromJson)
        .toList();
  }

  static Future<List<OrderModel>> getOrders({
    String? status,
    int page = 1,
  }) async {
    final query = StringBuffer('/orders?page=$page');
    if (status != null && status.isNotEmpty) {
      query.write('&status=$status');
    }
    final res =
        await ApiClient.instance.get(query.toString()) as Map<String, dynamic>;
    final items = res['items'] as List<dynamic>? ?? [];
    return items
        .whereType<Map<String, dynamic>>()
        .map(OrderModel.fromJson)
        .toList();
  }

  static Future<OrderModel?> getOrderDetail(int orderId) async {
    final res = await ApiClient.instance.get(
      '/orders/$orderId',
    ) as Map<String, dynamic>;
    return OrderModel.fromJson(res);
  }

  /// [idempotencyKey] phải giữ nguyên khi người dùng bấm lại sau lỗi mạng để máy chủ không tạo đơn trùng.
  static Future<(int, double)> createOrder({
    required String customerName,
    required String phone,
    required String address,
    required DateTime pickupTime,
    required DateTime deliveryTime,
    required String note,
    required List<Map<String, dynamic>> items,
    required String paymentMethod,
    required String idempotencyKey,
    String voucherCode = '',
  }) async {
    final apiItems = items
        .map((i) => {'serviceId': i['serviceId'], 'quantity': i['quantity']})
        .toList();
    final method = paymentMethod == 'vietqr' ? 'Transfer' : 'Cash';
    final res = await ApiClient.instance.post(
      '/orders',
      headers: {'Idempotency-Key': idempotencyKey},
      body: {
        'contactName': customerName.trim(),
        'phone': phone.trim(),
        'address': address.trim(),
        'pickupAt': _isoLocal(pickupTime),
        'deliveryAt': _isoLocal(deliveryTime),
        'note': note.trim(),
        'voucherCode': voucherCode.trim(),
        'paymentMethod': method,
        'items': apiItems,
      },
    ) as Map<String, dynamic>;

    return ((res['id'] as num).toInt(), (res['total'] as num).toDouble());
  }

  static Future<List<Map<String, dynamic>>> getActiveVouchers() async {
    try {
      final res = await ApiClient.instance.get('/vouchers/active') as List<dynamic>;
      return res.whereType<Map<String, dynamic>>().toList();
    } catch (_) {
      return const [];
    }
  }

  static Future<Map<String, dynamic>> validateVoucher({
    required String code,
    required double subtotal,
    required double shippingFee,
  }) async {
    final res = await ApiClient.instance.post(
      '/vouchers/validate',
      body: {
        'code': code.trim().toUpperCase(),
        'subtotal': subtotal,
        'shippingFee': shippingFee,
      },
    ) as Map<String, dynamic>;
    return res;
  }

  static Future<List<Map<String, dynamic>>> getOrderMessages(int orderId) async {
    final res = await ApiClient.instance.get('/orders/$orderId/messages') as List<dynamic>;
    return res.whereType<Map<String, dynamic>>().toList();
  }

  static Future<Map<String, dynamic>> sendOrderMessage(
    int orderId,
    String content,
  ) async {
    final res = await ApiClient.instance.post(
      '/orders/$orderId/messages',
      body: {'content': content.trim()},
    ) as Map<String, dynamic>;
    return res;
  }

  static Future<List<Map<String, dynamic>>> getSupportMessages() async {
    final res = await ApiClient.instance.get('/chat/support') as List<dynamic>;
    return res.whereType<Map<String, dynamic>>().toList();
  }

  static Future<Map<String, dynamic>> sendSupportMessage(String content) async {
    final res = await ApiClient.instance.post(
      '/chat/support',
      body: {'content': content.trim()},
    ) as Map<String, dynamic>;
    return res;
  }

  static Future<OrderModel> cancelOrder(int orderId, {String? reason}) async {
    final query = reason != null && reason.isNotEmpty
        ? '?reason=${Uri.encodeQueryComponent(reason)}'
        : '';
    final res = await ApiClient.instance.post(
      '/orders/$orderId/cancel$query',
    ) as Map<String, dynamic>;
    return OrderModel.fromJson(res);
  }

  static Future<OrderModel> decideQuote({
    required int orderId,
    required bool approve,
    required double amount,
    String? note,
  }) async {
    final res = await ApiClient.instance.post(
      '/orders/$orderId/decision',
      body: {
        'approve': approve,
        'amount': amount,
        'note': note ?? '',
        if (!approve)
          'returnAt': _isoLocal(DateTime.now().add(const Duration(hours: 1))),
      },
    ) as Map<String, dynamic>;
    return OrderModel.fromJson(res);
  }

  static Future<OrderModel> reportTransfer(int orderId) async {
    final res = await ApiClient.instance.post(
      '/orders/$orderId/report-transfer',
    ) as Map<String, dynamic>;
    return OrderModel.fromJson(res);
  }

  static Future<OrderModel> submitComplaint({
    required int orderId,
    required String type,
    required String note,
  }) async {
    final res = await ApiClient.instance.post(
      '/orders/$orderId/complaint',
      body: {'type': type, 'note': note},
    ) as Map<String, dynamic>;
    return OrderModel.fromJson(res);
  }
}
