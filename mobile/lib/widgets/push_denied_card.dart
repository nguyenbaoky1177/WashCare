import 'package:flutter/material.dart';

import '../core/push_service.dart';

/// Hiện khi người dùng đã tắt quyền thông báo: nếu không, khách sẽ không biết tiệm đang chờ xác nhận báo giá.
class PushDeniedCard extends StatelessWidget {
  const PushDeniedCard({
    super.key,
    this.padding = const EdgeInsets.fromLTRB(16, 16, 16, 0),
  });

  final EdgeInsets padding;

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<bool>(
      valueListenable: PushService.denied,
      builder: (context, denied, _) => !denied
          ? const SizedBox.shrink()
          : Padding(
              padding: padding,
              child: Material(
                color: Colors.orange.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(16),
                child: ListTile(
                  leading: const Icon(
                    Icons.notifications_off_outlined,
                    color: Colors.orange,
                  ),
                  title: const Text('Thông báo đang tắt'),
                  subtitle: const Text(
                    'Bật để biết ngay khi tiệm báo giá hoặc giao đồ.',
                  ),
                  trailing: TextButton(
                    onPressed: PushService.openSettings,
                    child: const Text('Bật'),
                  ),
                ),
              ),
            ),
    );
  }
}
