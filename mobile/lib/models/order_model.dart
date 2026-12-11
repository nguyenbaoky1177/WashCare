import 'package:flutter/material.dart';

import '../core/app_colors.dart';
import 'order_item_model.dart';

class OrderModel {
  final int id;
  final String code;
  final String userId;
  final String customerName;
  final String phone;
  final String address;
  final String? note;
  final String paymentMethod; // 'cod' | 'vietqr'
  final String momoPaymentStatus; // 'unpaid' | 'pending' | 'paid'
  final bool supportsCodCollection;
  final DateTime? codCollectedAt;
  final String? codCollectedBy;
  final double? codCollectedAmount;
  final DateTime? pickupTime;
  final DateTime? deliveryTime;
  final String status;
  final double totalPrice;
  final double shippingFee;
  final double loyaltyDiscount;
  final int? rating;
  final String? reviewNote;
  final String? servicesSummary;
  final String? scalePhotoUrl;
  final String? deliveryPhotoUrl;
  final DateTime? weighedAt;
  final int? itemCount;
  final String? complaintType;
  final String? complaintNote;
  final String? complaintStatus;
  final String? complaintResolution;
  final double compensationAmount;
  final DateTime? createdAt;
  final List<OrderItemModel> items;

  const OrderModel({
    required this.id,
    this.code = '',
    required this.userId,
    required this.customerName,
    required this.phone,
    required this.address,
    this.note,
    this.paymentMethod = 'cod',
    this.momoPaymentStatus = 'unpaid',
    this.supportsCodCollection = false,
    this.codCollectedAt,
    this.codCollectedBy,
    this.codCollectedAmount,
    this.pickupTime,
    this.deliveryTime,
    required this.status,
    required this.totalPrice,
    this.shippingFee = 0,
    this.loyaltyDiscount = 0,
    this.rating,
    this.reviewNote,
    this.servicesSummary,
    this.scalePhotoUrl,
    this.deliveryPhotoUrl,
    this.weighedAt,
    this.itemCount,
    this.complaintType,
    this.complaintNote,
    this.complaintStatus,
    this.complaintResolution,
    this.compensationAmount = 0,
    this.createdAt,
    this.items = const [],
  });

  static String _normalizeStatus(String? raw) {
    final s = (raw ?? 'pending').toLowerCase();
    return s;
  }

  static String _normalizePaymentMethod(String? raw) {
    final m = (raw ?? 'cash').toLowerCase();
    if (m == 'transfer' || m == 'vietqr') return 'vietqr';
    return 'cod';
  }

  static String _normalizePaymentStatus(String? raw) {
    final s = (raw ?? 'unpaid').toLowerCase();
    if (s == 'paid') return 'paid';
    if (s == 'pendingconfirm' || s == 'pending') return 'pending';
    return 'unpaid';
  }

  factory OrderModel.fromJson(Map<String, dynamic> json) {
    final rawItems = json['items'] ?? json['order_items'];
    List<OrderItemModel> itemsList = [];
    if (rawItems is List) {
      itemsList = rawItems
          .whereType<Map<String, dynamic>>()
          .map(OrderItemModel.fromJson)
          .toList();
    }

    final id = (json['id'] as num?)?.toInt() ?? 0;
    final method = _normalizePaymentMethod(
      (json['paymentMethod'] ?? json['payment_method'])?.toString(),
    );
    final payStatus = _normalizePaymentStatus(
      (json['paymentStatus'] ?? json['momo_payment_status'])?.toString(),
    );
    final paidAt = DateTime.tryParse(
      (json['paidAt'] ?? json['cod_collected_at'])?.toString() ?? '',
    )?.toLocal();
    final total =
        double.tryParse((json['total'] ?? json['total_price'])?.toString() ?? '') ??
        0.0;

    return OrderModel(
      id: id,
      code: json['code']?.toString() ?? 'GU${id.toString().padLeft(5, '0')}',
      userId: (json['customerId'] ?? json['user_id'] ?? '').toString(),
      customerName: (json['contactName'] ?? json['customer_name'] ?? '').toString(),
      phone: json['phone']?.toString() ?? '',
      address: json['address']?.toString() ?? '',
      note: json['note']?.toString(),
      paymentMethod: method,
      momoPaymentStatus: payStatus,
      supportsCodCollection: true,
      codCollectedAt: method == 'cod' && payStatus == 'paid' ? paidAt : null,
      codCollectedAmount: method == 'cod' && payStatus == 'paid' ? total : null,
      pickupTime: (json['pickupAt'] ?? json['pickup_time']) != null
          ? DateTime.tryParse(
              (json['pickupAt'] ?? json['pickup_time']).toString(),
            )?.toLocal()
          : null,
      deliveryTime: json['deliveryAt'] != null
          ? DateTime.tryParse(json['deliveryAt'].toString())?.toLocal()
          : null,
      status: _normalizeStatus(json['status']?.toString()),
      totalPrice: total,
      shippingFee:
          double.tryParse(json['shippingFee']?.toString() ?? '') ?? 0.0,
      loyaltyDiscount:
          double.tryParse(json['loyaltyDiscount']?.toString() ?? '') ?? 0.0,
      rating: (json['rating'] as num?)?.toInt(),
      reviewNote: json['reviewNote']?.toString(),
      servicesSummary: json['services']?.toString(),
      scalePhotoUrl: json['scalePhotoUrl']?.toString(),
      deliveryPhotoUrl: json['deliveryPhotoUrl']?.toString(),
      weighedAt: json['weighedAt'] != null
          ? DateTime.tryParse(json['weighedAt'].toString())?.toLocal()
          : null,
      itemCount: (json['itemCount'] as num?)?.toInt(),
      complaintType: json['complaintType']?.toString(),
      complaintNote: json['complaintNote']?.toString(),
      complaintStatus: json['complaintStatus']?.toString(),
      complaintResolution: json['complaintResolution']?.toString(),
      compensationAmount:
          double.tryParse(json['compensationAmount']?.toString() ?? '') ?? 0.0,
      createdAt: (json['createdAt'] ?? json['created_at']) != null
          ? DateTime.tryParse(
              (json['createdAt'] ?? json['created_at']).toString(),
            )?.toLocal()
          : null,
      items: itemsList,
    );
  }

  String get displayCode =>
      code.isNotEmpty ? code : 'GU${id.toString().padLeft(5, '0')}';

  Map<String, dynamic> toJson() => {
    'id': id,
    'code': displayCode,
    'user_id': userId,
    'customer_name': customerName,
    'phone': phone,
    'address': address,
    'note': note,
    'payment_method': paymentMethod,
    'momo_payment_status': momoPaymentStatus,
    if (supportsCodCollection)
      'cod_collected_at': codCollectedAt?.toUtc().toIso8601String(),
    if (codCollectedBy != null) 'cod_collected_by': codCollectedBy,
    if (codCollectedAmount != null) 'cod_collected_amount': codCollectedAmount,
    'pickup_time': pickupTime?.toUtc().toIso8601String(),
    'status': status,
    'total_price': totalPrice,
  };

  bool get isCodCollected => paymentMethod == 'cod' && codCollectedAt != null;

  bool get canConfirmCodCollection =>
      supportsCodCollection &&
      paymentMethod == 'cod' &&
      isCompleted &&
      totalPrice > 0 &&
      !isCodCollected;

  String get statusDisplayName => statusLabel();

  String statusLabel({bool english = false}) => switch (status) {
    'pending' => english ? 'Awaiting pickup' : 'Chờ lấy đồ',
    'received' => english ? 'Picked up' : 'Đã lấy đồ',
    'quoted' => english ? 'Awaiting quote approval' : 'Chờ xác nhận giá',
    'confirmed' => english ? 'Confirmed' : 'Đã xác nhận',
    'washing' => english ? 'Washing' : 'Đang giặt',
    'done' => english ? 'Ready to deliver' : 'Đã giặt xong',
    'delivering' => english ? 'Out for delivery' : 'Đang giao hàng',
    'completed' => english ? 'Completed' : 'Hoàn thành',
    'returning' => english ? 'Returning items' : 'Đang trả đồ',
    'returned' => english ? 'Returned' : 'Đã trả đồ',
    'cancelled' => english ? 'Cancelled' : 'Đã hủy',
    _ => status,
  };

  Color get statusColor {
    switch (status) {
      case 'pending':
        return const Color(0xFFED8B00);
      case 'received':
      case 'confirmed':
        return primaryBlue;
      case 'quoted':
        return const Color(0xFFD97706);
      case 'washing':
        return const Color(0xFF7952B3);
      case 'done':
        return const Color(0xFF0284C7);
      case 'delivering':
        return Colors.teal;
      case 'completed':
        return const Color(0xFF16845B);
      case 'returning':
      case 'returned':
        return const Color(0xFF64748B);
      case 'cancelled':
        return const Color(0xFFD64545);
      default:
        return Colors.grey;
    }
  }

  IconData get statusIcon {
    switch (status) {
      case 'pending':
        return Icons.schedule;
      case 'received':
      case 'confirmed':
        return Icons.inventory_2_outlined;
      case 'quoted':
        return Icons.receipt_long_outlined;
      case 'washing':
        return Icons.local_laundry_service_outlined;
      case 'done':
        return Icons.check_circle_outline;
      case 'delivering':
        return Icons.local_shipping_outlined;
      case 'completed':
        return Icons.task_alt;
      case 'returning':
      case 'returned':
        return Icons.assignment_return_outlined;
      case 'cancelled':
        return Icons.cancel_outlined;
      default:
        return Icons.info_outline;
    }
  }

  String _formatDateTime(DateTime? dt) {
    if (dt == null) return 'Chưa có thông tin';
    String two(int n) => n.toString().padLeft(2, '0');
    return '${two(dt.day)}/${two(dt.month)}/${dt.year} ${two(dt.hour)}:${two(dt.minute)}';
  }

  String get formattedCreatedAt => _formatDateTime(createdAt);
  String get formattedPickupTime => _formatDateTime(pickupTime);
  String get formattedDeliveryTime => _formatDateTime(deliveryTime);
  String get formattedCodCollectedAt => _formatDateTime(codCollectedAt);
  String get formattedTotalPrice => _formatPrice(totalPrice);
  String get formattedCodCollectedAmount => codCollectedAmount == null
      ? 'Chưa có thông tin'
      : _formatPrice(codCollectedAmount!);

  String _formatPrice(double amount) =>
      '${amount.toStringAsFixed(0).replaceAllMapped(RegExp(r'\B(?=(\d{3})+(?!\d))'), (match) => '.')} đ';

  bool get canCancel => isPending && momoPaymentStatus == 'unpaid';

  bool get isPending => status == 'pending';
  bool get isQuoted => status == 'quoted';
  bool get isActive => const [
    'pending',
    'received',
    'quoted',
    'confirmed',
    'washing',
    'done',
    'delivering',
    'returning',
  ].contains(status);
  bool get isCompleted => status == 'completed';
  bool get isCancelled => status == 'cancelled' || status == 'returned';
}
