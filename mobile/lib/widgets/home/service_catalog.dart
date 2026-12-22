import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/api_client.dart';
import '../../core/app_colors.dart';
import '../../core/design_tokens.dart';
import '../../models/models.dart';
import '../washcare_ui.dart';

String? servicePhotoUrl(ServiceModel s) {
  final raw = s.imageUrl ?? '';
  if (raw.isEmpty || raw.toLowerCase().endsWith('.svg')) return null;
  return raw.startsWith('http') ? raw : '${ApiClient.hostUrl}$raw';
}

/// Ảnh dịch vụ nếu tiệm đã tải lên, không thì icon trên nền xanh nhạt (một màu cho mọi danh mục).
class ServiceThumb extends StatelessWidget {
  const ServiceThumb({super.key, required this.service, this.size = 52});

  final ServiceModel service;
  final double size;

  @override
  Widget build(BuildContext context) {
    final fallback = ColoredBox(
      color: context.isDarkTheme ? const Color(0xFF1E2B45) : paleBlue,
      child: Center(
        child: Icon(service.iconData, color: primaryBlue, size: size * 0.46),
      ),
    );
    return ClipRRect(
      borderRadius: BorderRadius.circular(size * 0.27),
      child: SizedBox(
        width: size,
        height: size,
        child: WashCareNetworkImage(
          url: servicePhotoUrl(service),
          fallback: fallback,
        ),
      ),
    );
  }
}

/// Bảng giá: tìm nhanh, lọc danh mục, lưới 2 cột (tên, giá/đơn vị, thời gian xử lý, nút đặt ngay).
/// Mô tả đầy đủ nằm trong tấm chi tiết khi chạm vào ô.
class ServiceCatalog extends StatefulWidget {
  const ServiceCatalog({
    super.key,
    required this.services,
    required this.loading,
    required this.failed,
    required this.onRetry,
    required this.onOpen,
    required this.onOrder,
  });

  final List<ServiceModel> services;
  final bool loading;
  final bool failed;
  final VoidCallback onRetry;
  final ValueChanged<ServiceModel> onOpen;
  final ValueChanged<ServiceModel> onOrder;

  @override
  State<ServiceCatalog> createState() => _ServiceCatalogState();
}

class _ServiceCatalogState extends State<ServiceCatalog> {
  final _search = TextEditingController();
  String _category = '';

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  void _reset() => setState(() {
    _category = '';
    _search.clear();
  });

  @override
  Widget build(BuildContext context) {
    final all = widget.services;
    final categories = all
        .map((s) => s.category)
        .where((c) => c.isNotEmpty)
        .toSet()
        .toList();
    final q = _search.text.trim().toLowerCase();
    final shown = all
        .where(
          (s) =>
              (_category.isEmpty || s.category == _category) &&
              (q.isEmpty ||
                  s.name.toLowerCase().contains(q) ||
                  s.description.toLowerCase().contains(q)),
        )
        .toList();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Bảng giá dịch vụ',
          style: TextStyle(
            fontSize: 19,
            fontWeight: FontWeight.w800,
            letterSpacing: -0.3,
            color: context.headingColor,
          ),
        ),
        const SizedBox(height: 2),
        Text(
          'Giá theo kg là tạm tính, tiệm cân thực tế rồi báo bạn xác nhận.',
          style: TextStyle(fontSize: 12.5, color: context.mutedColor),
        ),
        const SizedBox(height: 12),
        TextField(
          controller: _search,
          onChanged: (_) => setState(() {}),
          textInputAction: TextInputAction.search,
          decoration: InputDecoration(
            hintText: 'Tìm: giặt sấy, vest, giày, chăn...',
            prefixIcon: const Icon(Icons.search_rounded, size: 20),
            suffixIcon: _search.text.isEmpty
                ? null
                : IconButton(
                    tooltip: 'Xóa tìm kiếm',
                    icon: const Icon(Icons.close_rounded, size: 18),
                    onPressed: () => setState(_search.clear),
                  ),
          ),
        ),
        if (categories.length > 1) ...[
          const SizedBox(height: 10),
          SizedBox(
            height: 36,
            child: ListView(
              scrollDirection: Axis.horizontal,
              children: [
                for (final c in ['', ...categories])
                  Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: ChoiceChip(
                      label: Text(c.isEmpty ? 'Tất cả' : c),
                      selected: _category == c,
                      showCheckmark: false,
                      selectedColor: darkBlue,
                      backgroundColor: context.cardSurface,
                      labelStyle: TextStyle(
                        color: _category == c
                            ? Colors.white
                            : context.detailColor,
                        fontWeight: FontWeight.w600,
                        fontSize: 13,
                      ),
                      shape: StadiumBorder(
                        side: BorderSide(
                          color: _category == c
                              ? darkBlue
                              : context.cardOutline,
                        ),
                      ),
                      onSelected: (_) {
                        HapticFeedback.selectionClick();
                        setState(() => _category = c);
                      },
                    ),
                  ),
              ],
            ),
          ),
        ],
        const SizedBox(height: 12),
        if (widget.loading && all.isEmpty)
          const WashCareSkeletonList(count: 4, cardHeight: 72)
        else if (widget.failed && all.isEmpty)
          WashCareStateView(
            icon: Icons.wifi_off_rounded,
            title: 'Chưa tải được bảng giá',
            message: 'Kiểm tra kết nối rồi thử lại.',
            actionLabel: 'Thử lại',
            onAction: widget.onRetry,
            isError: true,
          )
        else if (shown.isEmpty)
          WashCareStateView(
            icon: Icons.search_off_rounded,
            title: 'Không tìm thấy dịch vụ',
            message: 'Thử từ khóa khác hoặc chọn "Tất cả".',
            actionLabel: 'Xem tất cả',
            onAction: _reset,
          )
        else
          LayoutBuilder(
            builder: (context, box) {
              const gap = 10.0;
              final w = (box.maxWidth - gap) / 2;
              return Wrap(
                spacing: gap,
                runSpacing: gap,
                children: [
                  for (final s in shown)
                    SizedBox(
                      width: w,
                      child: _ServiceTile(
                        service: s,
                        onTap: () => widget.onOpen(s),
                        onOrder: () => widget.onOrder(s),
                      ),
                    ),
                ],
              );
            },
          ),
      ],
    );
  }
}

/// Màu nền icon theo nhóm dịch vụ: đủ để phân biệt nhóm khi lướt, không lòe loẹt.
(Color, Color) _tint(BuildContext context, String category) {
  final dark = context.isDarkTheme;
  final c = category.toLowerCase();
  final (Color bg, Color fg) = c.contains('giày')
      ? (const Color(0xFFFFF1DC), const Color(0xFFB45309))
      : c.contains('gia dụng')
      ? (const Color(0xFFE0F5EF), const Color(0xFF0F766E))
      : c.contains('hấp')
      ? (const Color(0xFFEFEAFE), const Color(0xFF6D28D9))
      : (paleBlue, primaryBlue);
  return dark ? (fg.withValues(alpha: 0.18), fg) : (bg, fg);
}

class _ServiceTile extends StatelessWidget {
  const _ServiceTile({
    required this.service,
    required this.onTap,
    required this.onOrder,
  });

  final ServiceModel service;
  final VoidCallback onTap;
  final VoidCallback onOrder;

  @override
  Widget build(BuildContext context) {
    final s = service;
    final (bg, fg) = _tint(context, s.category);
    return Material(
      color: context.cardSurface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(WashCareTokens.rLg),
        side: BorderSide(color: context.cardOutline),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 12, 10, 10),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    width: 42,
                    height: 42,
                    decoration: BoxDecoration(
                      color: bg,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Icon(s.iconData, color: fg, size: 21),
                  ),
                  const Spacer(),
                  Text(
                    '${s.estimatedHours}h',
                    style: TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w600,
                      color: context.mutedColor,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              // Cố định 2 dòng để các ô trong lưới thẳng hàng.
              SizedBox(
                height: 38,
                child: Text(
                  s.name,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 14,
                    height: 1.3,
                    fontWeight: FontWeight.w700,
                    color: context.headingColor,
                  ),
                ),
              ),
              const SizedBox(height: 6),
              Row(
                children: [
                  Expanded(
                    child: Text.rich(
                      TextSpan(
                        text: '${s.formattedPrice}đ',
                        style: TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w800,
                          color: context.headingColor,
                        ),
                        children: [
                          TextSpan(
                            text: '/${s.unit}',
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w500,
                              color: context.mutedColor,
                            ),
                          ),
                        ],
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  SizedBox(
                    width: 34,
                    height: 34,
                    child: IconButton.filled(
                      tooltip: 'Đặt ${s.name}',
                      padding: EdgeInsets.zero,
                      style: IconButton.styleFrom(backgroundColor: primaryBlue),
                      onPressed: onOrder,
                      icon: const Icon(
                        Icons.add_rounded,
                        size: 20,
                        color: Colors.white,
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Chi tiết một dịch vụ; [onOrder] mở đặt đơn với dịch vụ này được chọn sẵn.
void showServiceDetailSheet(
  BuildContext context,
  ServiceModel s,
  VoidCallback onOrder,
) {
  final photo = servicePhotoUrl(s);
  showModalBottomSheet<void>(
    context: context,
    showDragHandle: true,
    backgroundColor: context.cardSurface,
    builder: (ctx) => Padding(
      padding: EdgeInsets.fromLTRB(
        20,
        0,
        20,
        MediaQuery.paddingOf(ctx).bottom + 20,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (photo != null) ...[
            ClipRRect(
              borderRadius: BorderRadius.circular(16),
              child: SizedBox(
                height: 150,
                width: double.infinity,
                child: WashCareNetworkImage(
                  url: photo,
                  fallback: const SizedBox.shrink(),
                ),
              ),
            ),
            const SizedBox(height: 14),
          ],
          Row(
            children: [
              if (photo == null) ...[
                ServiceThumb(service: s, size: 44),
                const SizedBox(width: 12),
              ],
              Expanded(
                child: Text(
                  s.name,
                  style: TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.w800,
                    color: context.headingColor,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            [
              if (s.category.isNotEmpty) s.category,
              'Xử lý khoảng ${s.estimatedHours} giờ',
            ].join(' · '),
            style: TextStyle(fontSize: 13, color: context.mutedColor),
          ),
          if (s.description.isNotEmpty) ...[
            const SizedBox(height: 10),
            Text(
              s.description,
              style: TextStyle(
                fontSize: 14,
                height: 1.45,
                color: context.detailColor,
              ),
            ),
          ],
          const SizedBox(height: 18),
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      s.unit == 'kg' ? 'Giá tạm tính' : 'Đơn giá',
                      style: TextStyle(fontSize: 12, color: context.mutedColor),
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
              ),
              FilledButton(
                style: FilledButton.styleFrom(
                  backgroundColor: amberAccent,
                  foregroundColor: amberInk,
                  minimumSize: const Size(0, 48),
                  padding: const EdgeInsets.symmetric(horizontal: 22),
                ),
                onPressed: () {
                  Navigator.pop(ctx);
                  onOrder();
                },
                child: const Text('Đặt dịch vụ này'),
              ),
            ],
          ),
        ],
      ),
    ),
  );
}
