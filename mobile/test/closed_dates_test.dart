import 'package:flutter_test/flutter_test.dart';
import 'package:washcare/core/order_service.dart';
import 'package:washcare/core/settings_service.dart';

void main() {
  test('ngày nghỉ của tiệm được nhận diện đúng', () {
    const shop = ShopSettingsModel(closedDates: '2027-02-16, 2027-02-17');
    expect(shop.isClosed(DateTime(2027, 2, 17, 9)), isTrue);
    expect(shop.isClosed(DateTime(2027, 2, 18, 9)), isFalse);
    expect(const ShopSettingsModel().isClosed(DateTime(2027, 2, 17)), isFalse);
  });

  test('giờ giao sớm nhất bỏ qua ngày nghỉ liên tiếp', () {
    const shop = ShopSettingsModel(closedDates: '2027-02-16, 2027-02-17');
    final d = OrderService.earliestDelivery(
      DateTime(2027, 2, 15, 9),
      24,
      isClosed: shop.isClosed,
    );
    expect(d, DateTime(2027, 2, 18, 7));
    // Không có lịch nghỉ thì giữ nguyên quy tắc cũ.
    expect(
      OrderService.earliestDelivery(DateTime(2027, 2, 15, 9), 24),
      DateTime(2027, 2, 16, 9),
    );
  });
}
