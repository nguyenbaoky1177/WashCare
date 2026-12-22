import 'package:flutter/material.dart';

import '../core/settings_service.dart';

/// Chọn ngày + giờ trong vòng 30 ngày và trong giờ mở cửa của tiệm (dùng cho đặt đơn và đổi giờ lấy).
Future<DateTime?> pickShopDateTime(
  BuildContext context, {
  required ShopSettingsModel shop,
  required DateTime initial,
  required DateTime first,
}) async {
  final date = await showDatePicker(
    context: context,
    initialDate: initial.isBefore(first) ? first : initial,
    firstDate: DateTime(first.year, first.month, first.day),
    lastDate: first.add(const Duration(days: 30)),
  );
  if (date == null || !context.mounted) return null;
  final time = await showTimePicker(context: context, initialTime: TimeOfDay.fromDateTime(initial));
  if (time == null || !context.mounted) return null;
  final picked = DateTime(date.year, date.month, date.day, time.hour, time.minute);
  if (!shop.inHours(picked)) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Tiệm nhận và giao đồ từ ${shop.hoursLabel}.')));
    return null;
  }
  return picked;
}
