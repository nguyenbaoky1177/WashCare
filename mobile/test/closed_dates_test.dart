import 'package:flutter_test/flutter_test.dart';
import 'package:washcare/core/settings_service.dart';

void main() {
  test('ngày nghỉ của tiệm được nhận diện đúng', () {
    const shop = ShopSettingsModel(closedDates: '2027-02-16, 2027-02-17');
    expect(shop.isClosed(DateTime(2027, 2, 17, 9)), isTrue);
    expect(shop.isClosed(DateTime(2027, 2, 18, 9)), isFalse);
    expect(const ShopSettingsModel().isClosed(DateTime(2027, 2, 17)), isFalse);
  });
}
