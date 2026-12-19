import 'package:material_ui/material_ui.dart';
import 'package:obravision_mobile/core/theme/app_dimens.dart';
import 'package:obravision_mobile/core/theme/app_typography.dart';
import 'package:obravision_mobile/core/theme/obra_colors.dart';

abstract final class AppTheme {
  static const Color safetyYellow = Color(0xFFEABF45);
  static const Color graphiteBlack = Color(0xFF14181C);

  static final ColorScheme _darkScheme = const ColorScheme.dark(
    primary: safetyYellow,
    onPrimary: graphiteBlack,
    surface: graphiteBlack,
    onSurface: Color(0xFFF4F5F7),
    onSurfaceVariant: Color(0xFF94A3B8),
    surfaceContainer: Color(0xFF232A31),
    surfaceContainerHigh: Color(0xFF2D353D),
    outline: Color(0xFF374151),
    outlineVariant: Color(0xFF2D353D),
    error: Color(0xFFEF4444),
    onError: graphiteBlack,
  );

  static final ColorScheme _lightScheme = const ColorScheme.light(
    primary: safetyYellow,
    onPrimary: graphiteBlack,
    surface: Color(0xFFF4F5F7),
    onSurface: graphiteBlack,
    onSurfaceVariant: Color(0xFF43474C),
    surfaceContainer: Color(0xFFFFFFFF),
    surfaceContainerHigh: Color(0xFFEEF1F6),
    outline: Color(0xFFC3C7CC),
    outlineVariant: Color(0xFFE0E3E8),
    error: Color(0xFFEF4444),
    onError: graphiteBlack,
  );

  static ThemeData get dark => _build(_darkScheme, ObraColors.dark);
  static ThemeData get light => _build(_lightScheme, ObraColors.light);

  static ThemeData _build(ColorScheme scheme, ObraColors colors) {
    return ThemeData(
      useMaterial3: true,
      colorScheme: scheme,
      scaffoldBackgroundColor: scheme.surface,
      textTheme: buildTextTheme(scheme.onSurface, scheme.onSurfaceVariant),
      extensions: [colors],
      dividerColor: scheme.outline,
      cardTheme: CardThemeData(
        color: scheme.surfaceContainer,
        elevation: 0,
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadius.card),
          side: BorderSide(color: scheme.outline),
        ),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: colors.surfaceElevated,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadius.lg),
          side: BorderSide(color: scheme.outline),
        ),
        titleTextStyle: buildTextTheme(
          scheme.onSurface,
          scheme.onSurfaceVariant,
        ).titleMedium,
        contentTextStyle: buildTextTheme(
          scheme.onSurface,
          scheme.onSurfaceVariant,
        ).bodyMedium?.copyWith(color: scheme.onSurfaceVariant),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          minimumSize: const Size(0, AppSpacing.touchTarget),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(AppRadius.button),
          ),
        ),
      ),
    );
  }
}
