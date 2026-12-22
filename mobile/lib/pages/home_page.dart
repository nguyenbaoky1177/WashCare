import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';

import '../core/realtime_service.dart';
import '../core/api_client.dart';
import '../core/app_colors.dart';
import '../core/app_settings.dart';
import '../core/design_tokens.dart';
import '../core/notification_service.dart';
import '../core/order_service.dart';
import '../core/profile_cache.dart';
import '../core/service_cache.dart';
import '../core/settings_service.dart';
import '../models/models.dart';
import '../widgets/push_denied_card.dart';
import '../widgets/order_status_badge.dart';
import '../widgets/washcare_illustrations.dart';
import '../widgets/washcare_ui.dart';
import 'customer_order_detail_page.dart';
import 'notifications_page.dart';
import 'order_page.dart';

class HomePage extends StatefulWidget {
  const HomePage({super.key, this.isVisible = true});

  final bool isVisible;

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  late Future<ProfileModel?> _profileFuture;
  late Future<List<ServiceModel>> _servicesFuture;
  late Future<List<OrderModel>> _activeOrdersFuture;
  ShopSettingsModel _shop = const ShopSettingsModel();
  LoyaltyModel? _loyalty;
  String _selectedCategory = '';
  final _searchCtrl = TextEditingController();

  @override
  void initState() {
    super.initState();
    _profileFuture = ProfileCache.getProfile();
    _servicesFuture = ServiceCache.getServices();
    _activeOrdersFuture = _loadActiveOrders();
    _loadMeta();
    RealtimeService.orderTick.addListener(_onTick);
  }

  void _onTick() {
    if (mounted && widget.isVisible) {
      setState(() {
        _activeOrdersFuture = _loadActiveOrders();
      });
    }
  }

  @override
  void didUpdateWidget(covariant HomePage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.isVisible && !oldWidget.isVisible) {
      _loadUnreadCount();
      setState(() {
        _activeOrdersFuture = _loadActiveOrders();
      });
    }
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    RealtimeService.orderTick.removeListener(_onTick);
    super.dispose();
  }

  Future<void> _loadMeta() async {
    final results = await Future.wait<Object?>([
      SettingsService.getSettings(),
      SettingsService.getLoyalty(),
      NotificationService.refreshUnread(),
    ]);
    if (!mounted) return;
    setState(() {
      _shop = results[0] as ShopSettingsModel;
      _loyalty = results[1] as LoyaltyModel?;
    });
  }

  void _loadUnreadCount() => NotificationService.refreshUnread();

  Future<List<OrderModel>> _loadActiveOrders() async {
    if (!ApiClient.instance.isLoggedIn) return [];
    try {
      return await OrderService.getActiveOrders();
    } catch (_) {
      return [];
    }
  }

  Future<void> _refresh() async {
    setState(() {
      _profileFuture = ProfileCache.getProfile(forceNetwork: true);
      _servicesFuture = ServiceCache.getServices(forceNetwork: true);
      _activeOrdersFuture = _loadActiveOrders();
    });
    await Future.wait([
      _profileFuture,
      _servicesFuture,
      _activeOrdersFuture,
      _loadMeta(),
    ]);
  }

  Future<void> _openOrderPage() async {
    final placed = await Navigator.push<bool>(
      context,
      washCareRoute(const OrderPage()),
    );
    if (placed == true && mounted) {
      _refresh();
    }
  }

  Future<void> _callHotline() async {
    final phone = _shop.shopPhone.isNotEmpty ? _shop.shopPhone : '19001234';
    final uri = Uri.parse('tel:$phone');
    if (await canLaunchUrl(uri)) await launchUrl(uri);
  }

  String _formatMoney(double amount) => amount
      .toStringAsFixed(0)
      .replaceAllMapped(RegExp(r'\B(?=(\d{3})+(?!\d))'), (m) => '.');

  String? _servicePhotoUrl(ServiceModel s) {
    final raw = s.imageUrl ?? '';
    if (raw.isEmpty || raw.toLowerCase().endsWith('.svg')) return null;
    return raw.startsWith('http') ? raw : '${ApiClient.hostUrl}$raw';
  }

  void _openSuggestSheet(List<ServiceModel> services) {
    final noteCtrl = TextEditingController();
    String itemType = 'quần áo';
    String material = 'cotton';
    bool urgent = false;
    bool loading = false;
    Map<String, dynamic>? result;
    String? error;

    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: context.cardSurface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(26)),
      ),
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheet) {
          Future<void> runSuggest() async {
            setSheet(() {
              loading = true;
              error = null;
            });
            try {
              final res = await SettingsService.suggest(
                itemType: itemType,
                material: material,
                note: noteCtrl.text.trim(),
                urgent: urgent,
              );
              setSheet(() {
                result = res;
                loading = false;
              });
            } catch (e) {
              setSheet(() {
                error = e.toString();
                loading = false;
              });
            }
          }

          return Padding(
            padding: EdgeInsets.fromLTRB(
              20,
              14,
              20,
              MediaQuery.of(ctx).viewInsets.bottom + 24,
            ),
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Center(
                    child: Container(
                      width: 42,
                      height: 4,
                      decoration: BoxDecoration(
                        color: Colors.black26,
                        borderRadius: BorderRadius.circular(99),
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),
                  Row(
                    children: [
                      Container(
                        width: 42,
                        height: 42,
                        decoration: BoxDecoration(
                          gradient: brandGradient,
                          borderRadius: BorderRadius.circular(13),
                        ),
                        child: const Icon(
                          Icons.auto_awesome,
                          color: Colors.white,
                          size: 20,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Gợi ý gói giặt phù hợp',
                              style: TextStyle(
                                fontSize: 17,
                                fontWeight: FontWeight.w800,
                                color: context.headingColor,
                              ),
                            ),
                            Text(
                              'Chọn loại đồ và chất liệu để nhận đề xuất ngay',
                              style: TextStyle(
                                fontSize: 12,
                                color: context.mutedColor,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  Row(
                    children: [
                      Expanded(
                        child: DropdownButtonFormField<String>(
                          initialValue: itemType,
                          decoration: const InputDecoration(
                            labelText: 'Loại đồ',
                          ),
                          items:
                              const [
                                    'quần áo',
                                    'vest',
                                    'đầm',
                                    'giày',
                                    'chăn',
                                    'gấu bông',
                                  ]
                                  .map(
                                    (v) => DropdownMenuItem(
                                      value: v,
                                      child: Text(v),
                                    ),
                                  )
                                  .toList(),
                          onChanged: (v) =>
                              setSheet(() => itemType = v ?? 'quần áo'),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: DropdownButtonFormField<String>(
                          initialValue: material,
                          decoration: const InputDecoration(
                            labelText: 'Chất liệu',
                          ),
                          items:
                              const ['cotton', 'lụa', 'len', 'da', 'jean', 'dạ']
                                  .map(
                                    (v) => DropdownMenuItem(
                                      value: v,
                                      child: Text(v),
                                    ),
                                  )
                                  .toList(),
                          onChanged: (v) =>
                              setSheet(() => material = v ?? 'cotton'),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: noteCtrl,
                    decoration: const InputDecoration(
                      labelText: 'Mô tả thêm (tùy chọn)',
                      hintText: 'VD: Áo vest công sở, cổ áo hơi ố...',
                    ),
                  ),
                  CheckboxListTile(
                    value: urgent,
                    contentPadding: EdgeInsets.zero,
                    controlAffinity: ListTileControlAffinity.leading,
                    title: const Text('Cần lấy gấp trong ngày'),
                    onChanged: (v) => setSheet(() => urgent = v ?? false),
                  ),
                  SizedBox(
                    width: double.infinity,
                    child: FilledButton.icon(
                      onPressed: loading ? null : runSuggest,
                      icon: const Icon(Icons.auto_awesome, size: 18),
                      label: Text(loading ? 'Đang phân tích...' : 'Xem gợi ý'),
                    ),
                  ),
                  if (error != null) ...[
                    const SizedBox(height: 10),
                    Text(error!, style: const TextStyle(color: Colors.red)),
                  ],
                  if (result != null) ...[
                    const SizedBox(height: 14),
                    if ((result!['tip']?.toString() ?? '').isNotEmpty)
                      Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: paleBlue,
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Row(
                          children: [
                            const Icon(
                              Icons.tips_and_updates_outlined,
                              color: primaryBlue,
                              size: 18,
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                result!['tip'].toString(),
                                style: const TextStyle(
                                  fontSize: 12.5,
                                  color: darkBlue,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    const SizedBox(height: 10),
                    ...((result!['suggestions'] as List?) ?? []).map((item) {
                      final map = item as Map<String, dynamic>;
                      final sid = (map['serviceId'] as num?)?.toInt();
                      final svc = services
                          .where((s) => s.id == sid)
                          .firstOrNull;
                      if (svc == null) return const SizedBox.shrink();
                      return ListTile(
                        contentPadding: EdgeInsets.zero,
                        leading: Container(
                          width: 40,
                          height: 40,
                          decoration: BoxDecoration(
                            color: paleBlue,
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: Icon(svc.iconData, color: primaryBlue),
                        ),
                        title: Text(
                          svc.name,
                          style: const TextStyle(fontWeight: FontWeight.w700),
                        ),
                        subtitle: Text(map['reason']?.toString() ?? ''),
                        trailing: Text(
                          '${svc.formattedPrice}đ',
                          style: const TextStyle(
                            fontWeight: FontWeight.w800,
                            color: primaryBlue,
                          ),
                        ),
                        onTap: () {
                          Navigator.pop(ctx);
                          _openOrderPage();
                        },
                      );
                    }),
                  ],
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final topPad = MediaQuery.paddingOf(context).top;
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light,
      child: Scaffold(
        backgroundColor: context.pageSurface,
        body: StatusBarScrim(
          color: const Color(0xFF07132B),
          child: RefreshIndicator(
            edgeOffset: topPad + 20,
            onRefresh: _refresh,
            child: FutureBuilder<List<ServiceModel>>(
              future: _servicesFuture,
              builder: (context, svcSnap) {
                final allServices = svcSnap.data ?? [];
                final categories = [
                  '',
                  ...allServices
                      .map((s) => s.category)
                      .where((c) => c.isNotEmpty)
                      .toSet(),
                ];
                final q = _searchCtrl.text.trim().toLowerCase();
                final filtered = allServices.where((s) {
                  final okCat =
                      _selectedCategory.isEmpty ||
                      s.category == _selectedCategory;
                  final okQ =
                      q.isEmpty ||
                      s.name.toLowerCase().contains(q) ||
                      s.description.toLowerCase().contains(q);
                  return okCat && okQ;
                }).toList();
                final showBento =
                    _selectedCategory.isEmpty &&
                    q.isEmpty &&
                    filtered.length >= 3;

                return ListView(
                  padding: EdgeInsets.zero,
                  children: [
                    // 1. IMMERSIVE FULL-BLEED CURVED HERO WITH 60FPS ANIMATED WASHER
                    _buildImmersiveHero(topPad, allServices),
                    const PushDeniedCard(),

                    // 2. LIVE ORDER TRACKER WITH 7-STAGE VISUAL TIMELINE
                    FutureBuilder<List<OrderModel>>(
                      future: _activeOrdersFuture,
                      builder: (context, snap) {
                        final orders = snap.data ?? [];
                        if (orders.isEmpty) return const SizedBox.shrink();
                        return Padding(
                          padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
                          child: WashCareFadeSlide(
                            delayMs: 60,
                            child: _buildActiveOrdersSpotlight(orders),
                          ),
                        );
                      },
                    ),

                    // 3. SERVICES BENTO GRID & VISUAL GALLERY
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 22, 16, 10),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            crossAxisAlignment: CrossAxisAlignment.end,
                            children: [
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    const Text(
                                      'DỊCH VỤ NỔI BẬT',
                                      style: TextStyle(
                                        fontSize: 11,
                                        fontWeight: FontWeight.w800,
                                        letterSpacing: 1.5,
                                        color: primaryBlue,
                                      ),
                                    ),
                                    const SizedBox(height: 2),
                                    Text(
                                      AppSettings.text(
                                        context,
                                        'Chọn gói giặt phù hợp',
                                        'Choose your care package',
                                      ),
                                      style: TextStyle(
                                        fontSize: 21,
                                        fontWeight: FontWeight.w800,
                                        letterSpacing: -0.5,
                                        color: context.headingColor,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 12),
                          TextField(
                            controller: _searchCtrl,
                            onChanged: (_) => setState(() {}),
                            decoration: InputDecoration(
                              hintText:
                                  'Tìm nhanh: giặt sấy, vest, sneaker, chăn...',
                              prefixIcon: const Icon(
                                Icons.search_rounded,
                                size: 20,
                              ),
                              suffixIcon: _searchCtrl.text.isNotEmpty
                                  ? IconButton(
                                      icon: const Icon(
                                        Icons.close_rounded,
                                        size: 18,
                                      ),
                                      onPressed: () {
                                        _searchCtrl.clear();
                                        setState(() {});
                                      },
                                    )
                                  : null,
                            ),
                          ),
                          if (categories.length > 1) ...[
                            const SizedBox(height: 12),
                            SizedBox(
                              height: 36,
                              child: ListView.separated(
                                scrollDirection: Axis.horizontal,
                                itemCount: categories.length,
                                separatorBuilder: (_, _) =>
                                    const SizedBox(width: 8),
                                itemBuilder: (context, idx) {
                                  final cat = categories[idx];
                                  final active = _selectedCategory == cat;
                                  return ChoiceChip(
                                    label: Text(cat.isEmpty ? 'Tất cả' : cat),
                                    selected: active,
                                    showCheckmark: false,
                                    selectedColor: darkBlue,
                                    backgroundColor: context.cardSurface,
                                    labelStyle: TextStyle(
                                      color: active
                                          ? Colors.white
                                          : context.detailColor,
                                      fontWeight: FontWeight.w600,
                                      fontSize: 13,
                                    ),
                                    shape: RoundedRectangleBorder(
                                      borderRadius: BorderRadius.circular(999),
                                      side: BorderSide(
                                        color: active
                                            ? darkBlue
                                            : context.cardOutline,
                                      ),
                                    ),
                                    onSelected: (_) {
                                      HapticFeedback.selectionClick();
                                      setState(() => _selectedCategory = cat);
                                    },
                                  );
                                },
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),

                    if (svcSnap.connectionState == ConnectionState.waiting &&
                        allServices.isEmpty)
                      const Padding(
                        padding: EdgeInsets.fromLTRB(16, 4, 16, 16),
                        child: WashCareSkeletonList(count: 3, cardHeight: 100),
                      )
                    else if (svcSnap.hasError && allServices.isEmpty)
                      WashCareStateView(
                        icon: Icons.wifi_off_rounded,
                        title: 'Chưa tải được bảng giá',
                        message:
                            'Kiểm tra kết nối máy chủ WashCare rồi thử lại.',
                        actionLabel: 'Thử lại',
                        onAction: _refresh,
                        isError: true,
                      )
                    else if (filtered.isEmpty)
                      WashCareStateView(
                        icon: Icons.search_off_rounded,
                        title: 'Không tìm thấy dịch vụ',
                        message: 'Thử từ khóa khác hoặc chọn "Tất cả".',
                        actionLabel: 'Xem tất cả',
                        onAction: () => setState(() {
                          _selectedCategory = '';
                          _searchCtrl.clear();
                        }),
                      )
                    else ...[
                      if (showBento) ...[
                        // Asymmetric Bento Spotlight Row (1 tall featured + 2 stacked visual tiles)
                        Padding(
                          padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
                          child: WashCareFadeSlide(
                            delayMs: 100,
                            child: _buildBentoSpotlight(
                              filtered.take(3).toList(),
                            ),
                          ),
                        ),
                        if (filtered.length > 3)
                          Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 16),
                            child: _buildPhotoGrid(filtered.skip(3).toList()),
                          ),
                      ] else
                        Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 16),
                          child: _buildPhotoGrid(filtered),
                        ),
                    ],

                    // 4. HOLOGRAPHIC VIP LOYALTY MEMBERSHIP CARD
                    if (_loyalty != null && _loyalty!.everyOrders > 0)
                      Padding(
                        padding: const EdgeInsets.fromLTRB(16, 20, 16, 0),
                        child: WashCareFadeSlide(
                          delayMs: 140,
                          child: WashCareVipCard(loyalty: _loyalty!),
                        ),
                      ),

                    // 5. COMPACT FOOTER SUPPORT BAR
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
                      child: _buildFooterSupport(),
                    ),

                    // Safe clearance for Floating Glass Bottom Navigation
                    SizedBox(
                      height: MediaQuery.paddingOf(context).bottom + 104,
                    ),
                  ],
                );
              },
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildImmersiveHero(double topPad, List<ServiceModel> services) {
    final freeShipText = _shop.freeShipFrom > 0
        ? 'Miễn phí ship đơn từ ${_formatMoney(_shop.freeShipFrom)}đ'
        : 'Thu gom & giao tận cửa mỗi ngày';

    return Container(
      decoration: const BoxDecoration(
        gradient: heroGradient,
        borderRadius: BorderRadius.vertical(bottom: Radius.circular(32)),
      ),
      clipBehavior: Clip.antiAlias,
      child: Stack(
        children: [
          const Positioned.fill(child: WashCareBubblesBackdrop()),
          Padding(
            padding: EdgeInsets.fromLTRB(18, topPad + 12, 18, 22),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Translucent Glass Brand Topbar inside Hero
                Row(
                  children: [
                    const WashCareBrandMark(size: 38),
                    const SizedBox(width: 10),
                    Expanded(
                      child: FutureBuilder<ProfileModel?>(
                        future: _profileFuture,
                        builder: (context, snap) {
                          final name = snap.data?.fullName.trim();
                          return Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                _shop.shopName,
                                style: const TextStyle(
                                  fontSize: 17,
                                  fontWeight: FontWeight.w800,
                                  letterSpacing: -0.3,
                                  color: Colors.white,
                                ),
                              ),
                              if (name != null && name.isNotEmpty)
                                Text(
                                  'Xin chào, $name',
                                  style: TextStyle(
                                    fontSize: 12,
                                    color: Colors.white.withValues(alpha: 0.72),
                                  ),
                                  overflow: TextOverflow.ellipsis,
                                ),
                            ],
                          );
                        },
                      ),
                    ),
                    WashCareScaleTap(
                      onTap: () async {
                        await Navigator.push(
                          context,
                          washCareRoute(const NotificationsPage()),
                        );
                        _loadUnreadCount();
                      },
                      child: Container(
                        width: 42,
                        height: 42,
                        decoration: BoxDecoration(
                          color: Colors.white.withValues(alpha: 0.12),
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(
                            color: Colors.white.withValues(alpha: 0.18),
                          ),
                        ),
                        child: Stack(
                          alignment: Alignment.center,
                          children: [
                            const Icon(
                              Icons.notifications_none_rounded,
                              color: Colors.white,
                              size: 23,
                            ),
                            ValueListenableBuilder<int>(
                              valueListenable: NotificationService.unread,
                              builder: (context, unread, _) => unread == 0
                                  ? const SizedBox.shrink()
                                  : Positioned(
                                      right: 3,
                                      top: 3,
                                      child: Container(
                                        constraints: const BoxConstraints(
                                          minWidth: 17,
                                        ),
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 4,
                                          vertical: 1,
                                        ),
                                        decoration: BoxDecoration(
                                          color: amberAccent,
                                          borderRadius: BorderRadius.circular(
                                            9,
                                          ),
                                        ),
                                        child: Text(
                                          unread > 99 ? '99+' : '$unread',
                                          textAlign: TextAlign.center,
                                          semanticsLabel:
                                              '$unread thông báo chưa đọc',
                                          style: const TextStyle(
                                            color: Color(0xFF1F1300),
                                            fontSize: 10.5,
                                            fontWeight: FontWeight.w800,
                                          ),
                                        ),
                                      ),
                                    ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 14),

                // Editorial 2-Column Split: Copy on Left, 60fps 3D Washer on Right
                Row(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 5,
                            ),
                            decoration: BoxDecoration(
                              color: Colors.white.withValues(alpha: 0.11),
                              borderRadius: BorderRadius.circular(999),
                              border: Border.all(
                                color: Colors.white.withValues(alpha: 0.16),
                              ),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                const Icon(
                                  Icons.local_shipping_outlined,
                                  color: Color(0xFF7DD3FC),
                                  size: 13,
                                ),
                                const SizedBox(width: 5),
                                Flexible(
                                  child: Text(
                                    freeShipText,
                                    style: const TextStyle(
                                      color: Colors.white,
                                      fontSize: 11,
                                      fontWeight: FontWeight.w600,
                                    ),
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(height: 10),
                          const Text.rich(
                            TextSpan(
                              text: 'Giặt sạch, thơm lâu, ',
                              children: [
                                TextSpan(
                                  text: 'giao tận cửa.',
                                  style: TextStyle(color: Color(0xFF7DD3FC)),
                                ),
                              ],
                            ),
                            style: TextStyle(
                              color: Colors.white,
                              fontSize: 21,
                              fontWeight: FontWeight.w800,
                              height: 1.2,
                              letterSpacing: -0.4,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    const WashCareAnimatedWasher(size: 92),
                  ],
                ),

                const SizedBox(height: 14),

                // Primary CTA Row
                Row(
                  children: [
                    Expanded(
                      child: WashCareScaleTap(
                        onTap: _openOrderPage,
                        child: Container(
                          height: 48,
                          decoration: BoxDecoration(
                            gradient: const LinearGradient(
                              colors: [Color(0xFFFFC247), amberAccent],
                            ),
                            borderRadius: BorderRadius.circular(15),
                            boxShadow: [
                              BoxShadow(
                                color: amberAccent.withValues(alpha: 0.36),
                                blurRadius: 16,
                                offset: const Offset(0, 6),
                              ),
                            ],
                          ),
                          child: const Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Text(
                                'Đặt đơn ngay',
                                style: TextStyle(
                                  color: amberInk,
                                  fontWeight: FontWeight.w800,
                                  fontSize: 15,
                                ),
                              ),
                              SizedBox(width: 6),
                              Icon(
                                Icons.arrow_forward_rounded,
                                color: amberInk,
                                size: 19,
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    WashCareScaleTap(
                      onTap: () => _openSuggestSheet(services),
                      child: Container(
                        height: 48,
                        padding: const EdgeInsets.symmetric(horizontal: 16),
                        decoration: BoxDecoration(
                          color: Colors.white.withValues(alpha: 0.11),
                          borderRadius: BorderRadius.circular(15),
                          border: Border.all(
                            color: Colors.white.withValues(alpha: 0.24),
                          ),
                        ),
                        child: const Row(
                          children: [
                            Icon(
                              Icons.auto_awesome,
                              color: Color(0xFF7DD3FC),
                              size: 18,
                            ),
                            SizedBox(width: 6),
                            Text(
                              'Gợi ý',
                              style: TextStyle(
                                color: Colors.white,
                                fontWeight: FontWeight.w700,
                                fontSize: 14,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _openOrder(OrderModel o) async {
    await Navigator.push(
      context,
      washCareRoute(CustomerOrderDetailPage(order: o)),
    );
    _refresh();
  }

  /// Đơn cần khách làm gì đó (xác nhận báo giá) luôn đứng đầu; các đơn khác hiện dạng dòng gọn.
  Widget _buildActiveOrdersSpotlight(List<OrderModel> all) {
    final orders = [
      ...all.where((o) => o.isQuoted),
      ...all.where((o) => !o.isQuoted),
    ];
    final primary = orders.first;
    final others = orders.skip(1).take(2).toList();
    final extraCount = orders.length - 1 - others.length;
    return Column(
      children: [
        _buildSpotlightCard(primary),
        for (final o in others)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Material(
              color: o.isQuoted ? const Color(0xFFFFFBEB) : context.cardSurface,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(WashCareTokens.rLg),
                side: BorderSide(
                  color: o.isQuoted
                      ? const Color(0xFFF59E0B)
                      : context.cardOutline,
                ),
              ),
              clipBehavior: Clip.antiAlias,
              child: InkWell(
                onTap: () => _openOrder(o),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 12,
                  ),
                  child: Row(
                    children: [
                      Text(
                        o.displayCode,
                        style: TextStyle(
                          fontWeight: FontWeight.w800,
                          color: context.headingColor,
                        ),
                      ),
                      const SizedBox(width: 8),
                      OrderStatusBadge(order: o, fontSize: 11),
                      const Spacer(),
                      Text(
                        o.formattedTotalPrice,
                        style: TextStyle(
                          fontWeight: FontWeight.w700,
                          color: context.detailColor,
                        ),
                      ),
                      Icon(
                        Icons.chevron_right_rounded,
                        color: context.mutedColor,
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        if (extraCount > 0)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Text(
              '+ $extraCount đơn khác trong mục Đơn hàng',
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: context.mutedColor,
              ),
            ),
          ),
      ],
    );
  }

  Widget _buildSpotlightCard(OrderModel primary) {
    return WashCareScaleTap(
      onTap: () => _openOrder(primary),
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: primary.isQuoted
              ? const Color(0xFFFFFBEB)
              : context.cardSurface,
          borderRadius: BorderRadius.circular(WashCareTokens.rXl),
          border: Border.all(
            color: primary.isQuoted
                ? const Color(0xFFF59E0B)
                : context.cardOutline,
            width: primary.isQuoted ? 1.5 : 1,
          ),
          boxShadow: WashCareTokens.cardShadow(context.isDarkTheme),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Text(
                  primary.displayCode,
                  style: TextStyle(
                    fontWeight: FontWeight.w800,
                    fontSize: 16,
                    color: context.headingColor,
                  ),
                ),
                const SizedBox(width: 8),
                OrderStatusBadge(order: primary, fontSize: 11.5),
                const Spacer(),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 5,
                  ),
                  decoration: BoxDecoration(
                    color: primary.isQuoted ? amberAccent : paleBlue,
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Text(
                    primary.isQuoted ? 'Xác nhận giá' : 'Chi tiết →',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: primary.isQuoted ? amberInk : brandDark,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            Text(
              primary.servicesSummary?.isNotEmpty == true
                  ? '${primary.servicesSummary} · ${primary.formattedTotalPrice}'
                  : primary.formattedTotalPrice,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(fontSize: 12.5, color: context.mutedColor),
            ),
            const SizedBox(height: 14),
            if (primary.isQuoted) ...[
              Text(
                'Tiệm đã cân đồ và chờ bạn đồng ý giá trước khi giặt.',
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: Colors.brown.shade700,
                ),
              ),
              const SizedBox(height: 12),
            ],
            WashCareMiniTimeline(order: primary),
          ],
        ),
      ),
    );
  }

  /// Asymmetric Bento Spotlight: 1 tall featured card (left) + 2 stacked photo tiles (right)
  Widget _buildBentoSpotlight(List<ServiceModel> top3) {
    return SizedBox(
      height: 224,
      child: Row(
        children: [
          Expanded(
            flex: 11,
            child: _buildBentoPhotoTile(top3[0], featured: true),
          ),
          const SizedBox(width: 10),
          Expanded(
            flex: 10,
            child: Column(
              children: [
                Expanded(child: _buildBentoPhotoTile(top3[1])),
                const SizedBox(height: 10),
                Expanded(child: _buildBentoPhotoTile(top3[2])),
              ],
            ),
          ),
        ],
      ),
    );
  }

  void _openServiceDetailSheet(ServiceModel s) {
    final url = _servicePhotoUrl(s);
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: context.cardSurface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(26)),
      ),
      builder: (ctx) => Padding(
        padding: EdgeInsets.fromLTRB(
          20,
          14,
          20,
          MediaQuery.paddingOf(ctx).bottom + 20,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Center(
              child: Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: Colors.black26,
                  borderRadius: BorderRadius.circular(99),
                ),
              ),
            ),
            const SizedBox(height: 16),
            ClipRRect(
              borderRadius: BorderRadius.circular(18),
              child: SizedBox(
                height: 150,
                width: double.infinity,
                child: WashCareNetworkImage(
                  url: url,
                  fallback: _fallbackVisual(s),
                ),
              ),
            ),
            const SizedBox(height: 14),
            Row(
              children: [
                if (s.category.isNotEmpty)
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 9,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: paleBlue,
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: Text(
                      s.category,
                      style: const TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                        color: brandDark,
                      ),
                    ),
                  ),
                const Spacer(),
                Icon(
                  Icons.schedule_rounded,
                  size: 15,
                  color: context.mutedColor,
                ),
                const SizedBox(width: 4),
                Text(
                  'Xử lý ~${s.estimatedHours} giờ',
                  style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w600,
                    color: context.mutedColor,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              s.name,
              style: TextStyle(
                fontSize: 20,
                fontWeight: FontWeight.w800,
                color: context.headingColor,
              ),
            ),
            if (s.description.isNotEmpty) ...[
              const SizedBox(height: 6),
              Text(
                s.description,
                style: TextStyle(
                  fontSize: 13.5,
                  height: 1.45,
                  color: context.mutedColor,
                ),
              ),
            ],
            const SizedBox(height: 16),
            Row(
              children: [
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Đơn giá niêm yết',
                      style: TextStyle(
                        fontSize: 11.5,
                        color: context.mutedColor,
                      ),
                    ),
                    Text(
                      '${s.formattedPrice}đ / ${s.unit}',
                      style: const TextStyle(
                        fontSize: 19,
                        fontWeight: FontWeight.w800,
                        color: primaryBlue,
                      ),
                    ),
                  ],
                ),
                const Spacer(),
                FilledButton.icon(
                  style: FilledButton.styleFrom(
                    backgroundColor: amberAccent,
                    foregroundColor: amberInk,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 20,
                      vertical: 13,
                    ),
                  ),
                  onPressed: () {
                    Navigator.pop(ctx);
                    _openOrderPage();
                  },
                  icon: const Icon(Icons.add_shopping_cart_rounded, size: 18),
                  label: const Text('Đặt dịch vụ này'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildBentoPhotoTile(ServiceModel s, {bool featured = false}) {
    final url = _servicePhotoUrl(s);
    return WashCareScaleTap(
      onTap: () => _openServiceDetailSheet(s),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(WashCareTokens.rLg),
        child: Stack(
          fit: StackFit.expand,
          children: [
            WashCareNetworkImage(url: url, fallback: _fallbackVisual(s)),
            // Deep atmospheric bottom gradient scrim for effortless text legibility
            DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [
                    nightBlue.withValues(alpha: 0.08),
                    nightBlue.withValues(alpha: 0.30),
                    nightBlue.withValues(alpha: 0.88),
                  ],
                ),
              ),
            ),
            Padding(
              padding: EdgeInsets.all(featured ? 14 : 11),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (featured)
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: amberAccent,
                        borderRadius: BorderRadius.circular(999),
                      ),
                      child: const Text(
                        'Phổ biến nhất',
                        style: TextStyle(
                          fontSize: 10.5,
                          fontWeight: FontWeight.w800,
                          color: amberInk,
                        ),
                      ),
                    )
                  else if (s.category.isNotEmpty)
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 7,
                        vertical: 2.5,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.22),
                        borderRadius: BorderRadius.circular(999),
                      ),
                      child: Text(
                        s.category,
                        style: const TextStyle(
                          fontSize: 9.5,
                          fontWeight: FontWeight.w700,
                          color: Colors.white,
                        ),
                      ),
                    ),
                  const Spacer(),
                  Text(
                    s.name,
                    maxLines: featured ? 2 : 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.w800,
                      fontSize: featured ? 16 : 13.5,
                      height: 1.2,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Row(
                    children: [
                      Text(
                        '${s.formattedPrice}đ',
                        style: TextStyle(
                          color: const Color(0xFF7DD3FC),
                          fontWeight: FontWeight.w800,
                          fontSize: featured ? 14.5 : 12.5,
                        ),
                      ),
                      Text(
                        '/${s.unit}',
                        style: TextStyle(
                          color: Colors.white.withValues(alpha: 0.78),
                          fontSize: 11,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildPhotoGrid(List<ServiceModel> items) {
    return GridView.builder(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      itemCount: items.length,
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 2,
        crossAxisSpacing: 12,
        mainAxisSpacing: 12,
        childAspectRatio: 0.86,
      ),
      itemBuilder: (context, idx) {
        final s = items[idx];
        final url = _servicePhotoUrl(s);
        return WashCareFadeSlide(
          delayMs: (idx * 40).clamp(0, 220),
          child: WashCareScaleTap(
            onTap: () => _openServiceDetailSheet(s),
            child: Container(
              decoration: BoxDecoration(
                color: context.cardSurface,
                borderRadius: BorderRadius.circular(WashCareTokens.rLg),
                border: Border.all(color: context.cardOutline),
                boxShadow: WashCareTokens.cardShadow(context.isDarkTheme),
              ),
              clipBehavior: Clip.antiAlias,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    flex: 5,
                    child: Stack(
                      fit: StackFit.expand,
                      children: [
                        WashCareNetworkImage(
                          url: url,
                          fallback: _fallbackVisual(s),
                        ),
                        if (s.category.isNotEmpty)
                          Positioned(
                            left: 8,
                            top: 8,
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 8,
                                vertical: 3,
                              ),
                              decoration: BoxDecoration(
                                color: nightBlue.withValues(alpha: 0.72),
                                borderRadius: BorderRadius.circular(999),
                              ),
                              child: Text(
                                s.category,
                                style: const TextStyle(
                                  fontSize: 10,
                                  fontWeight: FontWeight.w700,
                                  color: Colors.white,
                                ),
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                  Expanded(
                    flex: 4,
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(11, 9, 11, 10),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            s.name,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontWeight: FontWeight.w700,
                              fontSize: 13.5,
                              height: 1.2,
                              color: context.headingColor,
                            ),
                          ),
                          const Spacer(),
                          Row(
                            children: [
                              Text(
                                '${s.formattedPrice}đ',
                                style: const TextStyle(
                                  fontWeight: FontWeight.w800,
                                  fontSize: 14,
                                  color: primaryBlue,
                                ),
                              ),
                              Text(
                                '/${s.unit}',
                                style: TextStyle(
                                  fontSize: 11,
                                  color: context.mutedColor,
                                ),
                              ),
                              const Spacer(),
                              Text(
                                '${s.estimatedHours}h',
                                style: TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w600,
                                  color: context.mutedColor,
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  List<Color> _categoryPalette(ServiceModel s) {
    final text = '${s.category} ${s.name}'.toLowerCase();
    if (text.contains('giày') || text.contains('sneaker')) {
      return const [Color(0xFF0F766E), Color(0xFF14B8A6)];
    }
    if (text.contains('hấp') || text.contains('vest') || text.contains('đầm')) {
      return const [Color(0xFF3730A3), Color(0xFF6366F1)];
    }
    if (text.contains('gia dụng') ||
        text.contains('chăn') ||
        text.contains('gấu')) {
      return const [Color(0xFF0369A1), Color(0xFF06B6D4)];
    }
    if (text.contains('ủi')) {
      return const [Color(0xFFB45309), Color(0xFFF59E0B)];
    }
    return const [Color(0xFF1D4ED8), Color(0xFF0EA5E9)];
  }

  Widget _fallbackVisual(ServiceModel s) {
    final colors = _categoryPalette(s);
    return Container(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: colors,
        ),
      ),
      child: Stack(
        children: [
          Positioned(
            right: -18,
            top: -18,
            child: Container(
              width: 84,
              height: 84,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: Colors.white.withValues(alpha: 0.14),
              ),
            ),
          ),
          Positioned(
            left: -14,
            bottom: -14,
            child: Container(
              width: 54,
              height: 54,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: Colors.white.withValues(alpha: 0.10),
              ),
            ),
          ),
          Center(
            child: Container(
              width: 54,
              height: 54,
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: 0.18),
                borderRadius: BorderRadius.circular(18),
                border: Border.all(color: Colors.white.withValues(alpha: 0.28)),
              ),
              child: Icon(s.iconData, color: Colors.white, size: 30),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildFooterSupport() {
    return Container(
      decoration: BoxDecoration(
        color: context.cardSurface,
        borderRadius: BorderRadius.circular(WashCareTokens.rLg),
        border: Border.all(color: context.cardOutline),
      ),
      padding: const EdgeInsets.all(14),
      child: Row(
        children: [
          Container(
            width: 42,
            height: 42,
            decoration: BoxDecoration(
              color: paleBlue,
              borderRadius: BorderRadius.circular(12),
            ),
            child: const Icon(Icons.support_agent_rounded, color: primaryBlue),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '${_shop.shopName} · ${_shop.hoursLabel}',
                  style: TextStyle(
                    color: context.headingColor,
                    fontWeight: FontWeight.w700,
                    fontSize: 13.5,
                  ),
                ),
                Text(
                  _shop.shopAddress.isNotEmpty
                      ? _shop.shopAddress
                      : 'Thu gom & giao trả tận nơi mỗi ngày',
                  style: TextStyle(color: context.mutedColor, fontSize: 12),
                ),
              ],
            ),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            ),
            onPressed: _callHotline,
            child: const Text('Gọi tiệm'),
          ),
        ],
      ),
    );
  }
}
