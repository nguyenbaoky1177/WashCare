import 'package:flutter/material.dart';

import '../core/app_colors.dart';

/// Màu nền icon theo nhóm dịch vụ: đủ để phân biệt nhóm khi lướt, không lòe loẹt.
(Color, Color) serviceTint(BuildContext context, String category) {
  final dark = context.isDarkTheme;
  final c = category.toLowerCase();
  final (Color bg, Color fg) = c.contains('giày')
      ? (const Color(0xFFFFF1DC), const Color(0xFFB45309))
      : c.contains('gia dụng')
      ? (const Color(0xFFE0F5EF), const Color(0xFF0F766E))
      : c.contains('hấp')
      ? (const Color(0xFFEFEAFE), const Color(0xFF6D28D9))
      : (paleBlue, primaryBlue);
  return dark ? (fg.withValues(alpha: 0.18), fg) : (bg, fg);
}
