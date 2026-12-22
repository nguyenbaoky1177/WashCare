import '../models/order_model.dart';
import 'api_client.dart';

class OrderService {
  /// Thời điểm sớm nhất >= dt nằm trong giờ mở cửa của tiệm (cùng quy tắc với Web).
  static DateTime inOpenHours(DateTime dt, {int open = 7, int close = 21}) {
    var d = dt;
    if (d.hour > close || (d.hour == close && d.minute > 0)) {
      d = DateTime(d.year, d.month, d.day + 1, open, 0);
    } else if (d.hour < open) {
      d = DateTime(d.year, d.month, d.day, open, 0);
    }
    return d;
  }

  /// Giờ giao sớm nhất: giờ lấy + thời gian xử lý lâu nhất của các dịch vụ đã chọn.
  static DateTime earliestDelivery(DateTime pickup, int hours, {int open = 7, int close = 21}) =>
      inOpenHours(pickup.add(Duration(hours: hours)), open: open, close: close);

  /// Khách đổi giờ lấy đồ khi đơn còn chờ; máy chủ dời giờ giao tương ứng và báo cho tiệm.
  static Future<OrderModel> reschedulePickup(int orderId, DateTime pickupAt) async {
    final res = await ApiClient.instance.put('/orders/$orderId/pickup', body: {'pickupAt': _isoLocal(pickupAt)})
        as Map<String, dynamic>;
    return OrderModel.fromJson(res);
  }

  static String _isoLocal(DateTime dt) {
    String two(int n) => n.toString().padLeft(2, '0');
    return '${dt.year}-${two(dt.month)}-${two(dt.day)}T${two(dt.hour)}:${two(dt.minute)}:00';
  }

  static Future<List<OrderModel>> getActiveOrders() async {
    final res =
        await ApiClient.instance.get('/orders/active') as List<dynamic>;
    return res
        .whereType<Map<String, dynamic>>()
        .map(OrderModel.fromJson)
        .toList();
  }

  static Future<List<OrderModel>> getOrders({String? status, int page = 1}) async {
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
    final res =
        await ApiClient.instance.get('/orders/$orderId')
            as Map<String, dynamic>;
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
  }) async {
    final apiItems = items
        .map((i) => {'serviceId': i['serviceId'], 'quantity': i['quantity']})
        .toList();
    final method = paymentMethod == 'vietqr' ? 'Transfer' : 'Cash';
    final res =
        await ApiClient.instance.post(
              '/orders',
              headers: {'Idempotency-Key': idempotencyKey},
              body: {
                'contactName': customerName.trim(),
                'phone': phone.trim(),
                'address': address.trim(),
                'pickupAt': _isoLocal(pickupTime),
                'deliveryAt': _isoLocal(deliveryTime),
                'note': note.trim(),
                'paymentMethod': method,
                'items': apiItems,
              },
            )
            as Map<String, dynamic>;

    return ((res['id'] as num).toInt(), (res['total'] as num).toDouble());
  }

  static Future<OrderModel> cancelOrder(int orderId, {String? reason}) async {
    final query = reason != null && reason.isNotEmpty
        ? '?reason=${Uri.encodeQueryComponent(reason)}'
        : '';
    final res =
        await ApiClient.instance.post('/orders/$orderId/cancel$query')
            as Map<String, dynamic>;
    return OrderModel.fromJson(res);
  }

  static Future<OrderModel> decideQuote({
    required int orderId,
    required bool approve,
    required double amount,
    String? note,
  }) async {
    final res =
        await ApiClient.instance.post(
              '/orders/$orderId/decision',
              body: {
                'approve': approve,
                'amount': amount,
                'note': note ?? '',
                if (!approve)
                  'returnAt': _isoLocal(
                    DateTime.now().add(const Duration(hours: 1)),
                  ),
              },
            )
            as Map<String, dynamic>;
    return OrderModel.fromJson(res);
  }

  static Future<OrderModel> reportTransfer(int orderId) async {
    final res =
        await ApiClient.instance.post('/orders/$orderId/report-transfer')
            as Map<String, dynamic>;
    return OrderModel.fromJson(res);
  }

  static Future<OrderModel> submitComplaint({
    required int orderId,
    required String type,
    required String note,
  }) async {
    final res =
        await ApiClient.instance.post(
              '/orders/$orderId/complaint',
              body: {'type': type, 'note': note},
            )
            as Map<String, dynamic>;
    return OrderModel.fromJson(res);
  }
}
