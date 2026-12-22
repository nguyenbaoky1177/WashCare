import 'package:flutter/material.dart';

import '../../core/app_colors.dart';
import '../../core/design_tokens.dart';
import '../../models/models.dart';
import '../order_status_badge.dart';
import '../washcare_illustrations.dart';

/// Phần đơn hàng của Trang chủ, đổi theo tình huống của khách:
/// đơn cần khách xác nhận giá đứng đầu và nổi bật; đơn đang xử lý hiện gọn kèm việc sắp diễn ra;
/// khách chưa từng đặt thấy 3 bước dịch vụ; không có đơn đang chạy thì không hiện khối trống.
class HomeOrdersSection extends StatelessWidget {
  const HomeOrdersSection({
    super.key,
    required this.orders,
    required this.lastDone,
    required this.isNewCustomer,
    required this.onReorder,
    required this.onOpen,
    required this.onSeeAll,
  });

  static const maxRows = 3;

  /// API trả tối đa 20 đơn mỗi nhóm; chạm mức đó thì ghi "20+" thay vì số sai.
  static String count(int n) => n >= 20 ? '20+' : '$n';

  final List<OrderModel> orders;
  final OrderModel? lastDone;
  final bool isNewCustomer;
  final Future<void> Function(OrderModel) onReorder;
  final ValueChanged<OrderModel> onOpen;
  final VoidCallback onSeeAll;

  @override
  Widget build(BuildContext context) {
    if (orders.isEmpty) {
      if (lastDone case final last?) {
        return _ReorderCard(order: last, onReorder: () => onReorder(last));
      }
      return isNewCustomer ? const _HowItWorks() : const SizedBox.shrink();
    }
    final waiting = orders.where((o) => o.isQuoted).toList();
    final running = orders.where((o) => !o.isQuoted).toList();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Một đơn chờ duyệt giá: thẻ đầy đủ. Nhiều đơn: gom một khối để không chiếm hết trang chủ.
        if (waiting.length == 1) ...[
          _QuoteCard(order: waiting.first, onTap: () => onOpen(waiting.first)),
          const SizedBox(height: 10),
        ] else if (waiting.length > 1) ...[
          _QuoteGroupCard(orders: waiting, onOpen: onOpen, onSeeAll: onSeeAll),
          const SizedBox(height: 10),
        ],
        if (running.isNotEmpty) ...[
          Padding(
            padding: const EdgeInsets.only(top: 6, bottom: 8),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    'Đơn đang xử lý (${count(running.length)})',
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w800,
                      color: context.headingColor,
                    ),
                  ),
                ),
                if (running.length > maxRows)
                  TextButton(
                    onPressed: onSeeAll,
                    child: const Text('Xem tất cả'),
                  ),
              ],
            ),
          ),
          Container(
            decoration: BoxDecoration(
              color: context.cardSurface,
              borderRadius: BorderRadius.circular(WashCareTokens.rLg),
              border: Border.all(color: context.cardOutline),
            ),
            clipBehavior: Clip.antiAlias,
            child: Column(
              children: [
                for (final (i, o) in running.take(maxRows).indexed) ...[
                  if (i > 0) Divider(height: 1, color: context.cardOutline),
                  _OrderRow(order: o, onTap: () => onOpen(o)),
                ],
              ],
            ),
          ),
        ],
      ],
    );
  }
}

class _QuoteCard extends StatelessWidget {
  const _QuoteCard({required this.order, required this.onTap});

  final OrderModel order;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final dark = context.isDarkTheme;
    return Material(
      color: dark ? const Color(0xFF3A2C0A) : const Color(0xFFFFF8E6),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(WashCareTokens.rLg),
        side: const BorderSide(color: Color(0xFFF0B429)),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  const Icon(
                    Icons.scale_rounded,
                    size: 18,
                    color: Color(0xFFB7791F),
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      'Cần bạn xác nhận giá · ${order.displayCode}',
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w800,
                        color: dark ? Colors.white : const Color(0xFF7A4A00),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              Text(
                'Tiệm đã cân đồ. Giá mới ${order.formattedTotalPrice}, '
                'tiệm chỉ giặt sau khi bạn đồng ý.',
                style: TextStyle(
                  fontSize: 13.5,
                  height: 1.4,
                  color: context.detailColor,
                ),
              ),
              const SizedBox(height: 12),
              SizedBox(
                width: double.infinity,
                child: FilledButton(
                  style: FilledButton.styleFrom(
                    backgroundColor: amberAccent,
                    foregroundColor: amberInk,
                    minimumSize: const Size(0, 46),
                  ),
                  onPressed: onTap,
                  child: const Text('Xem báo giá & xác nhận'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _QuoteGroupCard extends StatelessWidget {
  const _QuoteGroupCard({
    required this.orders,
    required this.onOpen,
    required this.onSeeAll,
  });

  final List<OrderModel> orders;
  final ValueChanged<OrderModel> onOpen;
  final VoidCallback onSeeAll;

  @override
  Widget build(BuildContext context) {
    final dark = context.isDarkTheme;
    final ink = dark ? Colors.white : const Color(0xFF7A4A00);
    final line = const Color(0xFFF0B429).withValues(alpha: 0.45);
    final shown = orders.take(HomeOrdersSection.maxRows).toList();
    return Container(
      decoration: BoxDecoration(
        color: dark ? const Color(0xFF3A2C0A) : const Color(0xFFFFF8E6),
        borderRadius: BorderRadius.circular(WashCareTokens.rLg),
        border: Border.all(color: const Color(0xFFF0B429)),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 10),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    const Icon(
                      Icons.scale_rounded,
                      size: 18,
                      color: Color(0xFFB7791F),
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        '${HomeOrdersSection.count(orders.length)} đơn chờ bạn xác nhận giá',
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w800,
                          color: ink,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                Text(
                  'Tiệm đã cân đồ, chỉ giặt sau khi bạn đồng ý.',
                  style: TextStyle(fontSize: 13, color: context.detailColor),
                ),
              ],
            ),
          ),
          for (final o in shown) ...[
            Divider(height: 1, color: line),
            InkWell(
              onTap: () => onOpen(o),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 11, 10, 11),
                child: Row(
                  children: [
                    Text(
                      o.displayCode,
                      style: TextStyle(
                        fontWeight: FontWeight.w800,
                        color: context.headingColor,
                      ),
                    ),
                    const Spacer(),
                    Text(
                      o.formattedTotalPrice,
                      style: TextStyle(
                        fontWeight: FontWeight.w700,
                        color: context.detailColor,
                      ),
                    ),
                    const SizedBox(width: 10),
                    const Text(
                      'Xác nhận',
                      style: TextStyle(
                        fontWeight: FontWeight.w800,
                        color: Color(0xFFB7791F),
                      ),
                    ),
                    const Icon(
                      Icons.chevron_right_rounded,
                      color: Color(0xFFB7791F),
                    ),
                  ],
                ),
              ),
            ),
          ],
          if (orders.length > shown.length) ...[
            Divider(height: 1, color: line),
            SizedBox(
              width: double.infinity,
              child: TextButton(
                onPressed: onSeeAll,
                style: TextButton.styleFrom(foregroundColor: ink),
                child: Text(
                  'Xem cả ${HomeOrdersSection.count(orders.length)} đơn',
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _OrderRow extends StatelessWidget {
  const _OrderRow({required this.order, required this.onTap});

  final OrderModel order;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 12, 10, 12),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Text(
                        order.displayCode,
                        style: TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w800,
                          color: context.headingColor,
                        ),
                      ),
                      const SizedBox(width: 8),
                      Flexible(
                        child: OrderStatusBadge(order: order, fontSize: 11),
                      ),
                    ],
                  ),
                  if (order.nextStepHint case final hint?) ...[
                    const SizedBox(height: 4),
                    Text(
                      hint,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 12.5,
                        color: context.mutedColor,
                      ),
                    ),
                  ],
                  if (WashCareMiniTimeline.stepOf(order) case final step
                      when step >= 0) ...[
                    const SizedBox(height: 8),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(99),
                      child: LinearProgressIndicator(
                        value: (step + 1) / 7,
                        minHeight: 4,
                        color: primaryBlue,
                        backgroundColor: context.cardOutline,
                      ),
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(width: 8),
            Text(
              order.formattedTotalPrice,
              style: TextStyle(
                fontWeight: FontWeight.w700,
                color: order.isNoCharge
                    ? context.mutedColor
                    : context.detailColor,
                decoration: order.isNoCharge
                    ? TextDecoration.lineThrough
                    : null,
              ),
            ),
            Icon(Icons.chevron_right_rounded, color: context.mutedColor),
          ],
        ),
      ),
    );
  }
}

class _ReorderCard extends StatefulWidget {
  const _ReorderCard({required this.order, required this.onReorder});

  final OrderModel order;
  final Future<void> Function() onReorder;

  @override
  State<_ReorderCard> createState() => _ReorderCardState();
}

class _ReorderCardState extends State<_ReorderCard> {
  bool _busy = false;

  @override
  Widget build(BuildContext context) {
    final o = widget.order;
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 14, 12, 14),
      decoration: BoxDecoration(
        color: context.cardSurface,
        borderRadius: BorderRadius.circular(WashCareTokens.rLg),
        border: Border.all(color: context.cardOutline),
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Đơn gần nhất · ${o.displayCode}',
                  style: TextStyle(fontSize: 12.5, color: context.mutedColor),
                ),
                const SizedBox(height: 2),
                Text(
                  o.servicesSummary ?? 'Dịch vụ giặt ủi',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                    color: context.headingColor,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 10),
          FilledButton.tonalIcon(
            onPressed: _busy
                ? null
                : () async {
                    setState(() => _busy = true);
                    await widget.onReorder();
                    if (mounted) setState(() => _busy = false);
                  },
            icon: const Icon(Icons.replay_rounded, size: 18),
            label: const Text('Đặt lại'),
          ),
        ],
      ),
    );
  }
}

class _HowItWorks extends StatelessWidget {
  const _HowItWorks();

  static const _steps = [
    (
      Icons.event_available_rounded,
      'Đặt lịch',
      'Chọn dịch vụ và giờ tiệm đến lấy đồ',
    ),
    (
      Icons.scale_rounded,
      'Tiệm cân & báo giá',
      'Bạn đồng ý giá rồi tiệm mới giặt',
    ),
    (
      Icons.local_shipping_rounded,
      'Giao tận nơi',
      'Thanh toán khi nhận hoặc chuyển khoản',
    ),
  ];

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: context.cardSurface,
        borderRadius: BorderRadius.circular(WashCareTokens.rLg),
        border: Border.all(color: context.cardOutline),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'WashCare hoạt động thế nào?',
            style: TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w800,
              color: context.headingColor,
            ),
          ),
          const SizedBox(height: 12),
          for (final (i, (icon, title, text)) in _steps.indexed)
            Padding(
              padding: EdgeInsets.only(top: i == 0 ? 0 : 12),
              child: Row(
                children: [
                  CircleAvatar(
                    radius: 18,
                    backgroundColor: context.isDarkTheme
                        ? const Color(0xFF1E2B45)
                        : paleBlue,
                    child: Icon(icon, size: 18, color: primaryBlue),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '${i + 1}. $title',
                          style: TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w700,
                            color: context.headingColor,
                          ),
                        ),
                        Text(
                          text,
                          style: TextStyle(
                            fontSize: 12.5,
                            color: context.mutedColor,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}
