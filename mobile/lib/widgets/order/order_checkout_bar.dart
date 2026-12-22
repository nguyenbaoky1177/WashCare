import 'package:flutter/material.dart';

import '../../core/app_colors.dart';
import '../../core/design_tokens.dart';

/// Thanh dưới màn Đặt đơn: số dịch vụ, tổng tiền và nút đi tiếp / đặt đơn.
class OrderCheckoutBar extends StatelessWidget {
  const OrderCheckoutBar({
    super.key,
    required this.serviceCount,
    required this.total,
    required this.estimated,
    required this.actionLabel,
    required this.submitting,
    required this.onAction,
  });

  final int serviceCount;
  final String total;

  /// Có dịch vụ tính theo kg: tổng chỉ là tạm tính đến khi tiệm cân.
  final bool estimated;
  final String actionLabel;
  final bool submitting;
  final VoidCallback onAction;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: EdgeInsets.fromLTRB(
        16,
        12,
        16,
        MediaQuery.paddingOf(context).bottom + 12,
      ),
      decoration: BoxDecoration(
        color: context.cardSurface,
        border: Border(top: BorderSide(color: context.cardOutline)),
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  serviceCount == 0
                      ? 'Chưa chọn dịch vụ'
                      : '$serviceCount dịch vụ${estimated ? ' · Tạm tính' : ''}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 12, color: context.mutedColor),
                ),
                // Chữ hệ thống phóng to trên máy nhỏ: co số tiền cho vừa thay vì bẻ dòng từng chữ số.
                FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: AnimatedSwitcher(
                    duration: WashCareTokens.fast,
                    child: Text(
                      serviceCount == 0 ? 'Chọn để xem giá' : total,
                      key: ValueKey(serviceCount == 0 ? '' : total),
                      maxLines: 1,
                      style: TextStyle(
                        fontSize: serviceCount == 0 ? 15 : 20,
                        fontWeight: FontWeight.w800,
                        color: serviceCount == 0
                            ? context.headingColor
                            : primaryBlue,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 12),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: amberAccent,
              foregroundColor: amberInk,
              minimumSize: const Size(0, 48),
              padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 14),
            ),
            onPressed: submitting ? null : onAction,
            child: submitting
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : Text(
                    actionLabel,
                    style: const TextStyle(fontWeight: FontWeight.w800),
                  ),
          ),
        ],
      ),
    );
  }
}
