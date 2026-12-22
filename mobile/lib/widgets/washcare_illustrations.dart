import '../core/format.dart';

import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../core/app_colors.dart';
import '../core/design_tokens.dart';
import '../core/settings_service.dart';
import '../models/order_model.dart';

/// 60fps custom-drawn 3D-style WashCare smart front-load washer illustration
/// with spinning aqua water swirl, specular glass highlight, and floating bubbles.
class WashCareAnimatedWasher extends StatefulWidget {
  const WashCareAnimatedWasher({super.key, this.size = 132});

  final double size;

  @override
  State<WashCareAnimatedWasher> createState() => _WashCareAnimatedWasherState();
}

class _WashCareAnimatedWasherState extends State<WashCareAnimatedWasher>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl;

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 4),
    )..repeat();
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final reduce = MediaQuery.disableAnimationsOf(context);
    return SizedBox(
      width: widget.size,
      height: widget.size,
      child: AnimatedBuilder(
        animation: _ctrl,
        builder: (context, _) => CustomPaint(
          painter: _WasherPainter(t: reduce ? 0.25 : _ctrl.value),
        ),
      ),
    );
  }
}

class _WasherPainter extends CustomPainter {
  const _WasherPainter({required this.t});
  final double t;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final floatY = math.sin(t * 2 * math.pi) * 3.5;

    // 1. Soft aqua radial glow behind machine
    final glowPaint = Paint()
      ..shader =
          RadialGradient(
            colors: [
              aquaAccent.withValues(alpha: 0.36),
              primaryBlue.withValues(alpha: 0.14),
              Colors.transparent,
            ],
          ).createShader(
            Rect.fromCircle(
              center: Offset(w * 0.52, h * 0.54),
              radius: w * 0.55,
            ),
          );
    canvas.drawCircle(Offset(w * 0.52, h * 0.54), w * 0.55, glowPaint);

    canvas.save();
    canvas.translate(0, floatY);

    // 2. Machine body (sleek matte white-to-ice-blue 3D body)
    final bodyRect = RRect.fromRectAndRadius(
      Rect.fromLTWH(w * 0.14, h * 0.14, w * 0.72, h * 0.78),
      Radius.circular(w * 0.14),
    );
    final bodyPaint = Paint()
      ..shader = const LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [Color(0xFFFFFFFF), Color(0xFFE6F0FF), Color(0xFFC8DCFA)],
      ).createShader(bodyRect.outerRect);
    canvas.drawShadow(
      Path()..addRRect(bodyRect),
      nightBlue.withValues(alpha: 0.45),
      14,
      true,
    );
    canvas.drawRRect(bodyRect, bodyPaint);

    // Subtle rim border
    canvas.drawRRect(
      bodyRect,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.4
        ..color = Colors.white.withValues(alpha: 0.85),
    );

    // 3. Top control panel strip
    final panelRect = RRect.fromRectAndCorners(
      Rect.fromLTWH(w * 0.14, h * 0.14, w * 0.72, h * 0.17),
      topLeft: Radius.circular(w * 0.14),
      topRight: Radius.circular(w * 0.14),
    );
    canvas.drawRRect(
      panelRect,
      Paint()..color = const Color(0xFF0E2552).withValues(alpha: 0.92),
    );

    // Control LEDs & dial
    canvas.drawCircle(
      Offset(w * 0.27, h * 0.225),
      w * 0.032,
      Paint()..color = aquaAccent,
    );
    canvas.drawCircle(
      Offset(w * 0.36, h * 0.225),
      w * 0.022,
      Paint()..color = amberAccent,
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(w * 0.55, h * 0.20, w * 0.22, h * 0.05),
        const Radius.circular(6),
      ),
      Paint()..color = Colors.white.withValues(alpha: 0.22),
    );

    // 4. Outer metallic chrome drum ring
    final center = Offset(w * 0.50, h * 0.58);
    final outerR = w * 0.255;
    final innerR = w * 0.20;
    canvas.drawCircle(
      center,
      outerR,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFF3B82F6), Color(0xFF1D5FE0), Color(0xFF06B6D4)],
        ).createShader(Rect.fromCircle(center: center, radius: outerR)),
    );

    // 5. Inner glowing aqua drum with animated water wave & bubbles
    canvas.save();
    canvas.clipPath(
      Path()..addOval(Rect.fromCircle(center: center, radius: innerR)),
    );
    canvas.drawCircle(
      center,
      innerR,
      Paint()
        ..shader = const RadialGradient(
          colors: [Color(0xFF0C4A6E), Color(0xFF07132B)],
        ).createShader(Rect.fromCircle(center: center, radius: innerR)),
    );

    // Animated water wave inside drum
    final wavePath = Path();
    final waveY = center.dy + innerR * 0.12;
    wavePath.moveTo(center.dx - innerR, center.dy + innerR);
    for (double x = -innerR; x <= innerR; x += 2) {
      final y =
          waveY +
          math.sin((x / innerR) * math.pi * 2 + t * 2 * math.pi) *
              (innerR * 0.18);
      wavePath.lineTo(center.dx + x, y);
    }
    wavePath.lineTo(center.dx + innerR, center.dy + innerR);
    wavePath.close();
    canvas.drawPath(
      wavePath,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            aquaAccent.withValues(alpha: 0.92),
            primaryBlue.withValues(alpha: 0.95),
          ],
        ).createShader(Rect.fromCircle(center: center, radius: innerR)),
    );

    // Orbiting foam bubbles inside drum
    for (int i = 0; i < 4; i++) {
      final angle = t * 2 * math.pi + (i * math.pi / 2);
      final bx = center.dx + math.cos(angle) * innerR * 0.45;
      final by = center.dy + math.sin(angle) * innerR * 0.42;
      canvas.drawCircle(
        Offset(bx, by),
        w * (i.isEven ? 0.038 : 0.025),
        Paint()..color = Colors.white.withValues(alpha: 0.72),
      );
    }

    // Specular curved glass highlight
    canvas.drawArc(
      Rect.fromCircle(center: center, radius: innerR * 0.82),
      -math.pi * 0.82,
      math.pi * 0.45,
      false,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3.2
        ..strokeCap = StrokeCap.round
        ..color = Colors.white.withValues(alpha: 0.55),
    );
    canvas.restore();

    canvas.restore();

    // 6. Floating translucent exterior soap bubbles
    final b1Y = h * 0.12 - math.sin(t * 2 * math.pi) * 5;
    final b2Y = h * 0.24 + math.cos(t * 2 * math.pi) * 4;
    _drawSoapBubble(canvas, Offset(w * 0.88, b1Y), w * 0.075);
    _drawSoapBubble(canvas, Offset(w * 0.10, b2Y), w * 0.055);
    _drawSoapBubble(canvas, Offset(w * 0.90, h * 0.78 - floatY), w * 0.045);
  }

  void _drawSoapBubble(Canvas canvas, Offset c, double r) {
    canvas.drawCircle(
      c,
      r,
      Paint()
        ..shader = RadialGradient(
          center: const Alignment(-0.35, -0.35),
          colors: [
            Colors.white.withValues(alpha: 0.85),
            aquaAccent.withValues(alpha: 0.28),
            primaryBlue.withValues(alpha: 0.12),
          ],
        ).createShader(Rect.fromCircle(center: c, radius: r)),
    );
    canvas.drawCircle(
      c,
      r,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1
        ..color = Colors.white.withValues(alpha: 0.5),
    );
  }

  @override
  bool shouldRepaint(covariant _WasherPainter oldDelegate) =>
      oldDelegate.t != t;
}

/// Holographic Apple-Wallet-style WashCare VIP Loyalty Card with animated metallic sheen
/// and visual milestone stamp bubbles.
class WashCareVipCard extends StatefulWidget {
  const WashCareVipCard({super.key, required this.loyalty});

  final LoyaltyModel loyalty;

  @override
  State<WashCareVipCard> createState() => _WashCareVipCardState();
}

class _WashCareVipCardState extends State<WashCareVipCard>
    with SingleTickerProviderStateMixin {
  late final AnimationController _sheen;

  @override
  void initState() {
    super.initState();
    _sheen = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 4),
    )..repeat();
  }

  @override
  void dispose() {
    _sheen.dispose();
    super.dispose();
  }

  String _money(double v) => formatVnd(v, unit: false);

  @override
  Widget build(BuildContext context) {
    final l = widget.loyalty;
    final totalStamps = l.everyOrders.clamp(1, 12);
    final filled = l.eligible ? totalStamps : l.progress.clamp(0, totalStamps);
    final reduce = MediaQuery.disableAnimationsOf(context);

    return ClipRRect(
      borderRadius: BorderRadius.circular(WashCareTokens.rXl),
      child: Stack(
        children: [
          Container(
            padding: const EdgeInsets.all(18),
            decoration: BoxDecoration(
              gradient: const LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [
                  Color(0xFF0A1936),
                  Color(0xFF15377A),
                  Color(0xFF0C4D7A),
                ],
              ),
              borderRadius: BorderRadius.circular(WashCareTokens.rXl),
              boxShadow: WashCareTokens.heroShadow,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Container(
                      width: 42,
                      height: 42,
                      decoration: BoxDecoration(
                        gradient: const LinearGradient(
                          colors: [Color(0xFFFFD166), Color(0xFFFFB420)],
                        ),
                        borderRadius: BorderRadius.circular(13),
                        boxShadow: [
                          BoxShadow(
                            color: amberAccent.withValues(alpha: 0.4),
                            blurRadius: 12,
                          ),
                        ],
                      ),
                      child: const Icon(
                        Icons.workspace_premium_rounded,
                        color: amberInk,
                        size: 24,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text(
                            'WASHCARE MEMBER',
                            style: TextStyle(
                              color: Color(0xFF7DD3FC),
                              fontSize: 10.5,
                              fontWeight: FontWeight.w800,
                              letterSpacing: 1.5,
                            ),
                          ),
                          Text(
                            l.eligible
                                ? 'Sẵn sàng giảm ${_money(l.discountAmount)}đ!'
                                : 'Ưu đãi giảm ${_money(l.discountAmount)}đ',
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 16,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ],
                      ),
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 5,
                      ),
                      decoration: BoxDecoration(
                        color: l.eligible
                            ? amberAccent
                            : Colors.white.withValues(alpha: 0.14),
                        borderRadius: BorderRadius.circular(999),
                      ),
                      child: Text(
                        '$filled/$totalStamps đơn',
                        style: TextStyle(
                          color: l.eligible ? amberInk : Colors.white,
                          fontWeight: FontWeight.w800,
                          fontSize: 12,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                // 10 visual milestone stamps
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: List.generate(totalStamps, (i) {
                    final done = i < filled;
                    final isNext = i == filled && !l.eligible;
                    return Expanded(
                      child: Container(
                        height: 24,
                        margin: const EdgeInsets.symmetric(horizontal: 2),
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          gradient: done
                              ? const LinearGradient(
                                  colors: [Color(0xFFFFD166), amberAccent],
                                )
                              : null,
                          color: done
                              ? null
                              : Colors.white.withValues(
                                  alpha: isNext ? 0.22 : 0.08,
                                ),
                          border: Border.all(
                            color: done
                                ? Colors.transparent
                                : (isNext
                                      ? const Color(0xFF7DD3FC)
                                      : Colors.white.withValues(alpha: 0.18)),
                            width: isNext ? 1.5 : 1,
                          ),
                        ),
                        child: Icon(
                          done
                              ? Icons.check_rounded
                              : (i == totalStamps - 1
                                    ? Icons.card_giftcard_rounded
                                    : Icons.water_drop_outlined),
                          size: 12,
                          color: done
                              ? amberInk
                              : Colors.white.withValues(
                                  alpha: isNext ? 0.95 : 0.45,
                                ),
                        ),
                      ),
                    );
                  }),
                ),
                const SizedBox(height: 12),
                Text(
                  l.eligible
                      ? 'Tự động trừ ${_money(l.discountAmount)}đ khi bạn đặt đơn tiếp theo.'
                      : 'Còn ${l.remaining} đơn hoàn thành nữa để mở khóa ưu đãi ${_money(l.discountAmount)}đ.',
                  style: TextStyle(
                    color: Colors.white.withValues(alpha: 0.78),
                    fontSize: 12,
                  ),
                ),
              ],
            ),
          ),
          // Subtle diagonal holographic light sheen
          if (!reduce)
            Positioned.fill(
              child: IgnorePointer(
                child: AnimatedBuilder(
                  animation: _sheen,
                  builder: (context, _) {
                    final x = _sheen.value * 3 - 1.5;
                    return Container(
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment(x - 0.4, -1),
                          end: Alignment(x + 0.4, 1),
                          colors: [
                            Colors.transparent,
                            Colors.white.withValues(alpha: 0.09),
                            Colors.transparent,
                          ],
                        ),
                      ),
                    );
                  },
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// Visual 7-stage horizontal progress indicator with glowing pulse on the active stage.
class WashCareMiniTimeline extends StatelessWidget {
  const WashCareMiniTimeline({super.key, required this.order});

  final OrderModel order;

  static const _icons = [
    Icons.schedule_rounded, // Pending
    Icons.inventory_2_outlined, // Received
    Icons.receipt_long_outlined, // Quoted
    Icons.local_laundry_service_outlined, // Washing
    Icons.check_circle_outline, // Done
    Icons.local_shipping_outlined, // Delivering
    Icons.task_alt_rounded, // Completed
  ];

  /// Bước hiện tại 0–6 theo trạng thái; -1 với đơn đã dừng (hủy, trả lại).
  static int stepOf(OrderModel order) => switch (order.status) {
    'pending' => 0,
    'received' || 'confirmed' => 1,
    'quoted' => 2,
    'washing' => 3,
    'done' => 4,
    'delivering' => 5,
    'completed' => 6,
    _ => -1,
  };

  @override
  Widget build(BuildContext context) {
    final step = stepOf(order);
    if (step < 0) return const SizedBox.shrink();
    return Row(
      children: List.generate(_icons.length * 2 - 1, (idx) {
        if (idx.isOdd) {
          final segIndex = idx ~/ 2;
          final filled = segIndex < step;
          return Expanded(
            child: AnimatedContainer(
              duration: WashCareTokens.normal,
              height: 3,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(99),
                color: filled ? primaryBlue : context.cardOutline,
              ),
            ),
          );
        }
        final stage = idx ~/ 2;
        final done = stage <= step;
        final isCurrent = stage == step;
        return AnimatedContainer(
          duration: WashCareTokens.normal,
          width: isCurrent ? 26 : 20,
          height: isCurrent ? 26 : 20,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            gradient: done ? brandGradient : null,
            color: done ? null : context.insetSurface,
            border: Border.all(
              color: isCurrent
                  ? aquaAccent
                  : (done ? Colors.transparent : context.cardOutline),
              width: isCurrent ? 2 : 1,
            ),
            boxShadow: isCurrent
                ? [
                    BoxShadow(
                      color: primaryBlue.withValues(alpha: 0.32),
                      blurRadius: 8,
                    ),
                  ]
                : null,
          ),
          child: Icon(
            _icons[stage],
            size: isCurrent ? 13 : 10.5,
            color: done ? Colors.white : context.mutedColor,
          ),
        );
      }),
    );
  }
}
