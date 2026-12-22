import '../core/format.dart';

import 'dart:convert';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../core/address_service.dart';
import '../core/api_client.dart';
import '../core/app_colors.dart';
import '../core/design_tokens.dart';
import '../core/order_service.dart';
import '../core/profile_cache.dart';
import '../core/service_cache.dart';
import '../core/settings_service.dart';
import '../models/models.dart';
import '../widgets/order/order_checkout_bar.dart';
import '../widgets/shop_time_picker.dart';
import '../widgets/washcare_ui.dart';
import 'saved_addresses_page.dart';

class OrderPage extends StatefulWidget {
  const OrderPage({super.key, this.initialQuantities = const {}});

  /// Số lượng chọn sẵn theo mã dịch vụ: dịch vụ vừa xem ở Trang chủ, hoặc các món của đơn cũ khi "Đặt lại".
  final Map<int, double> initialQuantities;

  @override
  State<OrderPage> createState() => _OrderPageState();
}

class _OrderPageState extends State<OrderPage> {
  final _formKey = GlobalKey<FormState>();
  final _nameCtrl = TextEditingController();
  final _phoneCtrl = TextEditingController();
  final _addressCtrl = TextEditingController();
  List<AddressModel> _savedAddresses = [];
  bool _saveAddress = true;

  /// Địa chỉ đang nhập chưa có trong sổ: hỏi lưu lại (giống Web) để lần sau khỏi gõ lại.
  bool get _addressIsNew {
    final typed = _addressCtrl.text.trim().toLowerCase();
    return typed.isNotEmpty &&
        !_savedAddresses.any(
          (a) => a.fullAddress.trim().toLowerCase() == typed,
        );
  }

  final _noteCtrl = TextEditingController();

  List<ServiceModel> _services = [];
  final Map<int, double> _quantities = {};
  ShopSettingsModel _shop = const ShopSettingsModel();
  LoyaltyModel? _loyalty;

  late DateTime _pickupTime;
  // Khách chọn giờ giao muộn hơn mốc sớm nhất; null = giao sớm nhất có thể.
  DateTime? _deliveryChoice;
  // Giữ nguyên khi bấm lại sau lỗi mạng để máy chủ không tạo đơn trùng.
  // Được thay bằng khóa đã lưu nếu lần trước (kể cả trước khi tắt app) gửi cùng nội dung mà chưa rõ kết quả.
  String _idemKey =
      'mob-${DateTime.now().microsecondsSinceEpoch}-${Random().nextInt(1 << 32)}';
  String _paymentMethod = 'cod'; // 'cod' | 'vietqr'
  bool _loading = true;
  bool _submitting = false;
  // Đặt đơn chia 3 bước để khách không phải cuộn qua cả danh mục dịch vụ mới tới địa chỉ/giờ.
  int _step = 0;
  final _scroll = ScrollController();
  static const _stepTitles = ['Dịch vụ', 'Lấy & giao', 'Xác nhận'];
  String? _loadError;

  static const _bags = [
    (3.0, 'Túi nhỏ', '~3 kg'),
    (5.0, 'Túi vừa', '~5 kg'),
    (8.0, 'Túi lớn', '~8 kg'),
  ];

  @override
  void initState() {
    super.initState();
    final tomorrow = DateTime.now().add(const Duration(days: 1));
    _pickupTime = DateTime(tomorrow.year, tomorrow.month, tomorrow.day, 9, 0);
    _loadData();
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _phoneCtrl.dispose();
    _addressCtrl.dispose();
    _noteCtrl.dispose();
    _scroll.dispose();
    super.dispose();
  }

  Future<void> _loadData() async {
    setState(() {
      _loading = true;
      _loadError = null;
    });
    try {
      final results = await Future.wait<Object?>([
        ProfileCache.getProfile(),
        ServiceCache.getServices(forceNetwork: true),
        SettingsService.getSettings(force: true),
        SettingsService.getLoyalty(),
        AddressService.getAddresses(),
      ]);
      if (!mounted) return;
      final profile = results[0] as ProfileModel?;
      _savedAddresses = results[4] as List<AddressModel>;
      final defaultAddr =
          _savedAddresses.where((a) => a.isDefault).firstOrNull ??
          _savedAddresses.firstOrNull;
      if (profile != null) {
        _nameCtrl.text = profile.fullName;
        _phoneCtrl.text = profile.phone ?? '';
        if (profile.address.isNotEmpty) _addressCtrl.text = profile.address;
      }
      if (defaultAddr != null && defaultAddr.fullAddress.isNotEmpty) {
        _addressCtrl.text = defaultAddr.fullAddress;
      }
      _services = results[1] as List<ServiceModel>;
      _shop = results[2] as ShopSettingsModel;
      // Giờ lấy mặc định (9:00 ngày mai) không được rơi vào ngày tiệm nghỉ.
      _pickupTime = OrderService.inOpenHours(
        _pickupTime,
        open: _shop.openHour,
        close: _shop.closeHour,
        isClosed: _shop.isClosed,
      );
      _loyalty = results[3] as LoyaltyModel?;
      for (final s in _services) {
        _quantities.putIfAbsent(s.id, () => 0);
      }
      for (final e in widget.initialQuantities.entries) {
        // Dịch vụ đã ngừng không có trong bảng giá: bỏ qua, khách thấy ngay ở bước chọn dịch vụ.
        if (_quantities.containsKey(e.key)) _quantities[e.key] = e.value;
      }
      // Món chọn sẵn lên đầu danh sách: nằm cuối bảng giá thì khách không thấy mình đã chọn gì.
      final picked = widget.initialQuantities.keys.toSet();
      _services = [
        ..._services.where((s) => picked.contains(s.id)),
        ..._services.where((s) => !picked.contains(s.id)),
      ];
    } catch (_) {
      if (mounted) {
        _loadError = 'Không tải được bảng giá. Kiểm tra kết nối và thử lại.';
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  /// Back ở bước 1 khi đã chọn dịch vụ: hỏi trước khi bỏ đơn đang soạn.
  Future<void> _confirmDiscard() async {
    final leave = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: const Text('Bỏ đơn đang soạn?'),
        content: const Text('Các dịch vụ bạn đã chọn sẽ không được lưu.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Tiếp tục đặt'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Bỏ đơn'),
          ),
        ],
      ),
    );
    if (leave == true && mounted) Navigator.pop(context);
  }

  List<ServiceModel> get _pickedServices =>
      _services.where((s) => (_quantities[s.id] ?? 0) > 0).toList();

  bool get _hasKg => _pickedServices.any((s) => s.unit == 'kg');

  double get _subtotal =>
      _services.fold(0.0, (sum, s) => sum + s.price * (_quantities[s.id] ?? 0));

  double get _shippingFee {
    if (_subtotal <= 0) return 0;
    if (_shop.freeShipFrom > 0 && _subtotal >= _shop.freeShipFrom) return 0;
    return _shop.shippingFee;
  }

  double get _loyaltyDiscount => (_subtotal > 0 && _loyalty?.eligible == true)
      ? _loyalty!.discountAmount.clamp(0, _subtotal + _shippingFee)
      : 0;

  double get _finalTotal =>
      (_subtotal + _shippingFee - _loyaltyDiscount).clamp(0, double.infinity);

  String _money(double v) => formatVnd(v);

  String _fmtDateTime(DateTime d) {
    String two(int n) => n.toString().padLeft(2, '0');
    return '${two(d.hour)}:${two(d.minute)} · ${two(d.day)}/${two(d.month)}/${d.year}';
  }

  void _setQty(ServiceModel s, double next) {
    HapticFeedback.selectionClick();
    final clamped = next <= 0 ? 0.0 : next.clamp(0.5, 100.0);
    setState(() => _quantities[s.id] = (clamped * 10).round() / 10);
  }

  Future<void> _pickAddress() async {
    final selected = await Navigator.push<AddressModel>(
      context,
      washCareRoute(const SavedAddressesPage(isSelectMode: true)),
    );
    final saved = await AddressService.getAddresses().catchError(
      (_) => _savedAddresses,
    );
    if (!mounted) return;
    setState(() => _savedAddresses = saved);
    if (selected != null) {
      setState(() {
        _addressCtrl.text = selected.fullAddress;
        if (selected.recipientName.isNotEmpty) {
          _nameCtrl.text = selected.recipientName;
        }
        if (selected.phoneNumber.isNotEmpty) {
          _phoneCtrl.text = selected.phoneNumber;
        }
      });
    }
  }

  int get _maxHours => _pickedServices.isEmpty
      ? 24
      : _pickedServices.map((s) => s.estimatedHours).reduce(max);

  DateTime get _earliestDelivery => OrderService.earliestDelivery(
    _pickupTime,
    _maxHours,
    open: _shop.openHour,
    close: _shop.closeHour,
    isClosed: _shop.isClosed,
  );

  DateTime get _deliveryTime =>
      _deliveryChoice != null && _deliveryChoice!.isAfter(_earliestDelivery)
      ? _deliveryChoice!
      : _earliestDelivery;

  Future<DateTime?> _askDateTime(DateTime initial, DateTime first) =>
      pickShopDateTime(context, shop: _shop, initial: initial, first: first);

  void _snack(String text) =>
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));

  Future<void> _pickDateTime() async {
    final picked = await _askDateTime(_pickupTime, DateTime.now());
    if (picked == null) return;
    if (picked.isBefore(DateTime.now().add(const Duration(hours: 1)))) {
      _snack('Giờ thu gom phải sau hiện tại ít nhất 1 giờ.');
      return;
    }
    setState(() => _pickupTime = picked);
  }

  Future<void> _pickDelivery() async {
    final earliest = _earliestDelivery;
    final picked = await _askDateTime(_deliveryTime, earliest);
    if (picked == null) return;
    if (picked.isBefore(earliest)) {
      _snack(
        'Dịch vụ đã chọn cần ít nhất $_maxHours giờ, hãy chọn từ ${_fmtDateTime(earliest)}.',
      );
      return;
    }
    setState(() => _deliveryChoice = picked);
  }

  void _goTo(int step) {
    setState(() => _step = step);
    if (_scroll.hasClients) _scroll.jumpTo(0);
  }

  /// Nút chính: kiểm tra bước hiện tại rồi sang bước sau; bước cuối thì gửi đơn.
  void _next() {
    if (_step == 0) {
      if (_pickedServices.isEmpty) {
        return _snack('Hãy chọn ít nhất 1 dịch vụ giặt ủi.');
      }
      return _goTo(1);
    }
    if (_step == 1) {
      if (!_formKey.currentState!.validate()) return;
      if (_pickupTime.isBefore(DateTime.now().add(const Duration(hours: 1)))) {
        return _snack(
          'Giờ thu gom phải sau hiện tại ít nhất 1 giờ, hãy chọn lại.',
        );
      }
      return _goTo(2);
    }
    _submitOrder();
  }

  Widget _stepIndicator() {
    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: Row(
        children: [
          for (var i = 0; i < _stepTitles.length; i++)
            Expanded(
              child: InkWell(
                // Chỉ quay lại bước trước; đi tới phải qua nút Tiếp tục để được kiểm tra.
                onTap: i < _step ? () => _goTo(i) : null,
                borderRadius: BorderRadius.circular(8),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 3,
                    vertical: 4,
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      AnimatedContainer(
                        duration: WashCareTokens.fast,
                        height: 4,
                        decoration: BoxDecoration(
                          color: i <= _step ? primaryBlue : context.cardOutline,
                          borderRadius: BorderRadius.circular(4),
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        '${i + 1}. ${_stepTitles[i]}',
                        style: TextStyle(
                          fontSize: 12.5,
                          fontWeight: i == _step
                              ? FontWeight.w800
                              : FontWeight.w500,
                          color: i <= _step
                              ? context.headingColor
                              : context.mutedColor,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  Future<void> _submitOrder() async {
    if (_submitting) return;
    if (_pickedServices.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Hãy chọn ít nhất 1 dịch vụ giặt ủi.')),
      );
      return;
    }
    if (!_formKey.currentState!.validate()) return;
    if (_pickupTime.isBefore(DateTime.now().add(const Duration(hours: 1)))) {
      _snack('Giờ thu gom phải sau hiện tại ít nhất 1 giờ, hãy chọn lại.');
      return;
    }

    setState(() => _submitting = true);
    final items = _pickedServices
        .map((s) => {'serviceId': s.id, 'quantity': _quantities[s.id]})
        .toList();
    try {
      _idemKey = await OrderService.claimOrderKey(
        jsonEncode([
          items,
          _pickupTime.toIso8601String(),
          _addressCtrl.text.trim(),
        ]),
        _idemKey,
      );
      final (orderId, _) = await OrderService.createOrder(
        customerName: _nameCtrl.text.trim(),
        phone: _phoneCtrl.text.trim(),
        address: _addressCtrl.text.trim(),
        pickupTime: _pickupTime,
        deliveryTime: _deliveryTime,
        note: _noteCtrl.text.trim(),
        items: items,
        paymentMethod: _paymentMethod,
        idempotencyKey: _idemKey,
      );
      await OrderService.clearOrderKey();
      if (_saveAddress && _addressIsNew) {
        // Đơn đã tạo xong; lưu sổ địa chỉ lỗi thì bỏ qua, không làm hỏng việc đặt đơn.
        await AddressService.saveAddress(
          AddressModel(
            id: '',
            label: 'Nhà',
            recipientName: _nameCtrl.text.trim(),
            phoneNumber: _phoneCtrl.text.trim(),
            fullAddress: _addressCtrl.text.trim(),
            isDefault: _savedAddresses.isEmpty,
          ),
        ).catchError((_) => _savedAddresses);
      }
      if (!mounted) return;
      HapticFeedback.mediumImpact();
      final code = 'GU${orderId.toString().padLeft(5, '0')}';
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Đặt đơn $code thành công!'),
          backgroundColor: const Color(0xFF0B7A50),
        ),
      );
      Navigator.pop(context, true);
    } on ApiException catch (e) {
      // 4xx: máy chủ đã từ chối nên đơn chắc chắn chưa tạo. 0/5xx/timeout: chưa rõ, giữ khóa để gửi lại không trùng.
      if (e.statusCode >= 400 && e.statusCode < 500 && e.statusCode != 408) {
        await OrderService.clearOrderKey();
      }
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(e.message), backgroundColor: Colors.red),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text('Đặt đơn thất bại: $e')));
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  /// Một bước của form; thanh bước phía trên đã đánh số nên ở đây chỉ còn tiêu đề và thao tác phụ.
  Widget _stepCard({
    required String title,
    Widget? trailing,
    required Widget child,
  }) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            height: 40,
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    title,
                    style: TextStyle(
                      fontSize: 17,
                      fontWeight: FontWeight.w800,
                      color: context.headingColor,
                    ),
                  ),
                ),
                ?trailing,
              ],
            ),
          ),
          const SizedBox(height: 8),
          child,
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final freeRemaining = (_shop.freeShipFrom - _subtotal).clamp(
      0.0,
      double.infinity,
    );
    return PopScope(
      canPop: _step == 0 && _pickedServices.isEmpty,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) return;
        if (_step > 0) {
          _goTo(_step - 1);
        } else {
          _confirmDiscard();
        }
      },
      child: Scaffold(
        backgroundColor: context.pageSurface,
        appBar: AppBar(title: const Text('Đặt đơn giặt ủi')),
        bottomNavigationBar: _loading || _loadError != null
            ? null
            : OrderCheckoutBar(
                serviceCount: _pickedServices.length,
                total:
                    '${_hasKg && _finalTotal > 0 ? '≈ ' : ''}${_money(_finalTotal)}',
                estimated: _hasKg,
                actionLabel: _step < 2 ? 'Tiếp tục' : 'Đặt đơn',
                submitting: _submitting,
                onAction: _next,
              ),
        body: _loading
            ? const Padding(
                padding: EdgeInsets.all(16),
                child: WashCareSkeletonList(count: 4, cardHeight: 92),
              )
            : _loadError != null
            ? WashCareStateView(
                icon: Icons.wifi_off_rounded,
                title: 'Chưa tải được dữ liệu',
                message: _loadError!,
                actionLabel: 'Thử lại',
                onAction: _loadData,
                isError: true,
              )
            : Form(
                key: _formKey,
                child: ListView(
                  controller: _scroll,
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 28),
                  children: [
                    _stepIndicator(),
                    // BƯỚC 1: CHỌN DỊCH VỤ
                    Visibility(
                      visible: _step == 0,
                      maintainState: true,
                      child: _stepCard(
                        title: 'Chọn dịch vụ',
                        child: Column(
                          children: [
                            Container(
                              padding: const EdgeInsets.all(11),
                              margin: const EdgeInsets.only(bottom: 12),
                              decoration: BoxDecoration(
                                color: paleBlue,
                                borderRadius: BorderRadius.circular(12),
                              ),
                              child: const Row(
                                children: [
                                  Icon(
                                    Icons.info_outline,
                                    color: primaryBlue,
                                    size: 18,
                                  ),
                                  SizedBox(width: 8),
                                  Expanded(
                                    child: Text(
                                      'Bạn không cần cân đồ trước. Chọn cỡ túi ước lượng; tiệm lấy về cân thực tế và gửi báo giá trước khi giặt.',
                                      style: TextStyle(
                                        fontSize: 12,
                                        color: darkBlue,
                                        height: 1.35,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            ..._services.map((s) {
                              final qty = _quantities[s.id] ?? 0;
                              final step = s.unit == 'kg' ? 0.5 : 1.0;
                              final selected = qty > 0;
                              return AnimatedContainer(
                                duration: WashCareTokens.fast,
                                margin: const EdgeInsets.only(bottom: 10),
                                padding: const EdgeInsets.all(12),
                                decoration: BoxDecoration(
                                  color: selected
                                      ? paleBlue.withValues(alpha: 0.55)
                                      : context.insetSurface,
                                  borderRadius: BorderRadius.circular(14),
                                  border: Border.all(
                                    color: selected
                                        ? primaryBlue
                                        : context.cardOutline,
                                    width: selected ? 1.4 : 1,
                                  ),
                                ),
                                child: Column(
                                  children: [
                                    Row(
                                      children: [
                                        Container(
                                          width: 40,
                                          height: 40,
                                          decoration: BoxDecoration(
                                            color: selected
                                                ? primaryBlue
                                                : context.cardSurface,
                                            borderRadius: BorderRadius.circular(
                                              11,
                                            ),
                                          ),
                                          child: Icon(
                                            s.iconData,
                                            color: selected
                                                ? Colors.white
                                                : primaryBlue,
                                            size: 20,
                                          ),
                                        ),
                                        const SizedBox(width: 10),
                                        Expanded(
                                          child: Column(
                                            crossAxisAlignment:
                                                CrossAxisAlignment.start,
                                            children: [
                                              Text(
                                                s.name,
                                                style: TextStyle(
                                                  fontWeight: FontWeight.w700,
                                                  fontSize: 14,
                                                  color: context.headingColor,
                                                ),
                                              ),
                                              Text(
                                                '${s.formattedPrice}đ/${s.unit} · ${s.estimatedHours} giờ',
                                                style: TextStyle(
                                                  fontSize: 12,
                                                  color: context.mutedColor,
                                                ),
                                              ),
                                            ],
                                          ),
                                        ),
                                        Row(
                                          mainAxisSize: MainAxisSize.min,
                                          children: [
                                            IconButton.filledTonal(
                                              visualDensity:
                                                  VisualDensity.compact,
                                              onPressed: qty <= 0
                                                  ? null
                                                  : () => _setQty(
                                                      s,
                                                      qty <= step
                                                          ? 0
                                                          : qty - step,
                                                    ),
                                              icon: const Icon(
                                                Icons.remove,
                                                size: 16,
                                              ),
                                            ),
                                            SizedBox(
                                              width: 44,
                                              child: Text(
                                                qty == 0
                                                    ? '0'
                                                    : (qty % 1 == 0
                                                          ? '${qty.toInt()}'
                                                          : qty.toStringAsFixed(
                                                              1,
                                                            )),
                                                textAlign: TextAlign.center,
                                                style: TextStyle(
                                                  fontWeight: FontWeight.w800,
                                                  color: context.headingColor,
                                                ),
                                              ),
                                            ),
                                            IconButton.filled(
                                              visualDensity:
                                                  VisualDensity.compact,
                                              style: IconButton.styleFrom(
                                                backgroundColor: primaryBlue,
                                              ),
                                              onPressed: () => _setQty(
                                                s,
                                                qty == 0
                                                    ? (s.unit == 'kg' ? 3 : 1)
                                                    : qty + step,
                                              ),
                                              icon: const Icon(
                                                Icons.add,
                                                size: 16,
                                                color: Colors.white,
                                              ),
                                            ),
                                          ],
                                        ),
                                      ],
                                    ),
                                    if (s.unit == 'kg' && selected) ...[
                                      const SizedBox(height: 8),
                                      Row(
                                        children: _bags.map((b) {
                                          final active = qty == b.$1;
                                          return Expanded(
                                            child: Padding(
                                              padding:
                                                  const EdgeInsets.symmetric(
                                                    horizontal: 3,
                                                  ),
                                              child: InkWell(
                                                borderRadius:
                                                    BorderRadius.circular(10),
                                                onTap: () => _setQty(s, b.$1),
                                                child: Container(
                                                  padding:
                                                      const EdgeInsets.symmetric(
                                                        vertical: 6,
                                                      ),
                                                  decoration: BoxDecoration(
                                                    color: active
                                                        ? darkBlue
                                                        : context.cardSurface,
                                                    borderRadius:
                                                        BorderRadius.circular(
                                                          10,
                                                        ),
                                                    border: Border.all(
                                                      color: active
                                                          ? darkBlue
                                                          : context.cardOutline,
                                                    ),
                                                  ),
                                                  child: Column(
                                                    children: [
                                                      Text(
                                                        b.$2,
                                                        style: TextStyle(
                                                          fontSize: 11.5,
                                                          fontWeight:
                                                              FontWeight.w700,
                                                          color: active
                                                              ? Colors.white
                                                              : context
                                                                    .headingColor,
                                                        ),
                                                      ),
                                                      Text(
                                                        b.$3,
                                                        style: TextStyle(
                                                          fontSize: 10.5,
                                                          color: active
                                                              ? Colors.white70
                                                              : context
                                                                    .mutedColor,
                                                        ),
                                                      ),
                                                    ],
                                                  ),
                                                ),
                                              ),
                                            ),
                                          );
                                        }).toList(),
                                      ),
                                    ],
                                  ],
                                ),
                              );
                            }),
                          ],
                        ),
                      ),
                    ),

                    // BƯỚC 2: THU GOM & GIAO TRẢ
                    Visibility(
                      visible: _step == 1,
                      maintainState: true,
                      child: _stepCard(
                        title: 'Thu gom & giao trả',
                        trailing: TextButton.icon(
                          onPressed: _pickAddress,
                          icon: const Icon(Icons.bookmark_outline, size: 17),
                          label: const Text('Sổ địa chỉ'),
                        ),
                        child: Column(
                          children: [
                            TextFormField(
                              controller: _nameCtrl,
                              decoration: const InputDecoration(
                                labelText: 'Người liên hệ',
                                prefixIcon: Icon(Icons.person_outline),
                              ),
                              validator: (v) => (v == null || v.trim().isEmpty)
                                  ? 'Nhập tên người liên hệ'
                                  : null,
                            ),
                            const SizedBox(height: 12),
                            TextFormField(
                              controller: _phoneCtrl,
                              keyboardType: TextInputType.phone,
                              decoration: const InputDecoration(
                                labelText: 'Số điện thoại',
                                prefixIcon: Icon(Icons.phone_outlined),
                              ),
                              validator: (v) =>
                                  !RegExp(r'^0\d{9}$').hasMatch(v?.trim() ?? '')
                                  ? 'Nhập 10 chữ số, bắt đầu bằng 0'
                                  : null,
                            ),
                            const SizedBox(height: 12),
                            TextFormField(
                              controller: _addressCtrl,
                              decoration: const InputDecoration(
                                labelText: 'Địa chỉ thu gom',
                                prefixIcon: Icon(Icons.location_on_outlined),
                              ),
                              onChanged: (_) => setState(() {}),
                              validator: (v) => (v == null || v.trim().isEmpty)
                                  ? 'Nhập địa chỉ thu gom'
                                  : null,
                            ),
                            if (_addressIsNew)
                              CheckboxListTile(
                                value: _saveAddress,
                                onChanged: (v) =>
                                    setState(() => _saveAddress = v ?? false),
                                dense: true,
                                contentPadding: EdgeInsets.zero,
                                controlAffinity:
                                    ListTileControlAffinity.leading,
                                title: const Text(
                                  'Lưu địa chỉ này vào sổ để lần sau chọn nhanh',
                                ),
                              ),
                            const SizedBox(height: 12),
                            InkWell(
                              borderRadius: BorderRadius.circular(14),
                              onTap: _pickDateTime,
                              child: InputDecorator(
                                decoration: InputDecoration(
                                  labelText:
                                      'Giờ thu gom (${_shop.hoursLabel})',
                                  prefixIcon: const Icon(
                                    Icons.schedule_outlined,
                                  ),
                                ),
                                child: Row(
                                  mainAxisAlignment:
                                      MainAxisAlignment.spaceBetween,
                                  children: [
                                    Text(
                                      _fmtDateTime(_pickupTime),
                                      style: const TextStyle(
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                    const Icon(
                                      Icons.edit_calendar_outlined,
                                      size: 18,
                                      color: primaryBlue,
                                    ),
                                  ],
                                ),
                              ),
                            ),
                            const SizedBox(height: 12),
                            InkWell(
                              borderRadius: BorderRadius.circular(14),
                              onTap: _pickDelivery,
                              child: InputDecorator(
                                decoration: InputDecoration(
                                  labelText: 'Giờ giao trả',
                                  helperText:
                                      'Sớm nhất ${_fmtDateTime(_earliestDelivery)} (cần $_maxHours giờ xử lý)',
                                  prefixIcon: const Icon(
                                    Icons.local_shipping_outlined,
                                  ),
                                ),
                                child: Row(
                                  mainAxisAlignment:
                                      MainAxisAlignment.spaceBetween,
                                  children: [
                                    Text(
                                      _fmtDateTime(_deliveryTime),
                                      style: const TextStyle(
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                    const Icon(
                                      Icons.edit_calendar_outlined,
                                      size: 18,
                                      color: primaryBlue,
                                    ),
                                  ],
                                ),
                              ),
                            ),
                            const SizedBox(height: 12),
                            TextFormField(
                              controller: _noteCtrl,
                              maxLines: 2,
                              decoration: const InputDecoration(
                                labelText: 'Ghi chú (vết bẩn, đồ dễ ra màu...)',
                                prefixIcon: Icon(Icons.note_outlined),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),

                    // BƯỚC 3: THANH TOÁN & TÓM TẮT
                    Visibility(
                      visible: _step == 2,
                      maintainState: true,
                      child: _stepCard(
                        title: 'Thanh toán & Tóm tắt',
                        child: Column(
                          children: [
                            // Xem lại trước khi đặt; bấm để sửa bước tương ứng.
                            _recapRow(
                              Icons.local_laundry_service_outlined,
                              _pickedServices
                                  .map((x) {
                                    final q = _quantities[x.id] ?? 0;
                                    return '${x.name} × ${q % 1 == 0 ? q.toInt() : q} ${x.unit}';
                                  })
                                  .join('\n'),
                              0,
                            ),
                            _recapRow(
                              Icons.place_outlined,
                              '${_nameCtrl.text.trim()} · ${_phoneCtrl.text.trim()}\n${_addressCtrl.text.trim()}',
                              1,
                            ),
                            _recapRow(
                              Icons.schedule_outlined,
                              'Lấy ${_fmtDateTime(_pickupTime)} · Giao ${_fmtDateTime(_deliveryTime)}',
                              1,
                            ),
                            const Divider(height: 24),
                            Row(
                              children: [
                                Expanded(
                                  child: _payOption(
                                    value: 'cod',
                                    icon: Icons.payments_outlined,
                                    title: 'Tiền mặt',
                                    sub: 'Trả khi nhận đồ',
                                  ),
                                ),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: _payOption(
                                    value: 'vietqr',
                                    icon: Icons.qr_code_2_rounded,
                                    title: 'Chuyển khoản',
                                    sub: 'Quét mã VietQR',
                                  ),
                                ),
                              ],
                            ),
                            if (_shop.freeShipFrom > 0 && _subtotal > 0) ...[
                              const SizedBox(height: 14),
                              Container(
                                padding: const EdgeInsets.all(11),
                                decoration: BoxDecoration(
                                  color: freeRemaining <= 0
                                      ? const Color(0xFFDDF6EA)
                                      : paleBlue,
                                  borderRadius: BorderRadius.circular(12),
                                ),
                                child: Row(
                                  children: [
                                    Icon(
                                      freeRemaining <= 0
                                          ? Icons.check_circle_outline
                                          : Icons.local_shipping_outlined,
                                      size: 18,
                                      color: freeRemaining <= 0
                                          ? const Color(0xFF0B7A50)
                                          : primaryBlue,
                                    ),
                                    const SizedBox(width: 8),
                                    Expanded(
                                      child: Text(
                                        freeRemaining <= 0
                                            ? 'Bạn đã được miễn phí giao nhận!'
                                            : 'Thêm ${_money(freeRemaining)} để được miễn phí giao nhận.',
                                        style: TextStyle(
                                          fontSize: 12.5,
                                          fontWeight: FontWeight.w600,
                                          color: freeRemaining <= 0
                                              ? const Color(0xFF0B7A50)
                                              : darkBlue,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                            const Divider(height: 24),
                            _summaryRow('Tạm tính dịch vụ', _money(_subtotal)),
                            const SizedBox(height: 6),
                            _summaryRow(
                              'Phí giao nhận',
                              _subtotal <= 0
                                  ? '0đ'
                                  : (_shippingFee == 0
                                        ? 'Miễn phí'
                                        : _money(_shippingFee)),
                              valueColor: _shippingFee == 0 && _subtotal > 0
                                  ? const Color(0xFF0B7A50)
                                  : null,
                            ),
                            if (_loyaltyDiscount > 0) ...[
                              const SizedBox(height: 6),
                              _summaryRow(
                                'Ưu đãi khách thân thiết',
                                '-${_money(_loyaltyDiscount)}',
                                valueColor: const Color(0xFF0B7A50),
                              ),
                            ],
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
      ),
    );
  }

  Widget _payOption({
    required String value,
    required IconData icon,
    required String title,
    required String sub,
  }) {
    final active = _paymentMethod == value;
    return WashCareScaleTap(
      onTap: () => setState(() => _paymentMethod = value),
      child: AnimatedContainer(
        duration: WashCareTokens.fast,
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: active ? paleBlue : context.insetSurface,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
            color: active ? primaryBlue : context.cardOutline,
            width: active ? 1.6 : 1,
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(icon, color: active ? primaryBlue : context.mutedColor),
            const SizedBox(height: 6),
            Text(
              title,
              style: TextStyle(
                fontWeight: FontWeight.w700,
                fontSize: 13.5,
                color: context.headingColor,
              ),
            ),
            Text(
              sub,
              style: TextStyle(fontSize: 11.5, color: context.mutedColor),
            ),
          ],
        ),
      ),
    );
  }

  Widget _recapRow(IconData icon, String text, int step) {
    return InkWell(
      onTap: () => _goTo(step),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 6),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(icon, size: 18, color: primaryBlue),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                text,
                style: TextStyle(fontSize: 13.5, color: context.headingColor),
              ),
            ),
            Icon(Icons.edit_outlined, size: 16, color: context.mutedColor),
          ],
        ),
      ),
    );
  }

  Widget _summaryRow(String label, String value, {Color? valueColor}) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(
          label,
          style: TextStyle(color: context.mutedColor, fontSize: 13.5),
        ),
        Text(
          value,
          style: TextStyle(
            fontWeight: FontWeight.w700,
            fontSize: 14,
            color: valueColor ?? context.headingColor,
          ),
        ),
      ],
    );
  }
}
