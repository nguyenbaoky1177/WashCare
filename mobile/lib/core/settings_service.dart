import 'api_client.dart';

class ShopSettingsModel {
  final String shopName;
  final String shopPhone;
  final String shopAddress;
  final double shippingFee;
  final double freeShipFrom;
  final String bankCode;
  final String bankAccountNo;
  final String bankAccountName;
  final String momoPhone;
  final int loyaltyEveryOrders;
  final double loyaltyDiscountAmount;
  final String compensationPolicy;

  /// Giờ mở / đóng cửa (tiệm nhận và giao đồ trong khung này), admin cấu hình trên Web.
  final int openHour;
  final int closeHour;

  /// Ngày tiệm nghỉ "yyyy-MM-dd,..." (backend cũng chặn, đây chỉ để báo sớm cho khách).
  final String closedDates;

  bool isClosed(DateTime t) {
    final day =
        '${t.year.toString().padLeft(4, '0')}-${t.month.toString().padLeft(2, '0')}-${t.day.toString().padLeft(2, '0')}';
    return closedDates.split(',').map((x) => x.trim()).contains(day);
  }

  String get hoursLabel => '$openHour:00 – $closeHour:00';

  /// Thời điểm nằm trong giờ mở cửa (đóng cửa đúng giờ tròn vẫn hợp lệ, cùng quy tắc với backend).
  bool inHours(DateTime t) =>
      t.hour >= openHour &&
      (t.hour < closeHour || (t.hour == closeHour && t.minute == 0));

  const ShopSettingsModel({
    this.shopName = 'WashCare',
    this.shopPhone = '',
    this.shopAddress = '',
    this.shippingFee = 15000,
    this.freeShipFrom = 150000,
    this.bankCode = 'MB',
    this.bankAccountNo = '',
    this.bankAccountName = '',
    this.momoPhone = '',
    this.loyaltyEveryOrders = 10,
    this.loyaltyDiscountAmount = 15000,
    this.compensationPolicy = '',
    this.openHour = 7,
    this.closeHour = 21,
    this.closedDates = '',
  });

  factory ShopSettingsModel.fromJson(Map<String, dynamic> j) {
    return ShopSettingsModel(
      shopName: (j['shopName'] ?? 'WashCare').toString(),
      shopPhone: (j['shopPhone'] ?? '').toString(),
      shopAddress: (j['shopAddress'] ?? '').toString(),
      shippingFee: double.tryParse(j['shippingFee']?.toString() ?? '') ?? 15000,
      freeShipFrom:
          double.tryParse(j['freeShipFrom']?.toString() ?? '') ?? 150000,
      bankCode: (j['bankCode'] ?? 'MB').toString(),
      bankAccountNo: (j['bankAccountNo'] ?? '').toString(),
      bankAccountName: (j['bankAccountName'] ?? '').toString(),
      momoPhone: (j['momoPhone'] ?? '').toString(),
      loyaltyEveryOrders: (j['loyaltyEveryOrders'] as num?)?.toInt() ?? 10,
      loyaltyDiscountAmount:
          double.tryParse(j['loyaltyDiscountAmount']?.toString() ?? '') ??
          15000,
      compensationPolicy: (j['compensationPolicy'] ?? '').toString(),
      openHour: (j['openHour'] as num?)?.toInt() ?? 7,
      closeHour: (j['closeHour'] as num?)?.toInt() ?? 21,
      closedDates: (j['closedDates'] ?? '').toString(),
    );
  }
}

class LoyaltyModel {
  final int completedOrders;
  final int everyOrders;
  final double discountAmount;
  final bool eligible;
  final int progress;
  final int remaining;

  const LoyaltyModel({
    this.completedOrders = 0,
    this.everyOrders = 10,
    this.discountAmount = 15000,
    this.eligible = false,
    this.progress = 0,
    this.remaining = 10,
  });

  factory LoyaltyModel.fromJson(Map<String, dynamic> j) {
    return LoyaltyModel(
      completedOrders: (j['completedOrders'] as num?)?.toInt() ?? 0,
      everyOrders: (j['everyOrders'] as num?)?.toInt() ?? 10,
      discountAmount:
          double.tryParse(j['discountAmount']?.toString() ?? '') ?? 15000,
      eligible: j['eligible'] == true,
      progress: (j['progress'] as num?)?.toInt() ?? 0,
      remaining: (j['remaining'] as num?)?.toInt() ?? 0,
    );
  }
}

class SettingsService {
  static ShopSettingsModel? _cached;

  static Future<ShopSettingsModel> getSettings({bool force = false}) async {
    if (_cached != null && !force) return _cached!;
    try {
      final res =
          await ApiClient.instance.get('/settings') as Map<String, dynamic>;
      _cached = ShopSettingsModel.fromJson(res);
      return _cached!;
    } catch (_) {
      return _cached ?? const ShopSettingsModel();
    }
  }

  static Future<LoyaltyModel?> getLoyalty() async {
    if (!ApiClient.instance.isLoggedIn) return null;
    try {
      final res =
          await ApiClient.instance.get('/auth/loyalty') as Map<String, dynamic>;
      return LoyaltyModel.fromJson(res);
    } catch (_) {
      return null;
    }
  }

  static Future<Map<String, dynamic>> suggest({
    required String itemType,
    required String material,
    String note = '',
    bool urgent = false,
  }) async {
    final res = await ApiClient.instance.post(
      '/suggest',
      body: {
        'itemType': itemType,
        'material': material,
        'note': note,
        'urgent': urgent,
      },
    ) as Map<String, dynamic>;
    return res;
  }
}
