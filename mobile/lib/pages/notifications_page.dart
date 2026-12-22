import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../core/api_client.dart';
import '../core/app_colors.dart';
import '../core/app_nav.dart';
import '../core/design_tokens.dart';
import '../core/notification_service.dart';
import '../core/realtime_service.dart';
import '../models/notification_model.dart';
import '../widgets/washcare_ui.dart';

/// Trung tâm thông báo: lịch sử lưu trên máy chủ, trạng thái đọc đồng bộ với Web / thiết bị khác.
class NotificationsPage extends StatefulWidget {
  const NotificationsPage({super.key});

  @override
  State<NotificationsPage> createState() => _NotificationsPageState();
}

class _NotificationsPageState extends State<NotificationsPage> {
  static const _pageSize = 30;
  final List<NotificationModel> _items = [];
  bool _loading = true;
  bool _loadingMore = false;
  bool _hasMore = false;
  String? _error;
  bool _unreadOnly = false;

  @override
  void initState() {
    super.initState();
    _refresh();
    RealtimeService.orderTick.addListener(_refresh);
  }

  @override
  void dispose() {
    RealtimeService.orderTick.removeListener(_refresh);
    super.dispose();
  }

  Future<void> _refresh() async {
    try {
      final items = await NotificationService.getNotifications(
        limit: _pageSize,
      );
      if (!mounted) return;
      setState(() {
        _items
          ..clear()
          ..addAll(items);
        _hasMore = items.length == _pageSize;
        _error = null;
        _loading = false;
      });
    } on ApiException catch (e) {
      if (mounted) {
        setState(() {
          _error = e.message;
          _loading = false;
        });
      }
    }
  }

  Future<void> _loadMore() async {
    if (_loadingMore || _items.isEmpty) return;
    setState(() => _loadingMore = true);
    try {
      final more = await NotificationService.getNotifications(
        limit: _pageSize,
        before: int.tryParse(_items.last.id),
      );
      if (!mounted) return;
      setState(() {
        _items.addAll(more);
        _hasMore = more.length == _pageSize;
      });
    } on ApiException catch (e) {
      _snack(e.message);
    } finally {
      if (mounted) setState(() => _loadingMore = false);
    }
  }

  void _snack(String text) {
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
    }
  }

  void _setRead(String id) {
    final i = _items.indexWhere((n) => n.id == id);
    if (i >= 0) _items[i] = _items[i].copyWith(isRead: true);
  }

  Future<void> _markAll() async {
    HapticFeedback.selectionClick();
    try {
      await NotificationService.markAllAsRead();
      setState(() {
        for (final n in _items.toList()) {
          _setRead(n.id);
        }
      });
    } on ApiException catch (e) {
      _snack(e.message);
    }
  }

  Future<void> _open(NotificationModel item) async {
    if (!item.isRead) {
      setState(() => _setRead(item.id));
      NotificationService.markAsRead(item.id).catchError((_) {});
    }
    // Luôn tải trạng thái mới nhất của đơn, không dựa vào nội dung thông báo (có thể đã cũ).
    if (item.orderId != null) await AppNav.openOrder(item.orderId!);
  }

  static String _group(DateTime d) {
    final now = DateTime.now();
    final days = DateTime(
      now.year,
      now.month,
      now.day,
    ).difference(DateTime(d.year, d.month, d.day)).inDays;
    return days <= 0
        ? 'Hôm nay'
        : days == 1
        ? 'Hôm qua'
        : 'Trước đó';
  }

  static String _time(DateTime d) {
    final diff = DateTime.now().difference(d);
    if (diff.inMinutes < 1) return 'Vừa xong';
    if (diff.inMinutes < 60) return '${diff.inMinutes} phút';
    if (diff.inHours < 24) {
      return '${d.hour.toString().padLeft(2, '0')}:${d.minute.toString().padLeft(2, '0')}';
    }
    return '${d.day.toString().padLeft(2, '0')}/${d.month.toString().padLeft(2, '0')}';
  }

  @override
  Widget build(BuildContext context) {
    final list = _unreadOnly ? _items.where((n) => !n.isRead).toList() : _items;
    return Scaffold(
      backgroundColor: context.pageSurface,
      appBar: AppBar(
        title: const Text('Thông báo'),
        actions: [
          ValueListenableBuilder<int>(
            valueListenable: NotificationService.unread,
            builder: (context, unread, _) => unread == 0
                ? const SizedBox.shrink()
                : TextButton(
                    onPressed: _markAll,
                    style: TextButton.styleFrom(
                      foregroundColor: const Color(0xFF7DD3FC),
                    ),
                    child: const Text(
                      'Đọc tất cả',
                      style: TextStyle(fontWeight: FontWeight.w700),
                    ),
                  ),
          ),
        ],
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(52),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
            child: ValueListenableBuilder<int>(
              valueListenable: NotificationService.unread,
              builder: (context, unread, _) => SegmentedButton<bool>(
                showSelectedIcon: false,
                style: SegmentedButton.styleFrom(
                  foregroundColor: Colors.white70,
                  selectedForegroundColor: amberInk,
                  selectedBackgroundColor: amberAccent,
                  side: BorderSide(color: Colors.white.withValues(alpha: 0.25)),
                  visualDensity: VisualDensity.compact,
                ),
                segments: [
                  const ButtonSegment(value: false, label: Text('Tất cả')),
                  ButtonSegment(
                    value: true,
                    label: Text(unread > 0 ? 'Chưa đọc ($unread)' : 'Chưa đọc'),
                  ),
                ],
                selected: {_unreadOnly},
                onSelectionChanged: (s) =>
                    setState(() => _unreadOnly = s.first),
              ),
            ),
          ),
        ),
      ),
      body: RefreshIndicator(onRefresh: _refresh, child: _body(list)),
    );
  }

  Widget _body(List<NotificationModel> list) {
    if (_loading) {
      return const Padding(
        padding: EdgeInsets.all(16),
        child: WashCareSkeletonList(count: 6, cardHeight: 76),
      );
    }
    if (_error != null && _items.isEmpty) {
      return _scrollable(
        WashCareStateView(
          icon: Icons.wifi_off_rounded,
          title: 'Chưa tải được thông báo',
          message: _error!,
          actionLabel: 'Thử lại',
          onAction: () {
            setState(() => _loading = true);
            _refresh();
          },
          isError: true,
        ),
      );
    }
    if (list.isEmpty) {
      return _scrollable(
        WashCareStateView(
          icon: Icons.notifications_off_outlined,
          title: _unreadOnly
              ? 'Bạn đã đọc hết thông báo'
              : 'Chưa có thông báo nào',
          message: 'Báo giá, tiến độ giặt và giao nhận của đơn sẽ hiện ở đây.',
        ),
      );
    }
    return ListView.builder(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: EdgeInsets.fromLTRB(
        16,
        8,
        16,
        MediaQuery.paddingOf(context).bottom + 24,
      ),
      itemCount: list.length + (_hasMore && !_unreadOnly ? 1 : 0),
      itemBuilder: (context, i) {
        if (i == list.length) {
          return Padding(
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: Center(
              child: _loadingMore
                  ? const CircularProgressIndicator()
                  : OutlinedButton(
                      onPressed: _loadMore,
                      child: const Text('Xem thông báo cũ hơn'),
                    ),
            ),
          );
        }
        final item = list[i];
        final header =
            i == 0 || _group(list[i - 1].createdAt) != _group(item.createdAt);
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (header)
              Padding(
                padding: const EdgeInsets.fromLTRB(4, 14, 4, 8),
                child: Text(
                  _group(item.createdAt).toUpperCase(),
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 0.6,
                    color: context.mutedColor,
                  ),
                ),
              ),
            _NotificationTile(
              item: item,
              time: _time(item.createdAt),
              onTap: () => _open(item),
            ),
          ],
        );
      },
    );
  }

  Widget _scrollable(Widget child) => LayoutBuilder(
    builder: (context, c) => SingleChildScrollView(
      physics: const AlwaysScrollableScrollPhysics(),
      child: SizedBox(
        height: c.maxHeight,
        child: Center(child: child),
      ),
    ),
  );
}

class _NotificationTile extends StatelessWidget {
  const _NotificationTile({
    required this.item,
    required this.time,
    required this.onTap,
  });

  final NotificationModel item;
  final String time;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final unread = !item.isRead;
    final color = item.needsAction
        ? const Color(0xFFB45309)
        : (unread ? primaryBlue : context.mutedColor);
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Material(
        color: unread ? context.accentSurface : context.cardSurface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(WashCareTokens.rLg),
          side: BorderSide(
            color: unread
                ? primaryBlue.withValues(alpha: 0.25)
                : context.cardOutline,
          ),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(14, 12, 12, 12),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  width: 38,
                  height: 38,
                  decoration: BoxDecoration(
                    color: color.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Icon(item.iconData, size: 20, color: color),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(
                            child: Text(
                              item.title,
                              style: TextStyle(
                                fontWeight: unread
                                    ? FontWeight.w800
                                    : FontWeight.w600,
                                fontSize: 14,
                                color: context.headingColor,
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Text(
                            time,
                            style: TextStyle(
                              fontSize: 11.5,
                              color: context.mutedColor,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 3),
                      Text(
                        item.message,
                        style: TextStyle(
                          fontSize: 13,
                          height: 1.35,
                          color: context.detailColor,
                        ),
                      ),
                      if (item.needsAction && unread) ...[
                        const SizedBox(height: 6),
                        Text(
                          'Cần bạn xử lý',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                            color: color,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
                if (unread)
                  Padding(
                    padding: const EdgeInsets.only(left: 8, top: 4),
                    child: Container(
                      width: 8,
                      height: 8,
                      decoration: const BoxDecoration(
                        color: primaryBlue,
                        shape: BoxShape.circle,
                      ),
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
