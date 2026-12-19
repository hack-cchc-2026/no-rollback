import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:obravision_mobile/core/theme/app_theme.dart';
import 'package:obravision_mobile/core/theme/obra_colors.dart';

void main() {
  test('dark theme follows the design system palette', () {
    final theme = AppTheme.dark;
    expect(theme.colorScheme.primary, const Color(0xFFEABF45));
    expect(theme.colorScheme.surface, const Color(0xFF14181C));
    expect(theme.colorScheme.surfaceContainer, const Color(0xFF232A31));
    expect(theme.colorScheme.onSurface, const Color(0xFFF4F5F7));
    expect(theme.colorScheme.outline, const Color(0xFF374151));
    final colors = theme.extension<ObraColors>()!;
    expect(colors.safe, const Color(0xFF22C55E));
    expect(colors.warning, const Color(0xFFF59E0B));
    expect(colors.danger, const Color(0xFFFA8C8C));
    expect(colors.info, const Color(0xFF7DB8FF));
  });

  test('light theme uses a darker gold so the accent is readable as text', () {
    final theme = AppTheme.light;
    expect(theme.colorScheme.primary, const Color(0xFF7A5900));
    expect(theme.colorScheme.surface, const Color(0xFFF4F5F7));
  });

  test('text theme uses the typography scale', () {
    final text = AppTheme.dark.textTheme;
    expect(text.headlineLarge?.fontSize, 30);
    expect(text.bodyMedium?.fontSize, 14);
    expect(text.labelSmall?.fontSize, 12);
  });
}
