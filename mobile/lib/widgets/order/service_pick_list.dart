import 'package:flutter/material.dart';

import '../../core/app_colors.dart';
import '../../models/models.dart';
import '../service_tint.dart';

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
    // Chia theo nhóm (giặt sấy, đồ gia dụng, giày, giặt hấp) để khách lướt nhanh tới loại đồ của mình.
    final groups = <String, List<ServiceModel>>{};
    for (final s in services) {
      groups
          .putIfAbsent(s.category.isEmpty ? 'Khác' : s.category, () => [])
          .add(s);
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (final (gi, g) in groups.entries.indexed) ...[
          Padding(
            padding: EdgeInsets.fromLTRB(4, gi == 0 ? 0 : 16, 4, 8),
            child: Text(
              g.key.toUpperCase(),
              style: TextStyle(
                fontSize: 11.5,
                fontWeight: FontWeight.w800,
                letterSpacing: 0.8,
                color: context.mutedColor,
              ),
            ),
          ),
          Container(
            decoration: BoxDecoration(
              color: context.cardSurface,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: context.cardOutline),
            ),
            clipBehavior: Clip.antiAlias,
            child: Column(
              children: [
                for (final (i, s) in g.value.indexed) ...[
                  if (i > 0)
                    Divider(height: 1, indent: 62, color: context.cardOutline),
                  _Row(
                    service: s,
                    qty: quantities[s.id] ?? 0,
                    bags: bags,
                    onChanged: (q) => onChanged(s, q),
                  ),
                ],
              ],
            ),
          ),
        ],
      ],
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
    final (bg, fg) = serviceTint(context, s.category);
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
                  color: selected ? fg : bg,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(
                  s.iconData,
                  size: 19,
                  color: selected ? Colors.white : fg,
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
                SizedBox(
                  width: 36,
                  height: 36,
                  child: IconButton.outlined(
                    tooltip: 'Thêm ${s.name}',
                    padding: EdgeInsets.zero,
                    style: IconButton.styleFrom(
                      foregroundColor: primaryBlue,
                      side: BorderSide(
                        color: primaryBlue.withValues(alpha: 0.45),
                      ),
                    ),
                    onPressed: () => onChanged(s.unit == 'kg' ? 3 : 1),
                    icon: const Icon(Icons.add_rounded, size: 20),
                  ),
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
                        selectedColor: primaryBlue,
                        backgroundColor: context.cardSurface,
                        side: BorderSide(
                          color: qty == b.$1
                              ? primaryBlue
                              : context.cardOutline,
                        ),
                        labelStyle: TextStyle(
                          fontWeight: FontWeight.w600,
                          color: qty == b.$1
                              ? Colors.white
                              : context.detailColor,
                        ),
                        onSelected: (_) => onChanged(b.$1),
                        label: SizedBox(
                          width: double.infinity,
                          child: Text(
                            '${b.$2} ${b.$3}',
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              fontSize: 12,
                              color: qty == b.$1
                                  ? Colors.white
                                  : context.detailColor,
                            ),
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
