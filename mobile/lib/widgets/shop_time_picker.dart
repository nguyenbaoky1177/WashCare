import 'package:flutter/material.dart';

import '../core/settings_service.dart';

/// Chọn ngày + giờ trong vòng 30 ngày và trong giờ mở cửa của tiệm (dùng cho đặt đơn và đổi giờ lấy).
Future<DateTime?> pickShopDateTime(
  BuildContext context, {
  required ShopSettingsModel shop,
  required DateTime initial,
  required DateTime first,
}) async {
  // showDatePicker yêu cầu ngày mặc định chọn được: dời qua các ngày nghỉ.
  var start = initial.isBefore(first) ? first : initial;
  for (var i = 0; i < 30 && shop.isClosed(start); i++) {
    start = start.add(const Duration(days: 1));
  }
  final date = await showDatePicker(
    context: context,
    initialDate: start,
    firstDate: DateTime(first.year, first.month, first.day),
    lastDate: first.add(const Duration(days: 30)),
    // Ngày nghỉ của tiệm bị làm mờ, không chọn được.
    selectableDayPredicate: (d) => !shop.isClosed(d),
  );
  if (date == null || !context.mounted) return null;
  final time = await showTimePicker(
    context: context,
    initialTime: TimeOfDay.fromDateTime(initial),
  );
  if (time == null || !context.mounted) return null;
  final picked = DateTime(
    date.year,
    date.month,
    date.day,
    time.hour,
    time.minute,
  );
  if (!shop.inHours(picked)) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('Tiệm nhận và giao đồ từ ${shop.hoursLabel}.')),
    );
    return null;
  }
  return picked;
}
