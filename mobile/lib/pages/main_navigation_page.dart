import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../core/realtime_service.dart';
import '../core/push_service.dart';
import '../core/app_nav.dart';
import '../core/app_colors.dart';
import '../core/app_settings.dart';
import '../core/design_tokens.dart';
import 'account_page.dart';
import 'active_orders_page.dart';
import 'home_page.dart';

class MainNavigationPage extends StatefulWidget {
  const MainNavigationPage({super.key});

  @override
  State<MainNavigationPage> createState() => _MainNavigationPageState();
}

class _MainNavigationPageState extends State<MainNavigationPage>
    with WidgetsBindingObserver {
  int _selectedIndex = 0;
  final Set<int> _loadedTabs = {0};

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    RealtimeService.start();
    PushService.onLogin();
    // Người dùng nhấn thông báo khi chưa đăng nhập: mở đơn đó ngay sau khi vào app.
    WidgetsBinding.instance.addPostFrameCallback(
      (_) => AppNav.consumePending(),
    );
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    RealtimeService.stop();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // Chạy nền: ngắt realtime (push đảm nhiệm). Quay lại: kết nối lại và tải dữ liệu bị lỡ.
    if (state == AppLifecycleState.resumed) {
      RealtimeService.resume();
      PushService.recheck();
    } else if (state == AppLifecycleState.paused) {
      RealtimeService.stop();
    }
  }

  void _selectTab(int index) {
    if (index == _selectedIndex) return;
    HapticFeedback.selectionClick();
    setState(() {
      _selectedIndex = index;
      _loadedTabs.add(index);
    });
  }

  @override
  Widget build(BuildContext context) {
    final dark = context.isDarkTheme;
    final bottomPad = MediaQuery.paddingOf(context).bottom;
    final items = [
      (
        Icons.home_outlined,
        Icons.home_rounded,
        AppSettings.text(context, 'Trang chủ', 'Home'),
      ),
      (
        Icons.receipt_long_outlined,
        Icons.receipt_long_rounded,
        AppSettings.text(context, 'Đơn hàng', 'Orders'),
      ),
      (
        Icons.person_outline_rounded,
        Icons.person_rounded,
        AppSettings.text(context, 'Tài khoản', 'Account'),
      ),
    ];

    return Scaffold(
      extendBody: true,
      body: IndexedStack(
        index: _selectedIndex,
        children: [
          _loadedTabs.contains(0)
              ? HomePage(
                  isVisible: _selectedIndex == 0,
                  onOpenOrders: () => _selectTab(1),
                )
              : const SizedBox.shrink(),
          _loadedTabs.contains(1)
              ? ActiveOrdersPage(isVisible: _selectedIndex == 1)
              : const SizedBox.shrink(),
          _loadedTabs.contains(2)
              ? const AccountPage()
              : const SizedBox.shrink(),
        ],
      ),
      bottomNavigationBar: Padding(
        padding: EdgeInsets.fromLTRB(24, 0, 24, bottomPad + 10),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(24),
          child: BackdropFilter(
            filter: ImageFilter.blur(sigmaX: 20, sigmaY: 20),
            child: Container(
              height: 58,
              padding: const EdgeInsets.all(5),
              decoration: BoxDecoration(
                color: dark
                    ? const Color(0xFF0F172A).withValues(alpha: 0.90)
                    : Colors.white.withValues(alpha: 0.92),
                borderRadius: BorderRadius.circular(24),
                border: Border.all(
                  color: dark
                      ? Colors.white.withValues(alpha: 0.12)
                      : AppColors.line,
                ),
                boxShadow: [
                  BoxShadow(
                    color: darkBlue.withValues(alpha: dark ? 0.45 : 0.10),
                    blurRadius: 22,
                    offset: const Offset(0, 8),
                  ),
                ],
              ),
              child: LayoutBuilder(
                builder: (context, constraints) {
                  final slotWidth = constraints.maxWidth / items.length;
                  return Stack(
                    children: [
                      AnimatedPositioned(
                        duration: WashCareTokens.normal,
                        curve: WashCareTokens.easeOut,
                        left: _selectedIndex * slotWidth,
                        top: 0,
                        bottom: 0,
                        width: slotWidth,
                        child: Container(
                          decoration: BoxDecoration(
                            color: dark ? primaryBlue : darkBlue,
                            borderRadius: BorderRadius.circular(19),
                          ),
                        ),
                      ),
                      Row(
                        children: List.generate(items.length, (i) {
                          final active = _selectedIndex == i;
                          final item = items[i];
                          return Expanded(
                            child: GestureDetector(
                              behavior: HitTestBehavior.opaque,
                              onTap: () => _selectTab(i),
                              child: Center(
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Icon(
                                      active ? item.$2 : item.$1,
                                      size: 20,
                                      color: active
                                          ? Colors.white
                                          : context.mutedColor,
                                    ),
                                    const SizedBox(width: 6),
                                    Flexible(
                                      child: Text(
                                        item.$3,
                                        overflow: TextOverflow.ellipsis,
                                        style: TextStyle(
                                          color: active
                                              ? Colors.white
                                              : context.mutedColor,
                                          fontWeight: active
                                              ? FontWeight.w700
                                              : FontWeight.w600,
                                          fontSize: 12,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          );
                        }),
                      ),
                    ],
                  );
                },
              ),
            ),
          ),
        ),
      ),
    );
  }
}
