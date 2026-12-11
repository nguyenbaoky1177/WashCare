import 'package:flutter/material.dart';

// WashCare Web Design System Tokens (style.css)
const Color primaryBlue = Color(0xFF1D5FE0); // --brand
const Color brandDark = Color(0xFF1749B3); // --brand-dark
const Color paleBlue = Color(0xFFEAF1FF); // --brand-soft
const Color darkBlue = Color(0xFF0B1A33); // --ink
const Color nightBlue = Color(0xFF07132B); // --night (Hero banner)
const Color aquaAccent = Color(0xFF06B6D4); // --aqua
const Color amberAccent = Color(0xFFFFB420); // --amber (Primary Hero CTA)
const Color amberInk = Color(0xFF241800);
const Color backgroundColor = Color(0xFFF5F7FC); // --bg

const LinearGradient brandGradient = LinearGradient(
  begin: Alignment.topLeft,
  end: Alignment.bottomRight,
  colors: [Color(0xFF1D5FE0), Color(0xFF0891D1), Color(0xFF06B6D4)],
);

const LinearGradient heroGradient = LinearGradient(
  begin: Alignment.topLeft,
  end: Alignment.bottomRight,
  colors: [Color(0xFF07132B), Color(0xFF0E2552), Color(0xFF0B3B6E)],
);

class AppColors {
  static const Color primary = primaryBlue;
  static const Color textPrimary = Color(0xFF25344D);
  static const Color muted = Color(0xFF5D6B82);
  static const Color line = Color(0xFFE5EAF3);
  static const Color pale = paleBlue;
  static const Color dark = darkBlue;
  static const Color night = nightBlue;
  static const Color aqua = aquaAccent;
  static const Color amber = amberAccent;
  static const Color background = backgroundColor;
}

extension WashCareColors on BuildContext {
  ColorScheme get _scheme => Theme.of(this).colorScheme;
  bool get isDarkTheme => _scheme.brightness == Brightness.dark;

  Color get pageSurface => isDarkTheme ? _scheme.surface : backgroundColor;
  Color get cardSurface => isDarkTheme ? _scheme.surfaceContainer : Colors.white;
  Color get insetSurface =>
      isDarkTheme ? _scheme.surfaceContainerHigh : const Color(0xFFF4F7FC);
  Color get cardOutline =>
      isDarkTheme ? _scheme.outlineVariant : AppColors.line;
  Color get headingColor => isDarkTheme ? _scheme.onSurface : darkBlue;
  Color get detailColor =>
      isDarkTheme ? _scheme.onSurface : AppColors.textPrimary;
  Color get mutedColor =>
      isDarkTheme ? _scheme.onSurfaceVariant : AppColors.muted;
  Color get accentColor => isDarkTheme ? _scheme.primary : primaryBlue;
  Color get accentSurface =>
      isDarkTheme ? _scheme.primaryContainer : paleBlue;
}
