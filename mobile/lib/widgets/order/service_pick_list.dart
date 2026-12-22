import 'package:flutter/material.dart';

import '../../core/app_colors.dart';
import '../../models/models.dart';

/// Danh sách chọn dịch vụ ở bước 1 Đặt đơn: một khối liền, mỗi dịch vụ một dòng.
/// Dòng chưa chọn chỉ có nút "Thêm"; đã chọn mới hiện bộ tăng giảm (và cỡ túi với dịch vụ tính theo kg).
class ServicePickList extends StatelessWidget {
  const ServicePickList({
    super.key,
    required this.services,
    required this.quantities,
    required this.bags,
    required this.onChanged,
  });

  final List<ServiceModel> services;
  final Map<int, double> quantities;
  final List<(double, String, String)> bags;
  final void Function(ServiceModel service, double qty) onChanged;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: context.cardOutline),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        children: [
          for (final (i, s) in services.indexed) ...[
            if (i > 0) Divider(height: 1, color: context.cardOutline),
            _Row(
              service: s,
              qty: quantities[s.id] ?? 0,
              bags: bags,
              onChanged: (q) => onChanged(s, q),
            ),
          ],
        ],
      ),
    );
  }
}

class _Row extends StatelessWidget {
  const _Row({
    required this.service,
    required this.qty,
    required this.bags,
    required this.onChanged,
  });

  final ServiceModel service;
  final double qty;
  final List<(double, String, String)> bags;
  final ValueChanged<double> onChanged;

  @override
  Widget build(BuildContext context) {
    final s = service;
    final selected = qty > 0;
    final step = s.unit == 'kg' ? 0.5 : 1.0;
    return AnimatedContainer(
      duration: const Duration(milliseconds: 160),
      color: selected
          ? paleBlue.withValues(alpha: context.isDarkTheme ? 0.12 : 0.6)
          : Colors.transparent,
      padding: const EdgeInsets.fromLTRB(12, 12, 10, 12),
      child: Column(
        children: [
          Row(
            children: [
              Container(
                width: 38,
                height: 38,
                decoration: BoxDecoration(
                  color: selected ? primaryBlue : paleBlue,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(
                  s.iconData,
                  size: 19,
                  color: selected ? Colors.white : primaryBlue,
                ),
              ),
              const SizedBox(width: 11),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      s.name,
                      style: TextStyle(
                        fontWeight: FontWeight.w700,
                        fontSize: 14,
                        color: context.headingColor,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text.rich(
                      TextSpan(
                        children: [
                          TextSpan(
                            text: '${s.formattedPrice}đ/${s.unit}',
                            style: const TextStyle(
                              fontWeight: FontWeight.w700,
                              color: primaryBlue,
                            ),
                          ),
                          TextSpan(text: ' · ${s.estimatedHours} giờ'),
                        ],
                      ),
                      style: TextStyle(fontSize: 12, color: context.mutedColor),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              if (!selected)
                OutlinedButton.icon(
                  onPressed: () => onChanged(s.unit == 'kg' ? 3 : 1),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: primaryBlue,
                    side: const BorderSide(color: primaryBlue),
                    minimumSize: const Size(0, 36),
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                    shape: const StadiumBorder(),
                    visualDensity: VisualDensity.compact,
                  ),
                  icon: const Icon(Icons.add_rounded, size: 18),
                  label: const Text('Thêm'),
                )
              else
                _Stepper(
                  qty: qty,
                  unit: s.unit,
                  onMinus: () => onChanged(qty <= step ? 0 : qty - step),
                  onPlus: () => onChanged(qty + step),
                ),
            ],
          ),
          if (s.unit == 'kg' && selected) ...[
            const SizedBox(height: 10),
            Row(
              children: [
                for (final b in bags)
                  Expanded(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 3),
                      child: ChoiceChip(
                        showCheckmark: false,
                        selected: qty == b.$1,
                        onSelected: (_) => onChanged(b.$1),
                        label: SizedBox(
                          width: double.infinity,
                          child: Text(
                            '${b.$2} ${b.$3}',
                            textAlign: TextAlign.center,
                            style: const TextStyle(fontSize: 12),
                          ),
                        ),
                        labelPadding: EdgeInsets.zero,
                        padding: const EdgeInsets.symmetric(vertical: 6),
                      ),
                    ),
                  ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

class _Stepper extends StatelessWidget {
  const _Stepper({
    required this.qty,
    required this.unit,
    required this.onMinus,
    required this.onPlus,
  });

  final double qty;
  final String unit;
  final VoidCallback onMinus;
  final VoidCallback onPlus;

  @override
  Widget build(BuildContext context) {
    final text = qty % 1 == 0 ? '${qty.toInt()}' : qty.toStringAsFixed(1);
    Widget button(IconData icon, VoidCallback onTap, String label) => SizedBox(
      width: 36,
      height: 36,
      child: IconButton(
        tooltip: label,
        padding: EdgeInsets.zero,
        onPressed: onTap,
        icon: Icon(icon, size: 18, color: primaryBlue),
      ),
    );
    return Container(
      decoration: BoxDecoration(
        color: context.cardSurface,
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: primaryBlue.withValues(alpha: 0.35)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          button(Icons.remove_rounded, onMinus, 'Bớt'),
          SizedBox(
            width: 44,
            child: Text(
              '$text $unit',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontWeight: FontWeight.w800,
                fontSize: 13,
                color: context.headingColor,
              ),
            ),
          ),
          button(Icons.add_rounded, onPlus, 'Thêm'),
        ],
      ),
    );
  }
}
