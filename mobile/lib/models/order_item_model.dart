class OrderItemModel {
  final int? id;
  final int? orderId;
  final int? serviceId;
  final double quantity;
  final double unitPrice;
  final double subtotal;
  final String serviceName;
  final String serviceUnit;

  const OrderItemModel({
    this.id,
    this.orderId,
    this.serviceId,
    required this.quantity,
    this.unitPrice = 0.0,
    this.subtotal = 0.0,
    required this.serviceName,
    required this.serviceUnit,
  });

  factory OrderItemModel.fromJson(Map<String, dynamic> json) {
    String name = (json['serviceName'] ?? 'Dịch vụ').toString();
    String unit = (json['unit'] ?? '').toString();

    final servicesData = json['services'];
    if (servicesData is Map) {
      name = servicesData['name']?.toString() ?? name;
      unit = servicesData['unit']?.toString() ?? unit;
    }

    final qty = double.tryParse(json['quantity']?.toString() ?? '') ?? 0.0;
    final price = double.tryParse(json['unitPrice']?.toString() ?? '') ?? 0.0;
    final rawSub = double.tryParse(json['subtotal']?.toString() ?? '');
    final subtotal = rawSub ?? (price * qty);

    return OrderItemModel(
      id: (json['id'] as num?)?.toInt(),
      orderId: (json['orderId'] ?? json['order_id'] as num?)?.toInt(),
      serviceId: (json['serviceId'] ?? json['service_id'] as num?)?.toInt(),
      quantity: qty,
      unitPrice: price,
      subtotal: subtotal,
      serviceName: name,
      serviceUnit: unit,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      if (id != null) 'id': id,
      if (orderId != null) 'orderId': orderId,
      if (serviceId != null) 'serviceId': serviceId,
      'serviceName': serviceName,
      'unit': serviceUnit,
      'unitPrice': unitPrice,
      'quantity': quantity,
      'subtotal': subtotal,
    };
  }

  String get formattedQuantity {
    return quantity % 1 == 0
        ? quantity.toInt().toString()
        : quantity.toStringAsFixed(1);
  }

  String get formattedSubtotal {
    return '${subtotal.toStringAsFixed(0).replaceAllMapped(RegExp(r'\B(?=(\d{3})+(?!\d))'), (match) => '.')} đ';
  }
}
