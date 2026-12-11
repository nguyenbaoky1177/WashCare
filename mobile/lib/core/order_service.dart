import '../models/order_model.dart';
import 'api_client.dart';

class OrderService {
  static DateTime _inOpenHours(DateTime dt) {
    var d = dt;
    if (d.hour > 21 || (d.hour == 21 && d.minute > 0)) {
      d = DateTime(d.year, d.month, d.day + 1, 7, 0);
    } else if (d.hour < 7) {
      d = DateTime(d.year, d.month, d.day, 7, 0);
    }
    return d;
  }

  static String _isoLocal(DateTime dt) {
    String two(int n) => n.toString().padLeft(2, '0');
    return '${dt.year}-${two(dt.month)}-${two(dt.day)}T${two(dt.hour)}:${two(dt.minute)}:00';
  }

  static Future<bool> isFirstOrderEligible() async {
    try {
      final res =
          await ApiClient.instance.get('/auth/loyalty') as Map<String, dynamic>;
      return res['eligible'] == true;
    } catch (_) {
      return false;
    }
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

  static Future<(int, double)> createOrder({
    required String customerName,
    required String phone,
    required String address,
    required DateTime pickupTime,
    required String note,
    required List<Map<String, dynamic>> items,
    required String deliveryType,
    required String paymentMethod,
    required String? voucherCode,
    int estimatedHours = 24,
  }) async {
    final now = DateTime.now();
    var pickup = pickupTime.isBefore(now.add(const Duration(minutes: 65)))
        ? now.add(const Duration(hours: 2))
        : pickupTime;
    pickup = _inOpenHours(pickup);
    final minHours = deliveryType == 'express'
        ? estimatedHours
        : (estimatedHours < 24 ? 24 : estimatedHours);
    final delivery = _inOpenHours(pickup.add(Duration(hours: minHours)));

    final apiItems = items
        .map(
          (i) => {
            'serviceId': i['serviceId'] ?? i['service_id'],
            'quantity': i['quantity'],
          },
        )
        .toList();

    final method = paymentMethod == 'vietqr' || paymentMethod == 'Transfer'
        ? 'Transfer'
        : 'Cash';

    final idemKey = 'mob-${now.millisecondsSinceEpoch}-${items.length}';
    final res =
        await ApiClient.instance.post(
              '/orders',
              headers: {'Idempotency-Key': idemKey},
              body: {
                'contactName': customerName.trim(),
                'phone': phone.trim(),
                'address': address.trim(),
                'pickupAt': _isoLocal(pickup),
                'deliveryAt': _isoLocal(delivery),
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
