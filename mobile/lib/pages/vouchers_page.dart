import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../core/app_colors.dart';
import '../core/format.dart';
import '../core/order_service.dart';
import '../widgets/washcare_ui.dart';
import 'order_page.dart';

/// Kho voucher ưu đãi trên App Mobile — đồng bộ với trang /voucher trên Web.
class VouchersPage extends StatefulWidget {
  const VouchersPage({super.key});

  @override
  State<VouchersPage> createState() => _VouchersPageState();
}

class _VouchersPageState extends State<VouchersPage> {
  List<Map<String, dynamic>> _vouchers = [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    final list = await OrderService.getActiveVouchers();
    if (!mounted) return;
    setState(() {
      _vouchers = list;
      _loading = false;
    });
  }

  void _copy(String code) {
    Clipboard.setData(ClipboardData(text: code));
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text('Đã sao chép mã $code!')));
  }

  void _useNow(String code) {
    Navigator.push(
      context,
      washCareRoute(OrderPage(initialVoucherCode: code)),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: context.pageSurface,
      appBar: AppBar(
        title: const Text(
          'Kho voucher',
          style: TextStyle(fontWeight: FontWeight.w800),
        ),
        actions: [
          IconButton(
            tooltip: 'Làm mới',
            onPressed: _load,
            icon: const Icon(Icons.refresh_rounded),
          ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: _load,
        child: _loading
            ? const Center(child: CircularProgressIndicator())
            : _vouchers.isEmpty
            ? ListView(
                padding: const EdgeInsets.all(24),
                children: [
                  const SizedBox(height: 60),
                  Icon(
                    Icons.confirmation_number_outlined,
                    size: 56,
                    color: context.mutedColor,
                  ),
                  const SizedBox(height: 12),
                  Text(
                    'Hiện chưa có mã giảm giá nào',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontWeight: FontWeight.w700,
                      fontSize: 16,
                      color: context.headingColor,
                    ),
                  ),
                ],
              )
            : ListView.separated(
                padding: const EdgeInsets.all(16),
                itemCount: _vouchers.length,
                separatorBuilder: (_, _) => const SizedBox(height: 12),
                itemBuilder: (context, idx) {
                  final v = _vouchers[idx];
                  final code = v['code']?.toString() ?? '';
                  final desc = v['description']?.toString() ?? '';
                  final type = v['discountType']?.toString() ?? 'Fixed';
                  final val = (v['value'] as num?)?.toDouble() ?? 0;
                  final minSub =
                      (v['minOrderSubtotal'] as num?)?.toDouble() ?? 0;
                  final maxUses = (v['maxUses'] as num?)?.toInt() ?? 0;
                  final used = (v['usedCount'] as num?)?.toInt() ?? 0;
                  final rem = maxUses > 0 ? (maxUses - used).clamp(0, maxUses) : null;

                  final Color accent;
                  final String bigLabel;
                  final IconData icon;
                  if (type == 'FreeShip') {
                    accent = const Color(0xFF0B7A50);
                    bigLabel = 'FREE\nSHIP';
                    icon = Icons.local_shipping_outlined;
                  } else if (type == 'Percent') {
                    accent = const Color(0xFFD97706);
                    bigLabel = '-${val.toInt()}%';
                    icon = Icons.percent_rounded;
                  } else {
                    accent = primaryBlue;
                    bigLabel = '-${formatVnd(val)}';
                    icon = Icons.confirmation_number_outlined;
                  }

                  return Container(
                    decoration: BoxDecoration(
                      color: context.cardSurface,
                      borderRadius: BorderRadius.circular(18),
                      border: Border.all(color: context.cardOutline),
                    ),
                    clipBehavior: Clip.antiAlias,
                    child: IntrinsicHeight(
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Container(
                            width: 102,
                            color: accent,
                            padding: const EdgeInsets.all(10),
                            child: Column(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Icon(icon, color: Colors.white, size: 22),
                                const SizedBox(height: 6),
                                Text(
                                  bigLabel,
                                  textAlign: TextAlign.center,
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontWeight: FontWeight.w800,
                                    fontSize: 14,
                                    height: 1.15,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          Expanded(
                            child: Padding(
                              padding: const EdgeInsets.all(12),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    children: [
                                      Container(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 8,
                                          vertical: 3,
                                        ),
                                        decoration: BoxDecoration(
                                          color: accent.withValues(alpha: 0.12),
                                          borderRadius: BorderRadius.circular(8),
                                        ),
                                        child: Text(
                                          code,
                                          style: TextStyle(
                                            fontWeight: FontWeight.w800,
                                            fontSize: 13,
                                            color: accent,
                                          ),
                                        ),
                                      ),
                                      const Spacer(),
                                      if (rem != null)
                                        Text(
                                          'Còn $rem lượt',
                                          style: TextStyle(
                                            fontSize: 11.5,
                                            color: context.mutedColor,
                                          ),
                                        ),
                                    ],
                                  ),
                                  const SizedBox(height: 6),
                                  Text(
                                    desc.isNotEmpty
                                        ? desc
                                        : 'Ưu đãi giặt ủi WashCare',
                                    style: TextStyle(
                                      fontSize: 13.5,
                                      fontWeight: FontWeight.w600,
                                      color: context.headingColor,
                                    ),
                                  ),
                                  const SizedBox(height: 4),
                                  Text(
                                    minSub > 0
                                        ? 'Đơn tối thiểu ${formatVnd(minSub)}'
                                        : 'Áp dụng cho mọi đơn hàng',
                                    style: TextStyle(
                                      fontSize: 12,
                                      color: context.mutedColor,
                                    ),
                                  ),
                                  const SizedBox(height: 10),
                                  Row(
                                    children: [
                                      Expanded(
                                        child: OutlinedButton(
                                          onPressed: () => _copy(code),
                                          style: OutlinedButton.styleFrom(
                                            padding: const EdgeInsets.symmetric(
                                              vertical: 6,
                                            ),
                                          ),
                                          child: const Text('Sao chép'),
                                        ),
                                      ),
                                      const SizedBox(width: 8),
                                      Expanded(
                                        child: FilledButton(
                                          onPressed: () => _useNow(code),
                                          style: FilledButton.styleFrom(
                                            backgroundColor: primaryBlue,
                                            padding: const EdgeInsets.symmetric(
                                              vertical: 6,
                                            ),
                                          ),
                                          child: const Text('Dùng ngay'),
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
                  );
                },
              ),
      ),
    );
  }
}
