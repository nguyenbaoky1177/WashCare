import 'package:flutter/material.dart';

import '../core/app_colors.dart';
import '../core/app_settings.dart';
import '../models/order_model.dart';

/// Badge trạng thái theo phong cách `.pill` của Web WashCare (nền pastel + chấm màu 6px).
class OrderStatusBadge extends StatelessWidget {
  const OrderStatusBadge({
    super.key,
    required this.order,
    this.showIcon = false,
    this.padding = const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
    this.backgroundAlpha = 0.12,
    this.radius = 999,
    this.fontSize = 12,
  });

  final OrderModel order;
  final bool showIcon;
  final EdgeInsets padding;
  final double backgroundAlpha;
  final double radius;
  final double? fontSize;

  @override
  Widget build(BuildContext context) {
    final color = context.isDarkTheme
        ? Color.lerp(order.statusColor, Colors.white, 0.45)!
        : order.statusColor;
    final english = Localizations.localeOf(context).languageCode == 'en';
    final label = Text(
      AppSettings.text(
        context,
        order.statusDisplayName,
        order.statusLabel(english: english),
      ),
      style: TextStyle(
        color: color,
        fontWeight: FontWeight.w700,
        fontSize: fontSize,
      ),
    );

    return Container(
      padding: padding,
      decoration: BoxDecoration(
        color: color.withValues(alpha: backgroundAlpha),
        borderRadius: BorderRadius.circular(radius),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (showIcon) ...[
            Icon(order.statusIcon, size: 14, color: color),
            const SizedBox(width: 5),
          ] else ...[
            Container(
              width: 6,
              height: 6,
              decoration: BoxDecoration(color: color, shape: BoxShape.circle),
            ),
            const SizedBox(width: 6),
          ],
          label,
        ],
      ),
    );
  }
}
