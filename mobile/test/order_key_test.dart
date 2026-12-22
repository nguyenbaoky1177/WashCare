import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:washcare/core/order_service.dart';

void main() {
  final now = DateTime(2026, 12, 22, 10);
  String saved(String fp, DateTime at) =>
      jsonEncode({'key': 'k1', 'fp': fp, 'at': at.toIso8601String()});

  test('dùng lại khóa khi cùng nội dung và còn hạn', () {
    expect(
      OrderService.reusablePendingKey(
        saved('a', now.subtract(const Duration(hours: 1))),
        'a',
        now,
      ),
      'k1',
    );
  });
  test('không dùng lại khi khác nội dung, quá 24 giờ hoặc dữ liệu hỏng', () {
    expect(OrderService.reusablePendingKey(saved('a', now), 'b', now), isNull);
    expect(
      OrderService.reusablePendingKey(
        saved('a', now.subtract(const Duration(hours: 25))),
        'a',
        now,
      ),
      isNull,
    );
    expect(OrderService.reusablePendingKey('', 'a', now), isNull);
    expect(OrderService.reusablePendingKey('{bad', 'a', now), isNull);
  });
}
