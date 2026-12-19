import 'package:material_ui/material_ui.dart';

/// Colors of the design system that Material's ColorScheme does not cover.
@immutable
class ObraColors extends ThemeExtension<ObraColors> {
  const ObraColors({
    required this.safe,
    required this.onSafe,
    required this.warning,
    required this.onWarning,
    required this.danger,
    required this.onDanger,
    required this.info,
    required this.onInfo,
    required this.surfaceElevated,
    required this.glassFill,
    required this.glassBorder,
  });

  static const dark = ObraColors(
    safe: Color(0xFF22C55E),
    onSafe: Color(0xFF052E16),
    warning: Color(0xFFF59E0B),
    onWarning: Color(0xFF14181C),
    danger: Color(0xFFFA8C8C),
    onDanger: Color(0xFF14181C),
    info: Color(0xFF7DB8FF),
    onInfo: Color(0xFF14181C),
    surfaceElevated: Color(0xFF2D353D),
    glassFill: Color(0x99232A31),
    glassBorder: Color(0x1FF4F5F7),
  );

  /// Darker tones: these colors are also used as text on light surfaces.
  static const light = ObraColors(
    safe: Color(0xFF166534),
    onSafe: Color(0xFFFFFFFF),
    warning: Color(0xFF92400E),
    onWarning: Color(0xFFFFFFFF),
    danger: Color(0xFFB91C1C),
    onDanger: Color(0xFFFFFFFF),
    info: Color(0xFF1D4ED8),
    onInfo: Color(0xFFFFFFFF),
    surfaceElevated: Color(0xFFEEF1F6),
    glassFill: Color(0xB3FFFFFF),
    glassBorder: Color(0x1F14181C),
  );

  final Color safe;
  final Color onSafe;
  final Color warning;
  final Color onWarning;
  final Color danger;
  final Color onDanger;
  final Color info;
  final Color onInfo;
  final Color surfaceElevated;
  final Color glassFill;
  final Color glassBorder;

  @override
  ObraColors copyWith({
    Color? safe,
    Color? onSafe,
    Color? warning,
    Color? onWarning,
    Color? danger,
    Color? onDanger,
    Color? info,
    Color? onInfo,
    Color? surfaceElevated,
    Color? glassFill,
    Color? glassBorder,
  }) {
    return ObraColors(
      safe: safe ?? this.safe,
      onSafe: onSafe ?? this.onSafe,
      warning: warning ?? this.warning,
      onWarning: onWarning ?? this.onWarning,
      danger: danger ?? this.danger,
      onDanger: onDanger ?? this.onDanger,
      info: info ?? this.info,
      onInfo: onInfo ?? this.onInfo,
      surfaceElevated: surfaceElevated ?? this.surfaceElevated,
      glassFill: glassFill ?? this.glassFill,
      glassBorder: glassBorder ?? this.glassBorder,
    );
  }

  @override
  ObraColors lerp(ThemeExtension<ObraColors>? other, double t) {
    if (other is! ObraColors) return this;
    return ObraColors(
      safe: Color.lerp(safe, other.safe, t)!,
      onSafe: Color.lerp(onSafe, other.onSafe, t)!,
      warning: Color.lerp(warning, other.warning, t)!,
      onWarning: Color.lerp(onWarning, other.onWarning, t)!,
      danger: Color.lerp(danger, other.danger, t)!,
      onDanger: Color.lerp(onDanger, other.onDanger, t)!,
      info: Color.lerp(info, other.info, t)!,
      onInfo: Color.lerp(onInfo, other.onInfo, t)!,
      surfaceElevated: Color.lerp(surfaceElevated, other.surfaceElevated, t)!,
      glassFill: Color.lerp(glassFill, other.glassFill, t)!,
      glassBorder: Color.lerp(glassBorder, other.glassBorder, t)!,
    );
  }
}

extension ObraColorsContext on BuildContext {
  ObraColors get obraColors => Theme.of(this).extension<ObraColors>()!;
}
