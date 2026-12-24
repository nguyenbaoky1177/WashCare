import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';

import '../widgets/washcare_ui.dart';
import 'order_page.dart';
import '../core/push_service.dart';
import '../core/realtime_service.dart';
import '../core/api_client.dart';
import '../core/app_colors.dart';
import '../core/order_service.dart';
import '../core/review_service.dart';
import '../core/settings_service.dart';
import '../models/models.dart';
import '../widgets/shop_time_picker.dart';
import '../widgets/order_review_dialog.dart';
import '../widgets/order_status_badge.dart';
import '../widgets/order_detail/order_chat_card.dart';
import '../widgets/order_detail/order_info_cards.dart';
import '../widgets/order_detail/order_progress_cards.dart';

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
  Timer? _pollTimer;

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

  /// Mở đặt đơn với các dịch vụ và số lượng của đơn này (dịch vụ đã ngừng tự bị bỏ qua).
  Future<void> _reorder() => Navigator.push(
    context,
    washCareRoute(
      OrderPage(
        initialQuantities: {
          for (final i in _order.items)
            if (i.serviceId != null) i.serviceId!: i.quantity,
        },
      ),
    ),
  );

  Future<void> _callHotline() async {
    final phone = _shop.shopPhone.isNotEmpty ? _shop.shopPhone : '19001234';
    final uri = Uri.parse('tel:$phone');
    if (await canLaunchUrl(uri)) await launchUrl(uri);
  }

  Future<void> _decideQuote(bool approve) async {
    if (_busy) return;
    // Từ chối không hoàn tác được (đơn chuyển sang trả lại đồ) nên hỏi lại, giống web.
    if (!approve) {
      final sure = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('Không đồng ý báo giá?'),
          content: const Text(
            'Tiệm sẽ không giặt và mang trả lại đồ cho bạn, không tính tiền giặt. '
            'Nhân viên sẽ gọi trước khi đến trả.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Quay lại'),
            ),
            FilledButton(
              style: FilledButton.styleFrom(backgroundColor: Colors.red),
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Trả lại đồ'),
            ),
          ],
        ),
      );
      if (sure != true || !mounted) return;
    }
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
                maxLength: 500,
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
            // Chưa mô tả thì chưa gửi được: trước đây hộp thoại đóng mà không gửi gì.
            ValueListenableBuilder<TextEditingValue>(
              valueListenable: noteCtrl,
              builder: (_, value, _) => FilledButton(
                onPressed: value.text.trim().isEmpty
                    ? null
                    : () => Navigator.pop(ctx, true),
                child: const Text('Gửi khiếu nại'),
              ),
            ),
          ],
        ),
      ),
    );
    final note = noteCtrl.text.trim();
    disposeAfterClose([noteCtrl]);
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

  @override
  Widget build(BuildContext context) {
    final topPad = MediaQuery.paddingOf(context).top;
    final bottomPad = MediaQuery.paddingOf(context).bottom;
    final payLabel = _order.isNoCharge
        ? 'Không thu tiền'
        : _order.paymentStatus == 'paid'
        ? 'Đã thanh toán'
        : (_order.paymentStatus == 'pending'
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
              if (_order.isCompleted || _order.isCancelled) ...[
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: _reorder,
                    icon: const Icon(Icons.replay_rounded, size: 18),
                    label: const Text('Đặt lại'),
                  ),
                ),
                const SizedBox(width: 10),
              ],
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
              if (_order.isCompleted)
                const SizedBox.shrink()
              else if (_order.canCancel || _order.isCancelled) ...[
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
                                color: _order.isNoCharge
                                    ? context.mutedColor
                                    : context.headingColor,
                                decoration: _order.isNoCharge
                                    ? TextDecoration.lineThrough
                                    : null,
                                fontSize: 28,
                                fontWeight: FontWeight.w800,
                                letterSpacing: -0.6,
                              ),
                            ),
                            Text(
                              // Trước khi tiệm cân/đếm và khách đồng ý báo giá, số tiền chỉ là tạm tính.
                              _order.isNoCharge
                                  ? payLabel
                                  : '${_order.isPending || _order.status == 'received' ? 'Tạm tính · ' : ''}$methodLabel · $payLabel',
                              style: TextStyle(
                                color: context.mutedColor,
                                fontSize: 13,
                              ),
                            ),
                            if (_order.nextStepHint case final hint?
                                when !_order.isQuoted) ...[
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
                      if (_order.isQuoted)
                        QuoteDecisionCard(
                          order: _order,
                          busy: _busy,
                          onDecide: _decideQuote,
                        ),

                      // 3. 7-STEP VERTICAL VISUAL TIMELINE
                      if (OrderTimelineCard.stepOf(_order) >= 0)
                        OrderTimelineCard(order: _order),

                      // 4. PRIVATE SCALE & DELIVERY PHOTOS
                      if ((_order.scalePhotoUrl?.isNotEmpty ?? false) ||
                          (_order.deliveryPhotoUrl?.isNotEmpty ?? false))
                        OrderPhotosCard(order: _order),

                      // 5. SERVICES RECEIPT CARD
                      OrderCostCard(order: _order),

                      // 5b. LIVE ORDER CHAT
                      OrderChatCard(orderId: _order.id),

                      // 6. VIETQR & REPORT TRANSFER
                      if (const [
                            'washing',
                            'done',
                            'delivering',
                          ].contains(_order.status) &&
                          _order.paymentStatus == 'unpaid' &&
                          _shop.bankAccountNo.isNotEmpty)
                        TransferCard(
                          order: _order,
                          shop: _shop,
                          busy: _busy,
                          onReportTransfer: _reportTransfer,
                        ),

                      // 7. DELIVERY INFO CARD
                      DeliveryInfoCard(
                        order: _order,
                        busy: _busy,
                        onReschedule: _reschedulePickup,
                      ),

                      // 8. COMPLAINT & POLICY CARD
                      if (_order.isCompleted || _order.status == 'returned')
                        ComplaintCard(
                          order: _order,
                          shop: _shop,
                          busy: _busy,
                          onComplain: _openComplaintDialog,
                        ),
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
}
