import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../core/realtime_service.dart';
import '../core/api_client.dart';
import '../core/app_colors.dart';
import '../core/design_tokens.dart';
import '../core/order_service.dart';
import '../core/review_service.dart';
import '../models/models.dart';
import '../widgets/order_review_dialog.dart';
import '../widgets/order_status_badge.dart';
import '../widgets/washcare_illustrations.dart';
import '../widgets/washcare_ui.dart';
import 'customer_order_detail_page.dart';
import 'order_page.dart';

class ActiveOrdersPage extends StatefulWidget {
  const ActiveOrdersPage({super.key, this.isVisible = true});

  final bool isVisible;

  @override
  State<ActiveOrdersPage> createState() => _ActiveOrdersPageState();
}

class _ActiveOrdersPageState extends State<ActiveOrdersPage> {
  late Future<List<OrderModel>> _ordersFuture;
  String _selectedFilter =
      'all'; // all | quoted | active | completed | cancelled
  final _searchCtrl = TextEditingController();
  final Set<int> _cancelling = {};
  Map<int, ReviewModel> _reviews = {};
  Timer? _pollTimer;

  @override
  void initState() {
    super.initState();
    _ordersFuture = _loadOrders();
    // Realtime báo có thay đổi thì tải lại; polling 60 giây chỉ là dự phòng khi mất kết nối realtime.
    RealtimeService.orderTick.addListener(_onTick);
    _pollTimer = Timer.periodic(const Duration(seconds: 60), (_) {
      if (mounted && widget.isVisible && !RealtimeService.connected) {
        _refreshOrders();
      }
    });
  }

  void _onTick() {
    if (mounted && widget.isVisible) _refreshOrders();
  }

  @override
  void didUpdateWidget(covariant ActiveOrdersPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.isVisible && !oldWidget.isVisible) {
      _refreshOrders();
    }
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    _pollTimer?.cancel();
    RealtimeService.orderTick.removeListener(_onTick);
    super.dispose();
  }

  // Danh sách tải thành công gần nhất: giữ hiển thị khi lần tải sau lỗi mạng (R2-10).
  List<OrderModel> _lastOrders = const [];

  Future<List<OrderModel>> _loadOrders() async {
    if (!ApiClient.instance.isLoggedIn) return [];
    final results = await Future.wait([
      OrderService.getOrders(),
      ReviewService.getAllReviews(),
    ]);
    if (mounted) {
      _reviews = results[1] as Map<int, ReviewModel>;
    }
    return _lastOrders = results[0] as List<OrderModel>;
  }

  Future<void> _refreshOrders() async {
    final future = _loadOrders();
    if (mounted) {
      setState(() {
        _ordersFuture = future;
      });
    }
    try {
      await future;
    } catch (_) {}
  }

  Future<void> _cancelOrder(OrderModel order) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: const Text('Xác nhận hủy đơn'),
        content: Text('Bạn có chắc muốn hủy đơn ${order.displayCode} không?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Giữ lại'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: Colors.red),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Hủy đơn'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    setState(() => _cancelling.add(order.id));
    try {
      await OrderService.cancelOrder(order.id);
      if (!mounted) return;
      HapticFeedback.mediumImpact();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Đã hủy đơn ${order.displayCode}.')),
      );
      _refreshOrders();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text('Hủy đơn thất bại: $e')));
    } finally {
      if (mounted) setState(() => _cancelling.remove(order.id));
    }
  }

  Future<void> _openReview(OrderModel order) async {
    final updated = await OrderReviewDialog.show(
      context,
      order: order,
      initialReview: _reviews[order.id],
    );
    if (updated != null && mounted) {
      setState(() => _reviews[order.id] = updated);
    }
  }

  List<OrderModel> _applyFilter(List<OrderModel> all) {
    final q = _searchCtrl.text.trim().toLowerCase();
    return all.where((o) {
      final okFilter = switch (_selectedFilter) {
        'quoted' => o.isQuoted,
        'active' => o.isActive,
        'completed' => o.isCompleted,
        'cancelled' => o.isCancelled,
        _ => true,
      };
      if (!okFilter) return false;
      if (q.isEmpty) return true;
      return o.displayCode.toLowerCase().contains(q) ||
          o.id.toString() == q.replaceAll(RegExp(r'[^0-9]'), '') ||
          (o.servicesSummary?.toLowerCase().contains(q) ?? false);
    }).toList();
  }

  @override
  Widget build(BuildContext context) {
    final topPad = MediaQuery.paddingOf(context).top;
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: context.isDarkTheme
          ? SystemUiOverlayStyle.light
          : SystemUiOverlayStyle.dark,
      child: Scaffold(
        backgroundColor: context.pageSurface,
        body: StatusBarScrim(
          child: FutureBuilder<List<OrderModel>>(
            future: _ordersFuture,
            builder: (context, snap) {
              final all = snap.data ?? _lastOrders;
              final filtered = _applyFilter(all);
              final activeCount = all.where((o) => o.isActive).length;
              final quotedCount = all.where((o) => o.isQuoted).length;
              final doneCount = all.where((o) => o.isCompleted).length;

              return RefreshIndicator(
                edgeOffset: topPad + 20,
                onRefresh: _refreshOrders,
                child: CustomScrollView(
                  physics: const AlwaysScrollableScrollPhysics(),
                  slivers: [
                    SliverToBoxAdapter(
                      child: _buildCurvedHeader(
                        topPad: topPad,
                        activeCount: activeCount,
                        quotedCount: quotedCount,
                        doneCount: doneCount,
                      ),
                    ),
                    SliverToBoxAdapter(
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(16, 14, 16, 10),
                        child: _buildFilterPills(
                          allCount: all.length,
                          quotedCount: quotedCount,
                          activeCount: activeCount,
                          doneCount: doneCount,
                          cancelledCount: all
                              .where((o) => o.isCancelled)
                              .length,
                        ),
                      ),
                    ),
                    if (snap.hasError && all.isNotEmpty)
                      SliverToBoxAdapter(
                        child: Padding(
                          padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
                          child: Material(
                            color: Colors.orange.withValues(alpha: 0.12),
                            borderRadius: BorderRadius.circular(12),
                            child: ListTile(
                              dense: true,
                              leading: const Icon(
                                Icons.wifi_off_rounded,
                                color: Colors.orange,
                              ),
                              title: const Text(
                                'Chưa cập nhật được, đang hiện dữ liệu lần trước',
                              ),
                              trailing: TextButton(
                                onPressed: _refreshOrders,
                                child: const Text('Thử lại'),
                              ),
                            ),
                          ),
                        ),
                      ),
                    if (snap.connectionState == ConnectionState.waiting &&
                        all.isEmpty)
                      const SliverToBoxAdapter(
                        child: Padding(
                          padding: EdgeInsets.symmetric(horizontal: 16),
                          child: WashCareSkeletonList(
                            count: 4,
                            cardHeight: 120,
                          ),
                        ),
                      )
                    else if (snap.hasError && all.isEmpty)
                      SliverFillRemaining(
                        hasScrollBody: false,
                        child: WashCareStateView(
                          icon: Icons.wifi_off_rounded,
                          title: 'Chưa tải được đơn hàng',
                          message:
                              'Kiểm tra kết nối máy chủ WashCare và thử lại.',
                          actionLabel: 'Thử lại',
                          onAction: _refreshOrders,
                          isError: true,
                        ),
                      )
                    else if (filtered.isEmpty)
                      SliverFillRemaining(
                        hasScrollBody: false,
                        child: WashCareStateView(
                          icon: Icons.local_laundry_service_outlined,
                          title: all.isEmpty
                              ? 'Bạn chưa có đơn hàng nào'
                              : 'Không có đơn phù hợp',
                          message: all.isEmpty
                              ? 'Đặt đơn giặt ủi đầu tiên để theo dõi tiến độ trực tiếp tại đây.'
                              : 'Thử đổi bộ lọc hoặc từ khóa tìm kiếm.',
                          actionLabel: all.isEmpty
                              ? 'Đặt đơn ngay'
                              : 'Xem tất cả',
                          onAction: () async {
                            if (all.isEmpty) {
                              final placed = await Navigator.push<bool>(
                                context,
                                washCareRoute(const OrderPage()),
                              );
                              if (placed == true && mounted) _refreshOrders();
                            } else {
                              setState(() {
                                _selectedFilter = 'all';
                                _searchCtrl.clear();
                              });
                            }
                          },
                        ),
                      )
                    else
                      SliverPadding(
                        padding: EdgeInsets.fromLTRB(
                          16,
                          4,
                          16,
                          MediaQuery.paddingOf(context).bottom + 108,
                        ),
                        sliver: SliverList.builder(
                          itemCount: filtered.length,
                          itemBuilder: (context, idx) => WashCareFadeSlide(
                            delayMs: (idx * 35).clamp(0, 210),
                            child: _buildOrderCard(filtered[idx]),
                          ),
                        ),
                      ),
                  ],
                ),
              );
            },
          ),
        ),
      ),
    );
  }

  Widget _buildCurvedHeader({
    required double topPad,
    required int activeCount,
    required int quotedCount,
    required int doneCount,
  }) {
    return Container(
      color: context.cardSurface,
      padding: EdgeInsets.fromLTRB(18, topPad + 14, 18, 16),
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
                      'Đơn hàng',
                      style: TextStyle(
                        color: context.headingColor,
                        fontSize: 26,
                        fontWeight: FontWeight.w800,
                        letterSpacing: -0.6,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      '$activeCount đang xử lý · $doneCount đã hoàn thành${quotedCount > 0 ? ' · $quotedCount chờ duyệt giá' : ''}',
                      style: TextStyle(
                        color: context.mutedColor,
                        fontSize: 13,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ],
                ),
              ),
              IconButton.filledTonal(
                onPressed: _refreshOrders,
                style: IconButton.styleFrom(
                  backgroundColor: context.insetSurface,
                  foregroundColor: context.headingColor,
                ),
                icon: const Icon(Icons.refresh_rounded, size: 20),
              ),
            ],
          ),
          const SizedBox(height: 14),
          // Soft airy search bar
          TextField(
            controller: _searchCtrl,
            onChanged: (_) => setState(() {}),
            decoration: InputDecoration(
              filled: true,
              fillColor: context.insetSurface,
              hintText: 'Tìm mã đơn (GU00042) hoặc tên dịch vụ...',
              prefixIcon: Icon(
                Icons.search_rounded,
                color: context.mutedColor,
                size: 20,
              ),
              suffixIcon: _searchCtrl.text.isNotEmpty
                  ? IconButton(
                      icon: const Icon(Icons.close_rounded, size: 18),
                      onPressed: () {
                        _searchCtrl.clear();
                        setState(() {});
                      },
                    )
                  : null,
              enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(14),
                borderSide: BorderSide.none,
              ),
              focusedBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(14),
                borderSide: const BorderSide(color: primaryBlue, width: 1.4),
              ),
              contentPadding: const EdgeInsets.symmetric(
                horizontal: 14,
                vertical: 11,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildFilterPills({
    required int allCount,
    required int quotedCount,
    required int activeCount,
    required int doneCount,
    required int cancelledCount,
  }) {
    final filters = [
      ('all', 'Tất cả', allCount),
      if (quotedCount > 0) ('quoted', 'Chờ duyệt giá', quotedCount),
      ('active', 'Đang xử lý', activeCount),
      ('completed', 'Hoàn thành', doneCount),
      ('cancelled', 'Đã hủy', cancelledCount),
    ];
    return SizedBox(
      height: 38,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        itemCount: filters.length,
        separatorBuilder: (_, _) => const SizedBox(width: 8),
        itemBuilder: (context, idx) {
          final (key, label, count) = filters[idx];
          final active = _selectedFilter == key;
          return ChoiceChip(
            selected: active,
            showCheckmark: false,
            selectedColor: darkBlue,
            backgroundColor: context.cardSurface,
            label: Text('$label ($count)'),
            labelStyle: TextStyle(
              color: active ? Colors.white : context.detailColor,
              fontWeight: FontWeight.w600,
              fontSize: 12.5,
            ),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(999),
              side: BorderSide(color: active ? darkBlue : context.cardOutline),
            ),
            onSelected: (_) {
              HapticFeedback.selectionClick();
              setState(() => _selectedFilter = key);
            },
          );
        },
      ),
    );
  }

  Widget _buildOrderCard(OrderModel order) {
    final reviewed = _reviews.containsKey(order.id) || order.rating != null;
    final payText = order.isNoCharge
        ? 'Không thu tiền'
        : order.paymentStatus == 'paid'
        ? 'Đã thanh toán'
        : (order.paymentStatus == 'pending'
              ? 'Chờ xác nhận tiền'
              : 'Chưa thanh toán');
    final payColor = order.paymentStatus == 'paid'
        ? const Color(0xFF0B7A50)
        : (order.paymentStatus == 'pending'
              ? const Color(0xFFD97706)
              : context.mutedColor);

    return WashCareScaleTap(
      onTap: () async {
        await Navigator.push(
          context,
          washCareRoute(CustomerOrderDetailPage(order: order)),
        );
        _refreshOrders();
      },
      child: Container(
        margin: const EdgeInsets.only(bottom: 12),
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: order.isQuoted ? const Color(0xFFFFFBEB) : context.cardSurface,
          borderRadius: BorderRadius.circular(WashCareTokens.rLg),
          border: Border.all(
            color: order.isQuoted
                ? const Color(0xFFF59E0B)
                : context.cardOutline,
            width: order.isQuoted ? 1.5 : 1,
          ),
          boxShadow: WashCareTokens.cardShadow(context.isDarkTheme),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Text(
                  order.displayCode,
                  style: TextStyle(
                    fontWeight: FontWeight.w800,
                    fontSize: 16,
                    color: context.headingColor,
                  ),
                ),
                const SizedBox(width: 8),
                OrderStatusBadge(order: order, fontSize: 11.5),
                const Spacer(),
                Text(
                  order.formattedTotalPrice,
                  style: order.isNoCharge
                      ? TextStyle(
                          fontWeight: FontWeight.w600,
                          fontSize: 14,
                          color: context.mutedColor,
                          decoration: TextDecoration.lineThrough,
                        )
                      : const TextStyle(
                          fontWeight: FontWeight.w800,
                          fontSize: 15.5,
                          color: primaryBlue,
                        ),
                ),
                const SizedBox(width: 2),
                Icon(
                  Icons.chevron_right_rounded,
                  size: 20,
                  color: context.mutedColor,
                ),
              ],
            ),
            const SizedBox(height: 6),
            Text(
              order.servicesSummary?.isNotEmpty == true
                  ? order.servicesSummary!
                  : 'Dịch vụ giặt ủi WashCare',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w500,
                color: context.detailColor,
              ),
            ),
            const SizedBox(height: 6),
            Row(
              children: [
                Icon(
                  Icons.schedule_rounded,
                  size: 14,
                  color: context.mutedColor,
                ),
                const SizedBox(width: 4),
                Expanded(
                  child: Text(
                    'Hẹn lấy: ${order.formattedPickupTime}',
                    style: TextStyle(fontSize: 12, color: context.mutedColor),
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                Text(
                  payText,
                  style: TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w700,
                    color: payColor,
                  ),
                ),
              ],
            ),
            if (order.isActive && order.status != 'returning') ...[
              const SizedBox(height: 12),
              WashCareMiniTimeline(order: order),
            ],
            // Cả thẻ đã mở chi tiết; hàng nút chỉ hiện khi có việc khác để làm.
            if (order.isQuoted || order.canCancel || order.isCompleted) ...[
              const SizedBox(height: 12),
              Row(
                children: [
                  if (order.isQuoted)
                    Expanded(
                      child: Container(
                        padding: const EdgeInsets.symmetric(vertical: 9),
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          color: amberAccent,
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: const Text(
                          'Xem & xác nhận báo giá →',
                          style: TextStyle(
                            color: amberInk,
                            fontWeight: FontWeight.w800,
                            fontSize: 13,
                          ),
                        ),
                      ),
                    )
                  else ...[
                    if (order.canCancel)
                      OutlinedButton(
                        style: OutlinedButton.styleFrom(
                          foregroundColor: Colors.red,
                          side: const BorderSide(color: Color(0xFFFCA5A5)),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 8,
                          ),
                        ),
                        onPressed: _cancelling.contains(order.id)
                            ? null
                            : () => _cancelOrder(order),
                        child: const Text('Hủy đơn'),
                      ),
                    if (order.isCompleted)
                      OutlinedButton.icon(
                        style: OutlinedButton.styleFrom(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 8,
                          ),
                        ),
                        onPressed: () => _openReview(order),
                        icon: Icon(
                          reviewed ? Icons.star_rounded : Icons.star_outline,
                          size: 16,
                          color: amberAccent,
                        ),
                        label: Text(reviewed ? 'Xem đánh giá' : 'Đánh giá'),
                      ),
                  ],
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }
}
