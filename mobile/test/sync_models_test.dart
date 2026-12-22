import 'package:flutter_test/flutter_test.dart';
import 'package:washcare/core/order_service.dart';
import 'package:washcare/core/settings_service.dart';
import 'package:washcare/models/address_model.dart';
import 'package:washcare/models/notification_model.dart';

void main() {
  test(
    'Giờ mở cửa lấy theo cấu hình tiệm (đóng cửa đúng giờ tròn vẫn hợp lệ)',
    () {
      final shop = ShopSettingsModel.fromJson({'openHour': 8, 'closeHour': 20});
      expect(shop.hoursLabel, '8:00 – 20:00');
      expect(shop.inHours(DateTime(2026, 1, 1, 7, 59)), isFalse);
      expect(shop.inHours(DateTime(2026, 1, 1, 8)), isTrue);
      expect(shop.inHours(DateTime(2026, 1, 1, 20)), isTrue);
      expect(shop.inHours(DateTime(2026, 1, 1, 20, 1)), isFalse);
      expect(
        OrderService.inOpenHours(DateTime(2026, 1, 1, 21), open: 8, close: 20),
        DateTime(2026, 1, 2, 8),
      );
    },
  );

  test('Thông báo từ API: ưu tiên Action là việc cần khách xử lý', () {
    final n = NotificationModel.fromApi({
      'id': 9,
      'type': 'order.Quoted',
      'title': 'Đơn GU00001 chờ bạn xác nhận giá',
      'body': 'Tổng 90.000đ',
      'orderId': 1,
      'priority': 'Action',
      'createdAt': '2026-12-22T10:00:00',
      'read': false,
    });
    expect(n.id, '9');
    expect(n.orderId, 1);
    expect(n.needsAction, isTrue);
    expect(n.isRead, isFalse);
    expect(n.message, 'Tổng 90.000đ');
  });

  test('Địa chỉ từ API dùng tên trường của máy chủ', () {
    final a = AddressModel.fromApi({
      'id': 3,
      'label': 'Nhà riêng',
      'recipientName': 'Minh',
      'phone': '0901234567',
      'fullAddress': '12 Nguyễn Trãi',
      'isDefault': true,
    });
    expect((a.id, a.phoneNumber, a.isDefault), ('3', '0901234567', true));
  });
}
