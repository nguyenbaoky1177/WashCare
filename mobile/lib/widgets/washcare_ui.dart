import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../core/app_colors.dart';
import '../core/design_tokens.dart';

/// Signature WashCare droplet brand mark matching the Web Topbar & Footer.
class WashCareBrandMark extends StatelessWidget {
  const WashCareBrandMark({super.key, this.size = 38});

  final double size;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        gradient: brandGradient,
        borderRadius: BorderRadius.circular(size * 0.31),
        boxShadow: [
          BoxShadow(
            color: primaryBlue.withValues(alpha: 0.28),
            blurRadius: 12,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Icon(
        Icons.water_drop_rounded,
        color: Colors.white,
        size: size * 0.56,
      ),
    );
  }
}

/// Subtle translucent laundry-bubble accents for dark navy hero headers.
/// Automatically pauses animation when the device requests reduced motion.
class WashCareBubblesBackdrop extends StatefulWidget {
  const WashCareBubblesBackdrop({super.key});

  @override
  State<WashCareBubblesBackdrop> createState() =>
      _WashCareBubblesBackdropState();
}

class _WashCareBubblesBackdropState extends State<WashCareBubblesBackdrop>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl;

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 7),
    )..repeat(reverse: true);
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final reduce = MediaQuery.disableAnimationsOf(context);
    return AnimatedBuilder(
      animation: _ctrl,
      builder: (context, _) {
        final t = reduce ? 0.5 : _ctrl.value;
        final dy = math.sin(t * math.pi) * 8;
        return IgnorePointer(
          child: Stack(
            children: [
              Positioned(
                right: -24,
                top: -28 + dy,
                child: _bubble(124, aquaAccent.withValues(alpha: 0.14)),
              ),
              Positioned(
                right: 48,
                bottom: -24 - dy * 0.7,
                child: _bubble(72, primaryBlue.withValues(alpha: 0.22)),
              ),
              Positioned(
                left: -22,
                bottom: -18 + dy * 0.5,
                child: _bubble(64, Colors.white.withValues(alpha: 0.06)),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _bubble(double size, Color color) => Container(
    width: size,
    height: size,
    decoration: BoxDecoration(
      shape: BoxShape.circle,
      color: color,
      border: Border.all(color: Colors.white.withValues(alpha: 0.08)),
    ),
  );
}

/// Smooth staggered fade + slide entrance that respects device reduced-motion.
class WashCareFadeSlide extends StatefulWidget {
  const WashCareFadeSlide({
    super.key,
    required this.child,
    this.delayMs = 0,
    this.offsetY = 14,
  });

  final Widget child;
  final int delayMs;
  final double offsetY;

  @override
  State<WashCareFadeSlide> createState() => _WashCareFadeSlideState();
}

class _WashCareFadeSlideState extends State<WashCareFadeSlide> {
  bool _visible = false;

  @override
  void initState() {
    super.initState();
    if (widget.delayMs == 0) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) setState(() => _visible = true);
      });
    } else {
      Future<void>.delayed(Duration(milliseconds: widget.delayMs), () {
        if (mounted) setState(() => _visible = true);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    if (MediaQuery.disableAnimationsOf(context)) return widget.child;
    return AnimatedOpacity(
      opacity: _visible ? 1 : 0,
      duration: WashCareTokens.normal,
      curve: WashCareTokens.easeOut,
      child: AnimatedSlide(
        offset: _visible ? Offset.zero : Offset(0, widget.offsetY / 100),
        duration: WashCareTokens.normal,
        curve: WashCareTokens.easeOut,
        child: widget.child,
      ),
    );
  }
}

/// Subtle spring scale press feedback + light haptic click.
class WashCareScaleTap extends StatefulWidget {
  const WashCareScaleTap({
    super.key,
    required this.child,
    this.onTap,
    this.haptic = true,
  });

  final Widget child;
  final VoidCallback? onTap;
  final bool haptic;

  @override
  State<WashCareScaleTap> createState() => _WashCareScaleTapState();
}

class _WashCareScaleTapState extends State<WashCareScaleTap> {
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    final reduce = MediaQuery.disableAnimationsOf(context);
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTapDown: widget.onTap == null
          ? null
          : (_) => setState(() => _pressed = true),
      onTapUp: widget.onTap == null
          ? null
          : (_) {
              setState(() => _pressed = false);
              if (widget.haptic) HapticFeedback.selectionClick();
              widget.onTap?.call();
            },
      onTapCancel: () => setState(() => _pressed = false),
      child: AnimatedScale(
        scale: (_pressed && !reduce) ? 0.97 : 1.0,
        duration: WashCareTokens.fast,
        curve: WashCareTokens.easeOut,
        child: widget.child,
      ),
    );
  }
}

/// Smooth shimmer skeleton placeholder for loading states.
class WashCareShimmer extends StatefulWidget {
  const WashCareShimmer({
    super.key,
    this.width = double.infinity,
    this.height = 18,
    this.radius = WashCareTokens.rMd,
  });

  final double width;
  final double height;
  final double radius;

  @override
  State<WashCareShimmer> createState() => _WashCareShimmerState();
}

class _WashCareShimmerState extends State<WashCareShimmer>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl;

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1200),
    )..repeat();
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final dark = context.isDarkTheme;
    final base = dark ? const Color(0xFF1E293B) : const Color(0xFFE7EEF8);
    final hi = dark ? const Color(0xFF334155) : const Color(0xFFF5F8FD);
    if (MediaQuery.disableAnimationsOf(context)) {
      return Container(
        width: widget.width,
        height: widget.height,
        decoration: BoxDecoration(
          color: base,
          borderRadius: BorderRadius.circular(widget.radius),
        ),
      );
    }
    return AnimatedBuilder(
      animation: _ctrl,
      builder: (context, _) {
        final v = _ctrl.value * 2 - 1;
        return Container(
          width: widget.width,
          height: widget.height,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(widget.radius),
            gradient: LinearGradient(
              begin: Alignment(v - 1, 0),
              end: Alignment(v + 1, 0),
              colors: [base, hi, base],
            ),
          ),
        );
      },
    );
  }
}

/// Reusable shimmer skeleton list for cards (Orders, Services, Notifications).
class WashCareSkeletonList extends StatelessWidget {
  const WashCareSkeletonList({super.key, this.count = 4, this.cardHeight = 96});

  final int count;
  final double cardHeight;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: List.generate(
        count,
        (i) => Container(
          margin: const EdgeInsets.only(bottom: 12),
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: context.cardSurface,
            borderRadius: BorderRadius.circular(WashCareTokens.rLg),
            border: Border.all(color: context.cardOutline),
          ),
          child: Row(
            children: [
              WashCareShimmer(
                width: cardHeight - 24,
                height: cardHeight - 24,
                radius: WashCareTokens.rMd,
              ),
              const SizedBox(width: 12),
              const Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    WashCareShimmer(width: 140, height: 15, radius: 6),
                    SizedBox(height: 8),
                    WashCareShimmer(height: 12, radius: 6),
                    SizedBox(height: 8),
                    WashCareShimmer(width: 90, height: 14, radius: 6),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Unified Empty / Error / Offline state card matching Web's `.empty` component.
class WashCareStateView extends StatelessWidget {
  const WashCareStateView({
    super.key,
    required this.icon,
    required this.title,
    required this.message,
    this.actionLabel,
    this.onAction,
    this.isError = false,
  });

  final IconData icon;
  final String title;
  final String message;
  final String? actionLabel;
  final VoidCallback? onAction;
  final bool isError;

  @override
  Widget build(BuildContext context) {
    final tint = isError ? const Color(0xFFDC2626) : primaryBlue;
    final bg = isError ? const Color(0xFFFEE2E2) : context.accentSurface;
    return Center(
      child: Container(
        margin: const EdgeInsets.all(20),
        padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 28),
        decoration: BoxDecoration(
          color: context.cardSurface,
          borderRadius: BorderRadius.circular(WashCareTokens.rLg),
          border: Border.all(color: context.cardOutline),
          boxShadow: WashCareTokens.cardShadow(context.isDarkTheme),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 58,
              height: 58,
              decoration: BoxDecoration(
                color: bg,
                borderRadius: BorderRadius.circular(18),
              ),
              child: Icon(icon, color: tint, size: 28),
            ),
            const SizedBox(height: 14),
            Text(
              title,
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 16.5,
                fontWeight: FontWeight.w800,
                color: context.headingColor,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              message,
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 13.5,
                height: 1.45,
                color: context.mutedColor,
              ),
            ),
            if (actionLabel != null && onAction != null) ...[
              const SizedBox(height: 16),
              FilledButton(onPressed: onAction, child: Text(actionLabel!)),
            ],
          ],
        ),
      ),
    );
  }
}

/// Network image with instant shimmer loading, smooth fade-in, and guaranteed fallback
/// so no card ever displays a blank grey/white box.
class WashCareNetworkImage extends StatelessWidget {
  const WashCareNetworkImage({
    super.key,
    required this.url,
    required this.fallback,
    this.headers,
    this.fit = BoxFit.cover,
  });

  final String? url;
  final Widget fallback;
  final Map<String, String>? headers;
  final BoxFit fit;

  @override
  Widget build(BuildContext context) {
    final clean = url?.trim() ?? '';
    if (clean.isEmpty || clean.toLowerCase().endsWith('.svg')) {
      return fallback;
    }
    return Image.network(
      clean,
      headers: headers,
      fit: fit,
      frameBuilder: (context, child, frame, wasSynchronouslyLoaded) {
        if (wasSynchronouslyLoaded) return child;
        return Stack(
          fit: StackFit.expand,
          children: [
            fallback,
            AnimatedOpacity(
              opacity: frame == null ? 0 : 1,
              duration: WashCareTokens.normal,
              curve: Curves.easeOut,
              child: child,
            ),
          ],
        );
      },
      errorBuilder: (_, _, _) => fallback,
    );
  }
}

/// Smooth native-feeling fade + subtle vertical slide route transition.
Route<T> washCareRoute<T>(Widget page) {
  return PageRouteBuilder<T>(
    pageBuilder: (_, _, _) => page,
    transitionDuration: WashCareTokens.normal,
    reverseTransitionDuration: WashCareTokens.fast,
    transitionsBuilder: (context, animation, _, child) {
      if (MediaQuery.disableAnimationsOf(context)) return child;
      final curved = CurvedAnimation(
        parent: animation,
        curve: WashCareTokens.easeOut,
      );
      return FadeTransition(
        opacity: curved,
        child: SlideTransition(
          position: Tween<Offset>(
            begin: const Offset(0, 0.03),
            end: Offset.zero,
          ).animate(curved),
          child: child,
        ),
      );
    },
  );
}

/// Nền dưới thanh trạng thái cho các màn cuộn tràn viền: nội dung cuộn lên không chồng vào giờ / pin.
/// [color] nên trùng màu phần đầu trang để lúc chưa cuộn không thấy khác biệt.
class StatusBarScrim extends StatelessWidget {
  const StatusBarScrim({super.key, required this.child, this.color});

  final Widget child;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    return Stack(
      children: [
        Positioned.fill(child: child),
        Positioned(
          top: 0,
          left: 0,
          right: 0,
          height: MediaQuery.paddingOf(context).top,
          child: IgnorePointer(
            child: ColoredBox(color: color ?? context.cardSurface),
          ),
        ),
      ],
    );
  }
}

/// Huỷ controller của hộp thoại/bottom sheet sau khi hiệu ứng đóng chạy xong.
/// `await showDialog(...)` trả về ngay khi pop, nhưng ô nhập vẫn còn trên cây
/// widget thêm vài khung hình; huỷ ngay lúc đó làm app lỗi (đã gặp trên emulator).
void disposeAfterClose(List<ChangeNotifier> controllers) {
  Future<void>.delayed(const Duration(seconds: 1), () {
    for (final c in controllers) {
      c.dispose();
    }
  });
}
