import 'package:flutter/material.dart';

import '../../core/app_colors.dart';
import '../../core/notification_service.dart';
import '../washcare_ui.dart';

/// Đầu Trang chủ: lời chào, chuông thông báo và hai việc chính (đặt đơn, gợi ý dịch vụ).
class HomeHeader extends StatelessWidget {
  const HomeHeader({
    super.key,
    required this.shopName,
    required this.userName,
    required this.tagline,
    required this.onOrder,
    required this.onSuggest,
    required this.onNotifications,
  });

  final String shopName;
  final String? userName;
  final String tagline;
  final VoidCallback onOrder;
  final VoidCallback onSuggest;
  final VoidCallback onNotifications;

  @override
  Widget build(BuildContext context) {
    final topPad = MediaQuery.paddingOf(context).top;
    return Container(
      padding: EdgeInsets.fromLTRB(18, topPad + 12, 18, 20),
      decoration: const BoxDecoration(
        color: nightBlue,
        borderRadius: BorderRadius.vertical(bottom: Radius.circular(24)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const WashCareBrandMark(size: 36),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      shopName,
                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w800,
                        color: Colors.white,
                      ),
                    ),
                    if (userName case final name? when name.isNotEmpty)
                      Text(
                        'Xin chào, $name',
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 12.5,
                          color: Colors.white.withValues(alpha: 0.72),
                        ),
                      ),
                  ],
                ),
              ),
              _Bell(onTap: onNotifications),
            ],
          ),
          const SizedBox(height: 18),
          const Text(
            'Hôm nay bạn cần giặt gì?',
            style: TextStyle(
              fontSize: 22,
              fontWeight: FontWeight.w800,
              letterSpacing: -0.4,
              color: Colors.white,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            tagline,
            style: TextStyle(
              fontSize: 13,
              color: Colors.white.withValues(alpha: 0.75),
            ),
          ),
          const SizedBox(height: 16),
          Row(
            children: [
              Expanded(
                child: FilledButton.icon(
                  style: FilledButton.styleFrom(
                    backgroundColor: amberAccent,
                    foregroundColor: amberInk,
                    minimumSize: const Size(0, 52),
                  ),
                  onPressed: onOrder,
                  icon: const Icon(Icons.add_rounded),
                  label: const Text(
                    'Đặt đơn mới',
                    style: TextStyle(
                      fontSize: 15.5,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 10),
              OutlinedButton.icon(
                style: OutlinedButton.styleFrom(
                  foregroundColor: Colors.white,
                  minimumSize: const Size(0, 52),
                  side: BorderSide(color: Colors.white.withValues(alpha: 0.35)),
                ),
                onPressed: onSuggest,
                icon: const Icon(Icons.auto_awesome, size: 18),
                label: const Text('Gợi ý'),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _Bell extends StatelessWidget {
  const _Bell({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<int>(
      valueListenable: NotificationService.unread,
      builder: (context, unread, _) => IconButton(
        tooltip: unread == 0 ? 'Thông báo' : '$unread thông báo chưa đọc',
        onPressed: onTap,
        style: IconButton.styleFrom(
          backgroundColor: Colors.white.withValues(alpha: 0.10),
          minimumSize: const Size(46, 46),
        ),
        icon: Badge(
          isLabelVisible: unread > 0,
          backgroundColor: amberAccent,
          textColor: amberInk,
          label: Text(unread > 99 ? '99+' : '$unread'),
          child: const Icon(
            Icons.notifications_none_rounded,
            color: Colors.white,
          ),
        ),
      ),
    );
  }
}
