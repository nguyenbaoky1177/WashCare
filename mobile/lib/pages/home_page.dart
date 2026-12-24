import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../core/api_client.dart';
import '../core/app_colors.dart';
import '../core/format.dart';
import '../core/notification_service.dart';
import '../core/order_service.dart';
import '../core/profile_cache.dart';
import '../core/realtime_service.dart';
import '../core/service_cache.dart';
import '../core/settings_service.dart';
import '../models/models.dart';
import '../widgets/home/home_header.dart';
import '../widgets/home/home_orders_section.dart';
import '../widgets/home/service_catalog.dart';
import '../widgets/home/suggest_sheet.dart';
import '../widgets/push_denied_card.dart';
import '../widgets/washcare_ui.dart';
import 'customer_order_detail_page.dart';
import 'notifications_page.dart';
import 'order_page.dart';
import 'support_chat_page.dart';
import 'vouchers_page.dart';

/// Trang chủ khách hàng: đặt đơn, việc cần xác nhận, đơn đang chạy, bảng giá.
/// Dữ liệu tự làm mới khi có sự kiện realtime hoặc khi quay lại tab.
class HomePage extends StatefulWidget {
  const HomePage({super.key, this.isVisible = true, this.onOpenOrders});

  final bool isVisible;

  /// Chuyển sang tab Đơn hàng (nút "Xem tất cả").
  final VoidCallback? onOpenOrders;

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  ProfileModel? _profile;
  List<ServiceModel> _services = [];
  bool _servicesLoading = true;
  bool _servicesFailed = false;
  List<OrderModel> _orders = [];

  /// Đơn hoàn thành gần nhất, chỉ tải khi không còn đơn đang chạy (để gợi ý "Đặt lại").
  OrderModel? _lastDone;
  bool _historyLoaded = false;
  ShopSettingsModel _shop = const ShopSettingsModel();

  @override
  void initState() {
    super.initState();
    _load();
    RealtimeService.orderTick.addListener(_onOrderTick);
  }

  @override
  void didUpdateWidget(covariant HomePage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.isVisible && !oldWidget.isVisible) {
      NotificationService.refreshUnread();
      _loadOrders();
    }
  }

  @override
  void dispose() {
    RealtimeService.orderTick.removeListener(_onOrderTick);
    super.dispose();
  }

  void _onOrderTick() {
    if (widget.isVisible) _loadOrders();
  }

  Future<void> _load({bool force = false}) =>
      Future.wait([_loadServices(force), _loadOrders(), _loadMeta(force)]);

  Future<void> _loadServices(bool force) async {
    setState(() {
      _servicesLoading = true;
      _servicesFailed = false;
    });
    try {
      final list = await ServiceCache.getServices(forceNetwork: force);
      if (mounted) setState(() => _services = list);
    } catch (_) {
      if (mounted) setState(() => _servicesFailed = true);
    } finally {
      if (mounted) setState(() => _servicesLoading = false);
    }
  }

  Future<void> _loadOrders() async {
    if (!ApiClient.instance.isLoggedIn) return;
    try {
      final list = await OrderService.getActiveOrders();
      final done = list.isEmpty
          ? await OrderService.getOrders(status: 'Completed')
          : const <OrderModel>[];
      if (!mounted) return;
      setState(() {
        _orders = list;
        if (list.isEmpty) {
          _lastDone = done.firstOrNull;
          _historyLoaded = true;
        }
      });
    } catch (_) {
      // Lỗi mạng: giữ danh sách đang hiện, khách kéo xuống để thử lại.
    }
  }

  Future<void> _loadMeta(bool force) async {
    final results = await Future.wait<Object?>([
      ProfileCache.getProfile(forceNetwork: force),
      SettingsService.getSettings(force: force),
      NotificationService.refreshUnread(),
    ]);
    if (!mounted) return;
    setState(() {
      _profile = results[0] as ProfileModel?;
      _shop = results[1] as ShopSettingsModel;
    });
  }

  Future<void> _openOrderPage([Map<int, double> preset = const {}]) async {
    final placed = await Navigator.push<bool>(
      context,
      washCareRoute(OrderPage(initialQuantities: preset)),
    );
    if (placed == true && mounted) _loadOrders();
  }

  void _orderService(ServiceModel s) =>
      _openOrderPage({s.id: s.unit == 'kg' ? 3 : 1});

  Future<void> _reorder(OrderModel o) async {
    final detail = await OrderService.getOrderDetail(o.id)
        .catchError((_) => null);
    if (!mounted) return;
    if (detail == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Chưa tải được đơn cũ, hãy thử lại.')),
      );
      return;
    }
    _openOrderPage({
      for (final i in detail.items)
        if (i.serviceId != null) i.serviceId!: i.quantity,
    });
  }

  Future<void> _openOrder(OrderModel o) async {
    await Navigator.push(
      context,
      washCareRoute(CustomerOrderDetailPage(order: o)),
    );
    _loadOrders();
  }

  String get _tagline => _shop.freeShipFrom > 0
      ? 'Lấy và giao tận nơi · miễn phí ship đơn từ ${formatVnd(_shop.freeShipFrom)}'
      : 'Lấy và giao tận nơi mỗi ngày';

  @override
  Widget build(BuildContext context) {
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light,
      child: Scaffold(
        backgroundColor: context.pageSurface,
        body: StatusBarScrim(
          color: nightBlue,
          child: RefreshIndicator(
            edgeOffset: MediaQuery.paddingOf(context).top + 20,
            onRefresh: () => _load(force: true),
            child: ListView(
              padding: EdgeInsets.zero,
              children: [
                HomeHeader(
                  shopName: _shop.shopName,
                  userName: _profile?.fullName.trim(),
                  tagline: _tagline,
                  onOrder: _openOrderPage,
                  onSuggest: () => showSuggestSheet(
                    context,
                    _services,
                    (id) =>
                        _orderService(_services.firstWhere((s) => s.id == id)),
                  ),
                  onNotifications: () async {
                    await Navigator.push(
                      context,
                      washCareRoute(const NotificationsPage()),
                    );
                    NotificationService.refreshUnread();
                  },
                ),
                const PushDeniedCard(),
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 14, 16, 0),
                  child: Row(
                    children: [
                      Expanded(
                        child: _HomeQuickCard(
                          icon: Icons.confirmation_number_rounded,
                          title: 'Kho voucher',
                          subtitle: 'Mã giảm & freeship',
                          accent: context.isDarkTheme
                              ? amberAccent
                              : const Color(0xFFD97706),
                          tint: context.isDarkTheme
                              ? amberAccent.withValues(alpha: 0.16)
                              : const Color(0xFFFFF4DC),
                          onTap: () => Navigator.push(
                            context,
                            washCareRoute(const VouchersPage()),
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: _HomeQuickCard(
                          icon: Icons.chat_bubble_rounded,
                          title: 'Nhắn tin hỗ trợ',
                          subtitle: 'Tư vấn trực tiếp',
                          accent: context.accentColor,
                          tint: context.accentSurface,
                          onTap: () => Navigator.push(
                            context,
                            washCareRoute(const SupportChatPage()),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
                  child: HomeOrdersSection(
                    orders: _orders,
                    lastDone: _lastDone,
                    isNewCustomer: _historyLoaded && _lastDone == null,
                    onReorder: _reorder,
                    onOpen: _openOrder,
                    onSeeAll: widget.onOpenOrders ?? () {},
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 22, 16, 0),
                  child: ServiceCatalog(
                    services: _services,
                    loading: _servicesLoading,
                    failed: _servicesFailed,
                    onRetry: () => _loadServices(true),
                    onOpen: (s) => showServiceDetailSheet(
                      context,
                      s,
                      () => _orderService(s),
                    ),
                    onOrder: _orderService,
                  ),
                ),
                // Chừa chỗ cho thanh điều hướng nổi.
                SizedBox(height: MediaQuery.paddingOf(context).bottom + 104),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _HomeQuickCard extends StatelessWidget {
  const _HomeQuickCard({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.accent,
    required this.tint,
    required this.onTap,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final Color accent;
  final Color tint;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: '$title, $subtitle',
      child: WashCareScaleTap(
        onTap: onTap,
        child: Container(
          decoration: BoxDecoration(
            color: context.cardSurface,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: context.cardOutline),
            boxShadow: context.isDarkTheme
                ? null
                : [
                    BoxShadow(
                      color: darkBlue.withValues(alpha: 0.05),
                      blurRadius: 12,
                      offset: const Offset(0, 4),
                    ),
                  ],
          ),
          padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 11),
          child: Row(
            children: [
              Container(
                width: 38,
                height: 38,
                decoration: BoxDecoration(
                  color: tint,
                  borderRadius: BorderRadius.circular(11),
                ),
                child: Icon(icon, color: accent, size: 20),
              ),
              const SizedBox(width: 9),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontWeight: FontWeight.w800,
                        fontSize: 13.5,
                        color: context.headingColor,
                      ),
                    ),
                    const SizedBox(height: 1),
                    Text(
                      subtitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 11.5,
                        color: context.mutedColor,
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
  }
}
