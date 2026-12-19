import 'package:material_ui/material_ui.dart';

abstract final class AppFonts {
  static const String sans = 'Manrope';
  static const String mono = 'IBM Plex Mono';
}

/// Monospaced styles for timers and sensor metrics (tabular figures).
abstract final class ObraMono {
  static const _features = [FontFeature.tabularFigures()];

  static const TextStyle large = TextStyle(
    fontFamily: AppFonts.mono,
    fontSize: 20,
    fontWeight: FontWeight.w600,
    height: 26 / 20,
    fontFeatures: _features,
  );
  static const TextStyle medium = TextStyle(
    fontFamily: AppFonts.mono,
    fontSize: 14,
    fontWeight: FontWeight.w500,
    height: 20 / 14,
    fontFeatures: _features,
  );
  static const TextStyle small = TextStyle(
    fontFamily: AppFonts.mono,
    fontSize: 12,
    fontWeight: FontWeight.w500,
    height: 16 / 12,
    letterSpacing: 0.2,
    fontFeatures: _features,
  );
}

TextTheme buildTextTheme(Color color, Color variant) {
  TextStyle style(
    double size,
    FontWeight weight,
    double lineHeight, {
    double letterSpacing = 0,
    Color? c,
  }) {
    return TextStyle(
      fontFamily: AppFonts.sans,
      fontSize: size,
      fontWeight: weight,
      height: lineHeight / size,
      letterSpacing: letterSpacing,
      color: c ?? color,
    );
  }

  return TextTheme(
    headlineLarge: style(30, FontWeight.w700, 36, letterSpacing: -0.5),
    headlineMedium: style(24, FontWeight.w600, 30, letterSpacing: -0.25),
    titleMedium: style(18, FontWeight.w600, 24),
    bodyLarge: style(16, FontWeight.w400, 24),
    bodyMedium: style(14, FontWeight.w400, 20),
    labelLarge: style(14, FontWeight.w600, 20, letterSpacing: 0.1),
    labelMedium: style(13, FontWeight.w500, 18, letterSpacing: 0.2, c: variant),
    labelSmall: style(12, FontWeight.w500, 16, letterSpacing: 0.3, c: variant),
  );
}
