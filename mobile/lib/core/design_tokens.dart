import 'package:flutter/material.dart';

import 'app_colors.dart';

/// Centralized spacing, radii, shadows, durations & motion curves
/// aligned with the WashCare Web Design System (`frontend/src/style.css`).
abstract final class WashCareTokens {
  // Spacing scale
  static const double s4 = 4;
  static const double s8 = 8;
  static const double s12 = 12;
  static const double s16 = 16;
  static const double s20 = 20;
  static const double s24 = 24;
  static const double s32 = 32;

  // Border radii
  static const double rSm = 10;
  static const double rMd = 14;
  static const double rLg = 18; // Web --r: 18px
  static const double rXl = 22;
  static const double rPill = 999;

  // Motion durations & curves (matching Web --ease: cubic-bezier(.22, .8, .24, 1))
  static const Duration fast = Duration(milliseconds: 160);
  static const Duration normal = Duration(milliseconds: 280);
  static const Duration slow = Duration(milliseconds: 420);
  static const Curve easeOut = Cubic(0.22, 0.8, 0.24, 1.0);

  // Soft layered shadows matching Web --shadow-sm / --shadow-brand
  static List<BoxShadow> cardShadow(bool dark) => dark
      ? const []
      : [
          BoxShadow(
            color: darkBlue.withValues(alpha: 0.045),
            blurRadius: 14,
            offset: const Offset(0, 4),
          ),
        ];

  static List<BoxShadow> brandShadow = [
    BoxShadow(
      color: primaryBlue.withValues(alpha: 0.26),
      blurRadius: 20,
      offset: const Offset(0, 8),
    ),
  ];

  static List<BoxShadow> heroShadow = [
    BoxShadow(
      color: nightBlue.withValues(alpha: 0.26),
      blurRadius: 24,
      offset: const Offset(0, 12),
    ),
  ];
}
