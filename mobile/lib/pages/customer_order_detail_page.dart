import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';

import '../widgets/washcare_ui.dart';
import '../core/push_service.dart';
import '../core/realtime_service.dart';
import '../core/api_client.dart';
import '../core/app_colors.dart';
import '../core/design_tokens.dart';
import '../core/order_service.dart';
import '../core/review_service.dart';
import '../core/settings_service.dart';
import '../core/vietqr_helper.dart';
import '../models/models.dart';
import '../widgets/shop_time_picker.dart';
import '../widgets/order_review_dialog.dart';
import '../widgets/order_status_badge.dart';
import '../widgets/washcare_illustrations.dart';

class CustomerOrderDetailPage extends StatefulWidget {
  final OrderModel order;

  const CustomerOrderDetailPage({super.key, required this.order});

  @override
  State<CustomerOrderDetailPage> createState() =>
      _CustomerOrderDetailPageState();
}

class _CustomerOrderDetailPageState extends State<CustomerOrderDetailPage> {
  late OrderModel _order;
  ReviewModel? _review;
  ShopSettingsModel _shop = const ShopSettingsModel();
  bool _busy = false;
  bool _expandTimeline = false;
  Timer? _pollTimer;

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

  @override
  void initState() {
    super.initState();
    _order = widget.order;
    _reloadOrder();
    SettingsService.getSettings().then((s) {
      if (mounted) setState(() => _shop = s);
    });
    RealtimeService.orderTick.addListener(_reloadOrder);
    _pollTimer = Timer.periodic(const Duration(seconds: 60), (_) {
      if (mounted && !RealtimeService.connected) _reloadOrder();
    });
    _loadReview();
  }

  @override
  void dispose() {
    RealtimeService.orderTick.removeListener(_reloadOrder);
    _pollTimer?.cancel();
    super.dispose();
  }

  int get _currentStep => switch (_order.status) {
    'pending' => 0,
    'received' || 'confirmed' => 1,
    'quoted' => 2,
    'washing' => 3,
    'done' => 4,
    'delivering' => 5,
    'completed' => 6,
    _ => -1,
  };

  Future<void> _reloadOrder() async {
    if (!ApiClient.instance.isLoggedIn) return;
    try {
      final fresh = await OrderService.getOrderDetail(_order.id);
      if (fresh != null && mounted) {
        setState(() => _order = fresh);
        PushService.clearOrder(_order.id);
        if (_order.isCompleted) _loadReview();
      }
    } catch (_) {}
  }

  Future<void> _loadReview() async {
    try {
      final r = await ReviewService.getReviewForOrder(_order.id);
      if (mounted) setState(() => _review = r);
    } catch (_) {}
  }

  Future<void> _callHotline() async {
    final phone = _shop.shopPhone.isNotEmpty ? _shop.shopPhone : '19001234';
    final uri = Uri.parse('tel:$phone');
    if (await canLaunchUrl(uri)) await launchUrl(uri);
  }

  Future<void> _decideQuote(bool approve) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      final updated = await OrderService.decideQuote(
        orderId: _order.id,
        approve: approve,
        amount: _order.totalPrice,
      );
      if (!mounted) return;
      HapticFeedback.mediumImpact();
      setState(() => _order = updated);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            approve
                ? 'Đã đồng ý báo giá, tiệm bắt đầu giặt!'
                : 'Đã từ chối báo giá, tiệm sẽ mang trả lại đồ.',
          ),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text('Thao tác thất bại: $e')));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _reportTransfer() async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      final updated = await OrderService.reportTransfer(_order.id);
      if (!mounted) return;
      HapticFeedback.mediumImpact();
      setState(() => _order = updated);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Đã báo chuyển khoản! Tiệm sẽ kiểm tra và xác nhận.'),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text('Lỗi: $e')));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _cancelOrder() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: const Text('Xác nhận hủy đơn'),
        content: Text('Bạn có chắc muốn hủy đơn ${_order.displayCode} không?'),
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
    setState(() => _busy = true);
    try {
      final updated = await OrderService.cancelOrder(_order.id);
      if (!mounted) return;
      setState(() => _order = updated);
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('Đã hủy đơn hàng.')));
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text('Hủy đơn thất bại: $e')));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  /// Đổi giờ lấy đồ (chỉ khi đơn còn chờ lấy). Máy chủ kiểm tra giờ mở cửa, dời giờ giao và báo cho tiệm.
  Future<void> _reschedulePickup() async {
    final current = _order.pickupTime ?? DateTime.now();
    final picked = await pickShopDateTime(
      context,
      shop: _shop,
      initial: current,
      first: DateTime.now().add(const Duration(hours: 1)),
    );
    if (picked == null || !mounted) return;
    setState(() => _busy = true);
    try {
      final updated = await OrderService.reschedulePickup(_order.id, picked);
      if (!mounted) return;
      setState(() => _order = updated);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Đã đổi giờ lấy đồ. Tiệm đã được thông báo.'),
        ),
      );
    } on ApiException catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(e.message)));
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _openReview() async {
    final res = await OrderReviewDialog.show(
      context,
      order: _order,
      initialReview: _review,
    );
    if (res != null && mounted) {
      setState(() => _review = res);
      _reloadOrder();
    }
  }

  Future<void> _openComplaintDialog() async {
    final types = [
      'Trả thiếu đồ',
      'Hư hại / Đứt nút / Rách',
      'Ủi hỏng / Phai màu',
      'Chưa sạch như yêu cầu',
      'Khác',
    ];
    String selectedType = types.first;
    final noteCtrl = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDlg) => AlertDialog(
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(20),
          ),
          title: const Text('Gửi khiếu nại / Báo sự cố'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              DropdownButtonFormField<String>(
                initialValue: selectedType,
                decoration: const InputDecoration(labelText: 'Loại sự cố'),
                items: types
                    .map((t) => DropdownMenuItem(value: t, child: Text(t)))
                    .toList(),
                onChanged: (v) => setDlg(() => selectedType = v ?? types.first),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: noteCtrl,
                maxLines: 3,
                decoration: const InputDecoration(
                  labelText: 'Mô tả chi tiết',
                  hintText: 'VD: Thiếu 1 áo sơ mi trắng...',
                ),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Hủy'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Gửi khiếu nại'),
            ),
          ],
        ),
      ),
    );
    final note = noteCtrl.text.trim();
    noteCtrl.dispose();
    if (ok != true || note.isEmpty || !mounted) return;
    setState(() => _busy = true);
    try {
      final updated = await OrderService.submitComplaint(
        orderId: _order.id,
        type: selectedType,
        note: note,
      );
      if (!mounted) return;
      setState(() => _order = updated);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Đã gửi khiếu nại tới tiệm.')),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text('Gửi khiếu nại thất bại: $e')));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Widget _sectionCard({
    required IconData icon,
    required String title,
    required Widget child,
  }) {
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

  bool _showQr = false;

  /// Câu "việc sắp diễn ra" theo trạng thái, để khách không phải đọc cả dòng thời gian.
  String? get _nextHint => switch (_order.status) {
    'pending' => 'Tiệm đến lấy đồ lúc ${_order.formattedPickupTime}',
    'received' => 'Tiệm đang cân/đếm đồ, bạn sẽ nhận báo giá để xác nhận',
    'washing' => 'Dự kiến giao lúc ${_order.formattedDeliveryTime}',
    'done' => 'Đồ đã giặt xong, tiệm giao lúc ${_order.formattedDeliveryTime}',
    'delivering' => 'Nhân viên đang giao, vui lòng để ý điện thoại',
    'returning' => 'Tiệm đang sắp xếp mang trả lại đồ cho bạn',
    _ => null,
  };

  @override
  Widget build(BuildContext context) {
    final topPad = MediaQuery.paddingOf(context).top;
    final bottomPad = MediaQuery.paddingOf(context).bottom;
    final payLabel = _order.momoPaymentStatus == 'paid'
        ? 'Đã thanh toán'
        : (_order.momoPaymentStatus == 'pending'
              ? 'Chờ xác nhận tiền'
              : 'Chưa thanh toán');
    final methodLabel = _order.paymentMethod == 'vietqr'
        ? 'Chuyển khoản VietQR'
        : 'Tiền mặt khi nhận';

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: context.isDarkTheme
          ? SystemUiOverlayStyle.light
          : SystemUiOverlayStyle.dark,
      child: Scaffold(
        backgroundColor: context.pageSurface,
        // Khách luôn liên hệ được tiệm; hủy/đánh giá chỉ hiện khi áp dụng.
        bottomNavigationBar: Container(
          padding: EdgeInsets.fromLTRB(16, 12, 16, bottomPad + 12),
          decoration: BoxDecoration(
            color: context.cardSurface,
            border: Border(top: BorderSide(color: context.cardOutline)),
          ),
          child: Row(
            children: [
              if (_order.canCancel)
                Expanded(
                  child: OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(
                      foregroundColor: Colors.red,
                      side: const BorderSide(color: Color(0xFFFCA5A5)),
                    ),
                    onPressed: _busy ? null : _cancelOrder,
                    icon: const Icon(Icons.cancel_outlined, size: 18),
                    label: const Text('Hủy đơn'),
                  ),
                ),
              if (_order.isCompleted)
                Expanded(
                  child: FilledButton.icon(
                    style: FilledButton.styleFrom(
                      backgroundColor: amberAccent,
                      foregroundColor: amberInk,
                    ),
                    onPressed: _openReview,
                    icon: const Icon(Icons.star_rounded, size: 18),
                    label: Text(
                      _review != null || _order.rating != null
                          ? 'Xem đánh giá (${_review?.rating ?? _order.rating}★)'
                          : 'Đánh giá dịch vụ',
                    ),
                  ),
                ),
              if (_order.canCancel || _order.isCompleted) ...[
                const SizedBox(width: 10),
                OutlinedButton.icon(
                  onPressed: _callHotline,
                  icon: const Icon(Icons.call_outlined, size: 18),
                  label: const Text('Gọi tiệm'),
                ),
              ] else
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: _callHotline,
                    icon: const Icon(Icons.call_outlined, size: 18),
                    label: const Text('Gọi tiệm'),
                  ),
                ),
            ],
          ),
        ),
        body: StatusBarScrim(
          child: RefreshIndicator(
            edgeOffset: topPad + 20,
            onRefresh: _reloadOrder,
            child: ListView(
              padding: EdgeInsets.zero,
              children: [
                // 1. TÓM TẮT ĐƠN: trạng thái, số tiền và việc sắp diễn ra (thông tin khách cần nhất).
                Container(
                  color: context.cardSurface,
                  padding: EdgeInsets.fromLTRB(4, topPad + 4, 8, 18),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          IconButton(
                            tooltip: 'Quay lại',
                            icon: Icon(
                              Icons.arrow_back_rounded,
                              color: context.headingColor,
                            ),
                            onPressed: () => Navigator.pop(context),
                          ),
                          Expanded(
                            child: Text(
                              'Đơn ${_order.displayCode}',
                              style: TextStyle(
                                color: context.headingColor,
                                fontSize: 18,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                          ),
                          IconButton(
                            tooltip: 'Tải lại',
                            icon: Icon(
                              Icons.refresh_rounded,
                              color: context.headingColor,
                            ),
                            onPressed: _reloadOrder,
                          ),
                        ],
                      ),
                      Padding(
                        padding: const EdgeInsets.fromLTRB(16, 4, 8, 0),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            OrderStatusBadge(order: _order),
                            const SizedBox(height: 10),
                            Text(
                              _order.formattedTotalPrice,
                              style: TextStyle(
                                color: context.headingColor,
                                fontSize: 28,
                                fontWeight: FontWeight.w800,
                                letterSpacing: -0.6,
                              ),
                            ),
                            Text(
                              // Trước khi tiệm cân/đếm và khách đồng ý báo giá, số tiền chỉ là tạm tính.
                              '${_order.isPending || _order.status == 'received' ? 'Tạm tính · ' : ''}$methodLabel · $payLabel',
                              style: TextStyle(
                                color: context.mutedColor,
                                fontSize: 13,
                              ),
                            ),
                            if (_nextHint case final hint?) ...[
                              const SizedBox(height: 12),
                              Container(
                                width: double.infinity,
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 12,
                                  vertical: 10,
                                ),
                                decoration: BoxDecoration(
                                  color: primaryBlue.withValues(alpha: 0.08),
                                  borderRadius: BorderRadius.circular(12),
                                ),
                                child: Row(
                                  children: [
                                    const Icon(
                                      Icons.schedule_rounded,
                                      size: 18,
                                      color: primaryBlue,
                                    ),
                                    const SizedBox(width: 8),
                                    Expanded(
                                      child: Text(
                                        hint,
                                        style: TextStyle(
                                          color: context.headingColor,
                                          fontSize: 13.5,
                                          fontWeight: FontWeight.w600,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                    ],
                  ),
                ),

                Padding(
                  padding: EdgeInsets.fromLTRB(16, 16, 16, bottomPad + 28),
                  child: Column(
                    children: [
                      // 2. QUOTE APPROVAL HERO CARD
                      if (_order.isQuoted) _buildQuoteCard(),

                      // 3. 7-STEP VERTICAL VISUAL TIMELINE
                      if (_currentStep >= 0) _buildTimelineCard(),

                      // 4. PRIVATE SCALE & DELIVERY PHOTOS
                      if ((_order.scalePhotoUrl?.isNotEmpty ?? false) ||
                          (_order.deliveryPhotoUrl?.isNotEmpty ?? false))
                        _buildPhotosCard(),

                      // 5. SERVICES RECEIPT CARD
                      _buildItemsCard(),

                      // 6. VIETQR & REPORT TRANSFER
                      if (const [
                            'washing',
                            'done',
                            'delivering',
                          ].contains(_order.status) &&
                          _order.momoPaymentStatus == 'unpaid' &&
                          _shop.bankAccountNo.isNotEmpty)
                        _buildTransferCard(),

                      // 7. DELIVERY INFO CARD
                      _buildDeliveryCard(),

                      // 8. COMPLAINT & POLICY CARD
                      if (_order.isCompleted || _order.isCancelled)
                        _buildComplaintCard(),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildQuoteCard() {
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
            'Tổng tiền thực tế sau khi cân/đếm${_order.itemCount != null ? ' (${_order.itemCount} món)' : ''}: ${_order.formattedTotalPrice}',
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
                  onPressed: _busy ? null : () => _decideQuote(true),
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
                onPressed: _busy ? null : () => _decideQuote(false),
                child: const Text('Từ chối'),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildTimelineCard() {
    final step = _currentStep;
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
                  setState(() => _expandTimeline = !_expandTimeline);
                },
                child: Text(
                  _expandTimeline ? 'Thu gọn' : 'Chi tiết',
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          WashCareMiniTimeline(order: _order),
          AnimatedCrossFade(
            duration: WashCareTokens.normal,
            sizeCurve: WashCareTokens.easeOut,
            crossFadeState: _expandTimeline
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

  Widget _buildPhotosCard() {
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

    return _sectionCard(
      icon: Icons.photo_camera_outlined,
      title: 'Hình ảnh đối chiếu tại tiệm',
      child: Column(
        children: [
          if (_order.scalePhotoUrl?.isNotEmpty ?? false)
            tile('Ảnh mặt cân tại tiệm', _order.scalePhotoUrl!),
          if ((_order.scalePhotoUrl?.isNotEmpty ?? false) &&
              (_order.deliveryPhotoUrl?.isNotEmpty ?? false))
            const SizedBox(height: 14),
          if (_order.deliveryPhotoUrl?.isNotEmpty ?? false)
            tile('Ảnh bàn giao đồ sạch', _order.deliveryPhotoUrl!),
        ],
      ),
    );
  }

  Widget _buildItemsCard() {
    return _sectionCard(
      icon: Icons.receipt_outlined,
      title: 'Dịch vụ trong đơn',
      child: Column(
        children: [
          if (_order.items.isEmpty)
            Text(
              _order.servicesSummary ?? 'Dịch vụ giặt ủi WashCare',
              style: TextStyle(color: context.detailColor),
            )
          else
            ..._order.items.map(
              (item) => Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            item.serviceName,
                            style: TextStyle(
                              fontWeight: FontWeight.w700,
                              color: context.headingColor,
                            ),
                          ),
                          Text(
                            '${item.formattedQuantity} ${item.serviceUnit}',
                            style: TextStyle(
                              fontSize: 12,
                              color: context.mutedColor,
                            ),
                          ),
                        ],
                      ),
                    ),
                    Text(
                      item.formattedSubtotal,
                      style: TextStyle(
                        fontWeight: FontWeight.w700,
                        color: context.headingColor,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          // Cùng cách trình bày với Web để khách đối chiếu được tổng tiền.
          _feeRow(
            'Phí giao nhận',
            _order.shippingFee == 0 ? 'Miễn phí' : _order.formattedShippingFee,
          ),
          if (_order.loyaltyDiscount > 0)
            _feeRow(
              'Ưu đãi khách thân thiết',
              _order.formattedLoyaltyDiscount,
              color: const Color(0xFF16845B),
            ),
          const Divider(height: 20),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                'Tổng cộng',
                style: TextStyle(
                  fontWeight: FontWeight.w800,
                  fontSize: 15,
                  color: context.headingColor,
                ),
              ),
              Text(
                _order.formattedTotalPrice,
                style: const TextStyle(
                  fontWeight: FontWeight.w800,
                  fontSize: 17,
                  color: primaryBlue,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _feeRow(String label, String value, {Color? color}) => Padding(
    padding: const EdgeInsets.only(bottom: 6),
    child: Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(label, style: TextStyle(color: color ?? context.mutedColor)),
        Text(
          value,
          style: TextStyle(
            fontWeight: FontWeight.w600,
            color: color ?? context.headingColor,
          ),
        ),
      ],
    ),
  );

  Widget _buildTransferCard() {
    // Khách chọn tiền mặt: chỉ gợi ý chuyển khoản, mở mã QR khi khách muốn.
    if (_order.paymentMethod != 'vietqr' && !_showQr) {
      return _sectionCard(
        icon: Icons.qr_code_2_rounded,
        title: 'Muốn chuyển khoản trước?',
        child: Align(
          alignment: Alignment.centerLeft,
          child: TextButton.icon(
            onPressed: () => setState(() => _showQr = true),
            icon: const Icon(Icons.expand_more_rounded),
            label: const Text('Hiện mã VietQR'),
          ),
        ),
      );
    }
    final qrUrl = VietQrHelper.generateQrUrl(
      amount: _order.totalPrice,
      orderId: _order.id,
      bankId: _shop.bankCode,
      accountNo: _shop.bankAccountNo,
      accountName: _shop.bankAccountName,
    );
    return _sectionCard(
      icon: Icons.qr_code_2_rounded,
      title: 'Chuyển khoản VietQR',
      child: Column(
        children: [
          Text(
            '${_shop.bankCode} · ${_shop.bankAccountNo} · ${_shop.bankAccountName}',
            style: TextStyle(fontSize: 12.5, color: context.mutedColor),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 12),
          ClipRRect(
            borderRadius: BorderRadius.circular(14),
            child: Image.network(qrUrl, height: 220, fit: BoxFit.contain),
          ),
          const SizedBox(height: 12),
          SizedBox(
            width: double.infinity,
            child: FilledButton.icon(
              onPressed: _busy ? null : _reportTransfer,
              icon: const Icon(Icons.send_rounded, size: 18),
              label: const Text('Tôi đã chuyển khoản'),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildDeliveryCard() {
    Widget row(IconData icon, String label, String val) => Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 17, color: primaryBlue),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label,
                  style: TextStyle(fontSize: 11.5, color: context.mutedColor),
                ),
                Text(
                  val,
                  style: TextStyle(
                    fontWeight: FontWeight.w600,
                    fontSize: 13.5,
                    color: context.headingColor,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );

    return _sectionCard(
      icon: Icons.location_on_outlined,
      title: 'Thông tin giao nhận',
      child: Column(
        children: [
          row(
            Icons.person_outline,
            'Người liên hệ',
            '${_order.customerName} · ${_order.phone}',
          ),
          row(Icons.home_outlined, 'Địa chỉ', _order.address),
          row(
            Icons.schedule_outlined,
            'Giờ thu gom',
            _order.formattedPickupTime,
          ),
          if (_order.deliveryTime != null)
            row(
              Icons.local_shipping_outlined,
              'Dự kiến giao trả',
              _order.formattedDeliveryTime,
            ),
          if (_order.note?.isNotEmpty ?? false)
            row(Icons.note_outlined, 'Ghi chú', _order.note!),
          if (_order.isPending)
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton.icon(
                onPressed: _busy ? null : _reschedulePickup,
                icon: const Icon(Icons.edit_calendar_outlined, size: 18),
                label: const Text('Đổi giờ lấy đồ'),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildComplaintCard() {
    final hasComplaint = (_order.complaintStatus ?? '').isNotEmpty;
    return _sectionCard(
      icon: Icons.verified_user_outlined,
      title: 'Khiếu nại & Chính sách bồi hoàn',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (_shop.compensationPolicy.isNotEmpty) ...[
            Text(
              _shop.compensationPolicy,
              style: TextStyle(fontSize: 12.5, color: context.mutedColor),
            ),
            const SizedBox(height: 10),
          ],
          if (hasComplaint) ...[
            Text(
              'Trạng thái: ${_order.complaintStatus == 'Resolved' ? 'Đã xử lý' : 'Đang chờ tiệm xử lý'}',
              style: const TextStyle(fontWeight: FontWeight.w700),
            ),
            if (_order.complaintNote?.isNotEmpty ?? false)
              Text('${_order.complaintType}: ${_order.complaintNote}'),
            if (_order.complaintResolution?.isNotEmpty ?? false)
              Text(
                'Phản hồi tiệm: ${_order.complaintResolution}',
                style: const TextStyle(color: Color(0xFF0B7A50)),
              ),
          ] else
            OutlinedButton.icon(
              style: OutlinedButton.styleFrom(
                foregroundColor: Colors.red,
                side: const BorderSide(color: Color(0xFFFCA5A5)),
              ),
              onPressed: _busy ? null : _openComplaintDialog,
              icon: const Icon(Icons.report_problem_outlined, size: 18),
              label: const Text('Báo thiếu đồ / hư hại / khiếu nại'),
            ),
        ],
      ),
    );
  }
}
