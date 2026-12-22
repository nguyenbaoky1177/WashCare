import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/api_client.dart';
import '../../core/app_colors.dart';
import '../../core/app_settings.dart';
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

/// Bảng giá: tìm nhanh, lọc danh mục, mỗi dịch vụ một dòng (tên, mô tả, giá/đơn vị, thời gian xử lý).
class ServiceCatalog extends StatefulWidget {
  const ServiceCatalog({
    super.key,
    required this.services,
    required this.loading,
    required this.failed,
    required this.onRetry,
    required this.onOpen,
  });

  final List<ServiceModel> services;
  final bool loading;
  final bool failed;
  final VoidCallback onRetry;
  final ValueChanged<ServiceModel> onOpen;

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
          AppSettings.text(context, 'Bảng giá dịch vụ', 'Price list'),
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
          Container(
            decoration: BoxDecoration(
              color: context.cardSurface,
              borderRadius: BorderRadius.circular(WashCareTokens.rLg),
              border: Border.all(color: context.cardOutline),
            ),
            clipBehavior: Clip.antiAlias,
            child: Column(
              children: [
                for (var i = 0; i < shown.length; i++) ...[
                  if (i > 0)
                    Divider(height: 1, indent: 78, color: context.cardOutline),
                  _ServiceRow(
                    service: shown[i],
                    onTap: () => widget.onOpen(shown[i]),
                  ),
                ],
              ],
            ),
          ),
      ],
    );
  }
}

class _ServiceRow extends StatelessWidget {
  const _ServiceRow({required this.service, required this.onTap});

  final ServiceModel service;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final s = service;
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 12, 12, 12),
        child: Row(
          children: [
            ServiceThumb(service: s),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    s.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w700,
                      color: context.headingColor,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    s.description.isNotEmpty
                        ? s.description
                        : 'Xử lý khoảng ${s.estimatedHours} giờ',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 12.5, color: context.mutedColor),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Text.rich(
                  TextSpan(
                    text: '${s.formattedPrice}đ',
                    style: const TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w800,
                      color: primaryBlue,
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
                ),
                const SizedBox(height: 2),
                Text(
                  '${s.estimatedHours}h',
                  style: TextStyle(fontSize: 12, color: context.mutedColor),
                ),
              ],
            ),
          ],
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
