import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../core/app_colors.dart';
import '../core/design_tokens.dart';
import '../core/notification_service.dart';
import '../core/order_service.dart';
import '../models/notification_model.dart';
import '../widgets/washcare_ui.dart';
import 'customer_order_detail_page.dart';

class NotificationsPage extends StatefulWidget {
  const NotificationsPage({super.key});

  @override
  State<NotificationsPage> createState() => _NotificationsPageState();
}

class _NotificationsPageState extends State<NotificationsPage> {
  late Future<List<NotificationModel>> _future;
  String _filter = 'all'; // all | unread

  @override
  void initState() {
    super.initState();
    _future = NotificationService.getNotifications();
  }

  Future<void> _refresh() async {
    final f = NotificationService.getNotifications();
    if (mounted) setState(() => _future = f);
    try {
      await f;
    } catch (_) {}
  }

  Future<void> _markAll() async {
    await NotificationService.markAllAsRead();
    HapticFeedback.selectionClick();
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Đã đánh dấu tất cả là đã đọc.')),
    );
    _refresh();
  }

  Future<void> _open(NotificationModel item) async {
    if (!item.isRead) {
      await NotificationService.markAsRead(item.id);
      _refresh();
    }
    if (item.orderId == null || !mounted) return;
    try {
      final order = await OrderService.getOrderDetail(item.orderId!);
      if (order != null && mounted) {
        Navigator.push(
          context,
          washCareRoute(CustomerOrderDetailPage(order: order)),
        );
      }
    } catch (_) {}
  }

  String _timeAgo(DateTime dt) {
    final diff = DateTime.now().difference(dt);
    if (diff.inMinutes < 1) return 'Vừa xong';
    if (diff.inMinutes < 60) return '${diff.inMinutes} phút trước';
    if (diff.inHours < 24) return '${diff.inHours} giờ trước';
    return '${dt.day.toString().padLeft(2, '0')}/${dt.month.toString().padLeft(2, '0')}';
  }

  @override
  Widget build(BuildContext context) {
    final topPad = MediaQuery.paddingOf(context).top;
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light,
      child: Scaffold(
        backgroundColor: context.pageSurface,
        body: FutureBuilder<List<NotificationModel>>(
          future: _future,
          builder: (context, snap) {
            final all = snap.data ?? [];
            final unreadCount = all.where((n) => !n.isRead).length;
            final list = _filter == 'unread'
                ? all.where((n) => !n.isRead).toList()
                : all;

            return RefreshIndicator(
              edgeOffset: topPad + 20,
              onRefresh: _refresh,
              child: CustomScrollView(
                physics: const AlwaysScrollableScrollPhysics(),
                slivers: [
                  SliverToBoxAdapter(
                    child: Container(
                      decoration: const BoxDecoration(
                        gradient: heroGradient,
                        borderRadius: BorderRadius.vertical(
                          bottom: Radius.circular(28),
                        ),
                      ),
                      clipBehavior: Clip.antiAlias,
                      child: Stack(
                        children: [
                          const Positioned.fill(child: WashCareBubblesBackdrop()),
                          Padding(
                            padding: EdgeInsets.fromLTRB(
                              12,
                              topPad + 10,
                              16,
                              20,
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  children: [
                                    IconButton(
                                      icon: const Icon(
                                        Icons.arrow_back_ios_new_rounded,
                                        color: Colors.white,
                                        size: 20,
                                      ),
                                      onPressed: () => Navigator.pop(context),
                                    ),
                                    Expanded(
                                      child: Text(
                                        'Thông báo${unreadCount > 0 ? ' ($unreadCount)' : ''}',
                                        style: const TextStyle(
                                          color: Colors.white,
                                          fontSize: 20,
                                          fontWeight: FontWeight.w800,
                                        ),
                                      ),
                                    ),
                                    if (unreadCount > 0)
                                      TextButton(
                                        onPressed: _markAll,
                                        child: const Text(
                                          'Đọc tất cả',
                                          style: TextStyle(
                                            color: Color(0xFF7DD3FC),
                                            fontWeight: FontWeight.w700,
                                          ),
                                        ),
                                      ),
                                  ],
                                ),
                                const SizedBox(height: 8),
                                Padding(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 8,
                                  ),
                                  child: Row(
                                    children: [
                                      _pill('all', 'Tất cả (${all.length})'),
                                      const SizedBox(width: 8),
                                      _pill('unread', 'Chưa đọc ($unreadCount)'),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  if (snap.connectionState == ConnectionState.waiting &&
                      all.isEmpty)
                    const SliverToBoxAdapter(
                      child: Padding(
                        padding: EdgeInsets.all(16),
                        child: WashCareSkeletonList(count: 5, cardHeight: 82),
                      ),
                    )
                  else if (list.isEmpty)
                    SliverFillRemaining(
                      hasScrollBody: false,
                      child: WashCareStateView(
                        icon: Icons.notifications_off_outlined,
                        title: _filter == 'unread'
                            ? 'Bạn đã đọc hết thông báo'
                            : 'Chưa có thông báo nào',
                        message:
                            'Mọi cập nhật tiến độ đơn giặt ủi sẽ hiển thị tại đây.',
                      ),
                    )
                  else
                    SliverPadding(
                      padding: const EdgeInsets.fromLTRB(16, 16, 16, 28),
                      sliver: SliverList.builder(
                        itemCount: list.length,
                        itemBuilder: (context, i) {
                          final item = list[i];
                          return WashCareFadeSlide(
                            delayMs: (i * 30).clamp(0, 180),
                            child: WashCareScaleTap(
                              onTap: () => _open(item),
                              child: Container(
                                margin: const EdgeInsets.only(bottom: 10),
                                padding: const EdgeInsets.all(14),
                                decoration: BoxDecoration(
                                  color: item.isRead
                                      ? context.cardSurface
                                      : paleBlue.withValues(alpha: 0.7),
                                  borderRadius: BorderRadius.circular(
                                    WashCareTokens.rLg,
                                  ),
                                  border: Border.all(
                                    color: item.isRead
                                        ? context.cardOutline
                                        : primaryBlue.withValues(alpha: 0.35),
                                  ),
                                ),
                                child: Row(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Container(
                                      width: 40,
                                      height: 40,
                                      decoration: BoxDecoration(
                                        gradient: item.isRead
                                            ? null
                                            : brandGradient,
                                        color: item.isRead
                                            ? context.insetSurface
                                            : null,
                                        borderRadius: BorderRadius.circular(12),
                                      ),
                                      child: Icon(
                                        Icons.local_laundry_service_outlined,
                                        size: 20,
                                        color: item.isRead
                                            ? primaryBlue
                                            : Colors.white,
                                      ),
                                    ),
                                    const SizedBox(width: 12),
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Row(
                                            children: [
                                              Expanded(
                                                child: Text(
                                                  item.title,
                                                  style: TextStyle(
                                                    fontWeight: FontWeight.w800,
                                                    fontSize: 14,
                                                    color: context.headingColor,
                                                  ),
                                                ),
                                              ),
                                              Text(
                                                _timeAgo(item.createdAt),
                                                style: TextStyle(
                                                  fontSize: 11.5,
                                                  color: context.mutedColor,
                                                ),
                                              ),
                                            ],
                                          ),
                                          const SizedBox(height: 4),
                                          Text(
                                            item.message,
                                            style: TextStyle(
                                              fontSize: 13,
                                              color: context.detailColor,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          );
                        },
                      ),
                    ),
                ],
              ),
            );
          },
        ),
      ),
    );
  }

  Widget _pill(String key, String label) {
    final active = _filter == key;
    return GestureDetector(
      onTap: () {
        HapticFeedback.selectionClick();
        setState(() => _filter = key);
      },
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        decoration: BoxDecoration(
          color: active ? amberAccent : Colors.white.withValues(alpha: 0.12),
          borderRadius: BorderRadius.circular(999),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w700,
            color: active ? amberInk : Colors.white,
          ),
        ),
      ),
    );
  }
}
