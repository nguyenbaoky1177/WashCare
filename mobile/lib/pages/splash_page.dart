import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../core/app_colors.dart';
import '../widgets/washcare_illustrations.dart';
import '../widgets/washcare_ui.dart';

/// Màn hình mở đầu có logo động (máy giặt xoay nước + vòng sáng lan tỏa + thanh tải mượt)
/// trước khi chuyển vào Đăng nhập / Đăng ký hoặc Trang chủ.
class SplashPage extends StatefulWidget {
  const SplashPage({
    super.key,
    required this.onComplete,
    this.duration = const Duration(milliseconds: 2100),
  });

  final VoidCallback onComplete;
  final Duration duration;

  @override
  State<SplashPage> createState() => _SplashPageState();
}

class _SplashPageState extends State<SplashPage> with TickerProviderStateMixin {
  late final AnimationController _introCtrl;
  late final AnimationController _pulseCtrl;
  late final Animation<double> _logoScale;
  late final Animation<double> _logoFade;
  late final Animation<Offset> _textSlide;
  late final Animation<double> _textFade;
  late final Animation<double> _progress;
  Timer? _doneTimer;

  @override
  void initState() {
    super.initState();
    _introCtrl = AnimationController(vsync: this, duration: widget.duration);
    _pulseCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1600),
    )..repeat();

    _logoScale = Tween<double>(begin: 0.72, end: 1.0).animate(
      CurvedAnimation(
        parent: _introCtrl,
        curve: const Interval(0.0, 0.42, curve: Curves.easeOutBack),
      ),
    );
    _logoFade = Tween<double>(begin: 0.0, end: 1.0).animate(
      CurvedAnimation(
        parent: _introCtrl,
        curve: const Interval(0.0, 0.30, curve: Curves.easeOut),
      ),
    );
    _textSlide = Tween<Offset>(
      begin: const Offset(0, 0.25),
      end: Offset.zero,
    ).animate(
      CurvedAnimation(
        parent: _introCtrl,
        curve: const Interval(0.18, 0.56, curve: Curves.easeOutCubic),
      ),
    );
    _textFade = Tween<double>(begin: 0.0, end: 1.0).animate(
      CurvedAnimation(
        parent: _introCtrl,
        curve: const Interval(0.18, 0.52, curve: Curves.easeOut),
      ),
    );
    _progress = Tween<double>(begin: 0.04, end: 1.0).animate(
      CurvedAnimation(
        parent: _introCtrl,
        curve: const Interval(0.12, 0.96, curve: Curves.easeInOutCubic),
      ),
    );

    _introCtrl.forward();
    _doneTimer = Timer(
      widget.duration + const Duration(milliseconds: 120),
      () {
        if (mounted) widget.onComplete();
      },
    );
  }

  @override
  void dispose() {
    _doneTimer?.cancel();
    _introCtrl.dispose();
    _pulseCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light,
      child: Scaffold(
        body: Container(
          width: double.infinity,
          height: double.infinity,
          decoration: const BoxDecoration(gradient: heroGradient),
          child: Stack(
            children: [
              const Positioned.fill(child: WashCareBubblesBackdrop()),
              SafeArea(
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 32,
                    vertical: 28,
                  ),
                  child: Column(
                    children: [
                      const Spacer(flex: 3),

                      // Logo động: vòng sáng lan tỏa + máy giặt WashCare xoay nước 60fps
                      FadeTransition(
                        opacity: _logoFade,
                        child: ScaleTransition(
                          scale: _logoScale,
                          child: SizedBox(
                            width: 196,
                            height: 196,
                            child: Stack(
                              alignment: Alignment.center,
                              children: [
                                AnimatedBuilder(
                                  animation: _pulseCtrl,
                                  builder: (context, _) {
                                    final v = _pulseCtrl.value;
                                    final size = 132 + v * 62;
                                    final alpha = (1.0 - v) * 0.28;
                                    return Container(
                                      width: size,
                                      height: size,
                                      decoration: BoxDecoration(
                                        shape: BoxShape.circle,
                                        border: Border.all(
                                          color: const Color(
                                            0xFF7DD3FC,
                                          ).withValues(alpha: alpha),
                                          width: 2.2,
                                        ),
                                        color: const Color(
                                          0xFF06B6D4,
                                        ).withValues(alpha: alpha * 0.25),
                                      ),
                                    );
                                  },
                                ),
                                Container(
                                  width: 146,
                                  height: 146,
                                  decoration: BoxDecoration(
                                    shape: BoxShape.circle,
                                    color: Colors.white.withValues(alpha: 0.08),
                                    border: Border.all(
                                      color: Colors.white.withValues(
                                        alpha: 0.16,
                                      ),
                                    ),
                                  ),
                                ),
                                const WashCareAnimatedWasher(size: 136),
                              ],
                            ),
                          ),
                        ),
                      ),

                      const SizedBox(height: 22),

                      // Thương hiệu & slogan trượt nhẹ lên
                      FadeTransition(
                        opacity: _textFade,
                        child: SlideTransition(
                          position: _textSlide,
                          child: Column(
                            children: [
                              const Row(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  WashCareBrandMark(size: 38),
                                  SizedBox(width: 10),
                                  Text(
                                    'WashCare',
                                    style: TextStyle(
                                      fontSize: 30,
                                      fontWeight: FontWeight.w800,
                                      color: Colors.white,
                                      letterSpacing: -0.6,
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 10),
                              Text(
                                'Đồ sạch thơm · Giao tận cửa nhà',
                                textAlign: TextAlign.center,
                                style: TextStyle(
                                  fontSize: 14.5,
                                  fontWeight: FontWeight.w500,
                                  color: Colors.white.withValues(alpha: 0.82),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),

                      const Spacer(flex: 3),

                      // Thanh tiến trình tải mượt ở chân màn hình
                      AnimatedBuilder(
                        animation: _progress,
                        builder: (context, _) {
                          final pct = _progress.value;
                          return Column(
                            children: [
                              ConstrainedBox(
                                constraints: const BoxConstraints(
                                  maxWidth: 220,
                                ),
                                child: ClipRRect(
                                  borderRadius: BorderRadius.circular(99),
                                  child: Container(
                                    height: 6,
                                    color: Colors.white.withValues(alpha: 0.16),
                                    alignment: Alignment.centerLeft,
                                    child: FractionallySizedBox(
                                      widthFactor: pct.clamp(0.0, 1.0),
                                      child: Container(
                                        decoration: const BoxDecoration(
                                          gradient: LinearGradient(
                                            colors: [
                                              Color(0xFF7DD3FC),
                                              Color(0xFF5EEAD4),
                                            ],
                                          ),
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                              const SizedBox(height: 12),
                              Text(
                                pct < 0.88
                                    ? 'Đang khởi động WashCare...'
                                    : 'Sẵn sàng phục vụ!',
                                style: TextStyle(
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.w500,
                                  color: Colors.white.withValues(alpha: 0.72),
                                ),
                              ),
                            ],
                          );
                        },
                      ),

                      const SizedBox(height: 12),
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
}
