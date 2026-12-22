import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/api_client.dart';
import '../../core/app_colors.dart';
import '../../core/design_tokens.dart';
import '../../models/models.dart';
import '../washcare_illustrations.dart';

/// Khung chung cho các mục trong Chi tiết đơn: icon, tiêu đề, nội dung.
class DetailSection extends StatelessWidget {
  const DetailSection({
    super.key,
    required this.icon,
    required this.title,
    required this.child,
  });

  final IconData icon;
  final String title;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: 14),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: context.cardSurface,
        borderRadius: BorderRadius.circular(WashCareTokens.rLg),
        border: Border.all(color: context.cardOutline),
        boxShadow: WashCareTokens.cardShadow(context.isDarkTheme),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 34,
                height: 34,
                decoration: BoxDecoration(
                  color: paleBlue,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(icon, color: primaryBlue, size: 18),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  title,
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w800,
                    color: context.headingColor,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          child,
        ],
      ),
    );
  }
}

/// Báo giá chờ khách: đồng ý thì tiệm giặt, từ chối thì tiệm trả lại đồ.
class QuoteDecisionCard extends StatelessWidget {
  const QuoteDecisionCard({
    super.key,
    required this.order,
    required this.busy,
    required this.onDecide,
  });

  final OrderModel order;
  final bool busy;
  final ValueChanged<bool> onDecide;

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: 14),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: const Color(0xFFFFFBEB),
        borderRadius: BorderRadius.circular(WashCareTokens.rLg),
        border: Border.all(color: const Color(0xFFF59E0B), width: 1.5),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Row(
            children: [
              Icon(Icons.receipt_long_rounded, color: Color(0xFFD97706)),
              SizedBox(width: 8),
              Text(
                'Xác nhận báo giá từ tiệm',
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w800,
                  color: Color(0xFF92400E),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            'Tổng tiền thực tế sau khi cân/đếm${order.itemCount != null ? ' (${order.itemCount} món)' : ''}: ${order.formattedTotalPrice}',
            style: const TextStyle(
              fontWeight: FontWeight.w700,
              color: Color(0xFF78350F),
            ),
          ),
          const SizedBox(height: 6),
          const Text(
            'Tiệm chỉ bắt đầu giặt sau khi bạn đồng ý. Nếu từ chối, tiệm mang trả lại đồ và không thu tiền.',
            style: TextStyle(fontSize: 12.5, color: Color(0xFF78350F)),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: FilledButton.icon(
                  style: FilledButton.styleFrom(
                    backgroundColor: const Color(0xFF0B7A50),
                  ),
                  onPressed: busy ? null : () => onDecide(true),
                  icon: const Icon(Icons.check_circle_outline, size: 18),
                  label: const Text('Đồng ý giặt'),
                ),
              ),
              const SizedBox(width: 10),
              OutlinedButton(
                style: OutlinedButton.styleFrom(
                  foregroundColor: Colors.red,
                  side: const BorderSide(color: Colors.red),
                ),
                onPressed: busy ? null : () => onDecide(false),
                child: const Text('Từ chối'),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// Tiến trình đơn theo 7 mốc; mặc định thu gọn quanh mốc hiện tại.
class OrderTimelineCard extends StatefulWidget {
  const OrderTimelineCard({super.key, required this.order});

  final OrderModel order;

  /// Mốc hiện tại, -1 nếu đơn đã dừng (hủy / trả lại đồ).
  static int stepOf(OrderModel o) => switch (o.status) {
    'pending' => 0,
    'received' || 'confirmed' => 1,
    'quoted' => 2,
    'washing' => 3,
    'done' => 4,
    'delivering' => 5,
    'completed' => 6,
    _ => -1,
  };

  @override
  State<OrderTimelineCard> createState() => _OrderTimelineCardState();
}

class _OrderTimelineCardState extends State<OrderTimelineCard> {
  bool _expanded = false;

  static const _stages = [
    (
      'pending',
      'Chờ lấy đồ',
      'Tiệm đã nhận đơn và hẹn giờ thu gom',
      Icons.schedule_rounded,
    ),
    (
      'received',
      'Đã lấy đồ',
      'Đồ đang về tiệm để cân/đếm và kiểm tra',
      Icons.inventory_2_outlined,
    ),
    (
      'quoted',
      'Chờ xác nhận giá',
      'Tiệm đã cân/đếm và gửi báo giá thực tế',
      Icons.receipt_long_outlined,
    ),
    (
      'washing',
      'Đang giặt',
      'Đang phân loại, giặt sạch và sấy thơm',
      Icons.local_laundry_service_outlined,
    ),
    (
      'done',
      'Đã giặt xong',
      'Đồ đã đóng gói, sẵn sàng giao trả',
      Icons.check_circle_outline,
    ),
    (
      'delivering',
      'Đang giao',
      'Nhân viên đang trên đường giao trả đồ',
      Icons.local_shipping_outlined,
    ),
    (
      'completed',
      'Hoàn thành',
      'Đã giao đủ đồ sạch và hoàn tất đơn',
      Icons.task_alt_rounded,
    ),
  ];

  int get _step => OrderTimelineCard.stepOf(widget.order);

  @override
  Widget build(BuildContext context) {
    final step = _step;
    final current = _stages[step];
    return Container(
      margin: const EdgeInsets.only(bottom: 14),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: context.cardSurface,
        borderRadius: BorderRadius.circular(WashCareTokens.rLg),
        border: Border.all(color: context.cardOutline),
        boxShadow: WashCareTokens.cardShadow(context.isDarkTheme),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Bước ${step + 1}/7 · ${current.$2}',
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w800,
                        color: context.headingColor,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      current.$3,
                      style: TextStyle(
                        fontSize: 12.5,
                        color: context.mutedColor,
                      ),
                    ),
                  ],
                ),
              ),
              TextButton(
                onPressed: () {
                  HapticFeedback.selectionClick();
                  setState(() => _expanded = !_expanded);
                },
                child: Text(
                  _expanded ? 'Thu gọn' : 'Chi tiết',
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          WashCareMiniTimeline(order: widget.order),
          AnimatedCrossFade(
            duration: WashCareTokens.normal,
            sizeCurve: WashCareTokens.easeOut,
            crossFadeState: _expanded
                ? CrossFadeState.showSecond
                : CrossFadeState.showFirst,
            firstChild: const SizedBox.shrink(),
            secondChild: Padding(
              padding: const EdgeInsets.only(top: 16),
              child: Column(
                children: List.generate(_stages.length, (i) {
                  final stage = _stages[i];
                  final done = i <= step;
                  final isCurrent = i == step;
                  final last = i == _stages.length - 1;
                  return IntrinsicHeight(
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Column(
                          children: [
                            Container(
                              width: 24,
                              height: 24,
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                gradient: done ? brandGradient : null,
                                color: done ? null : context.insetSurface,
                                border: Border.all(
                                  color: isCurrent
                                      ? aquaAccent
                                      : (done
                                            ? Colors.transparent
                                            : context.cardOutline),
                                  width: isCurrent ? 2 : 1,
                                ),
                              ),
                              child: Icon(
                                stage.$4,
                                size: 12,
                                color: done ? Colors.white : context.mutedColor,
                              ),
                            ),
                            if (!last)
                              Expanded(
                                child: Container(
                                  width: 2,
                                  margin: const EdgeInsets.symmetric(
                                    vertical: 3,
                                  ),
                                  color: i < step
                                      ? primaryBlue
                                      : context.cardOutline,
                                ),
                              ),
                          ],
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Padding(
                            padding: EdgeInsets.only(bottom: last ? 0 : 12),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  stage.$2,
                                  style: TextStyle(
                                    fontWeight: isCurrent
                                        ? FontWeight.w800
                                        : FontWeight.w600,
                                    fontSize: 13,
                                    color: done
                                        ? context.headingColor
                                        : context.mutedColor,
                                  ),
                                ),
                                Text(
                                  stage.$3,
                                  style: TextStyle(
                                    fontSize: 11.5,
                                    color: context.mutedColor,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ),
                  );
                }),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Ảnh mặt cân và ảnh bàn giao để khách đối chiếu.
class OrderPhotosCard extends StatelessWidget {
  const OrderPhotosCard({super.key, required this.order});

  final OrderModel order;

  @override
  Widget build(BuildContext context) {
    final token = ApiClient.instance.token ?? '';
    Widget tile(String label, String rawUrl) {
      final url = rawUrl.startsWith('http')
          ? rawUrl
          : '${ApiClient.hostUrl}$rawUrl';
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: TextStyle(
              fontWeight: FontWeight.w700,
              fontSize: 13,
              color: context.headingColor,
            ),
          ),
          const SizedBox(height: 8),
          ClipRRect(
            borderRadius: BorderRadius.circular(14),
            child: Image.network(
              url,
              headers: rawUrl.startsWith('/api/')
                  ? {'Authorization': 'Bearer $token'}
                  : null,
              height: 190,
              width: double.infinity,
              fit: BoxFit.cover,
              errorBuilder: (_, _, _) => Container(
                height: 80,
                alignment: Alignment.center,
                color: context.insetSurface,
                child: const Text('Không tải được ảnh'),
              ),
            ),
          ),
        ],
      );
    }

    return DetailSection(
      icon: Icons.photo_camera_outlined,
      title: 'Hình ảnh đối chiếu tại tiệm',
      child: Column(
        children: [
          if (order.scalePhotoUrl?.isNotEmpty ?? false)
            tile('Ảnh mặt cân tại tiệm', order.scalePhotoUrl!),
          if ((order.scalePhotoUrl?.isNotEmpty ?? false) &&
              (order.deliveryPhotoUrl?.isNotEmpty ?? false))
            const SizedBox(height: 14),
          if (order.deliveryPhotoUrl?.isNotEmpty ?? false)
            tile('Ảnh bàn giao đồ sạch', order.deliveryPhotoUrl!),
        ],
      ),
    );
  }
}
