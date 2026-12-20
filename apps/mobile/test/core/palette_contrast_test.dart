import 'package:flutter/painting.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:obravision_mobile/core/theme/app_theme.dart';
import 'package:obravision_mobile/core/theme/obra_colors.dart';

double _ratio(Color a, Color b) {
  final l1 = a.computeLuminance();
  final l2 = b.computeLuminance();
  final hi = l1 > l2 ? l1 : l2;
  final lo = l1 > l2 ? l2 : l1;
  return (hi + 0.05) / (lo + 0.05);
}

Color _over(Color top, Color bottom) => Color.alphaBlend(top, bottom);

void main() {
  for (final (name, theme) in [
    ('dark', AppTheme.dark),
    ('light', AppTheme.light),
  ]) {
    group(name, () {
      final s = theme.colorScheme;
      final c = theme.extension<ObraColors>()!;
      final pairs = <String, (Color, Color)>{
        'onSurface/surface': (s.onSurface, s.surface),
        'onSurface/surfaceContainer': (s.onSurface, s.surfaceContainer),
        'onSurfaceVariant/surface': (s.onSurfaceVariant, s.surface),
        'onSurfaceVariant/surfaceContainer': (
          s.onSurfaceVariant,
          s.surfaceContainer,
        ),
        'primary/surface': (s.primary, s.surface),
        'primary/surfaceContainer': (s.primary, s.surfaceContainer),
        'onPrimary/primary': (s.onPrimary, s.primary),
        'error/surface': (s.error, s.surface),
        for (final (tone, base, on) in [
          ('safe', c.safe, c.onSafe),
          ('warning', c.warning, c.onWarning),
          ('danger', c.danger, c.onDanger),
          ('info', c.info, c.onInfo),
        ]) ...{
          '$tone text/tinted chip': (
            base,
            _over(base.withValues(alpha: 0.15), s.surfaceContainer),
          ),
          '$tone filled chip': (on, base),
        },
      };
      pairs.forEach((label, pair) {
        test('$label >= 4.5:1', () {
          expect(
            _ratio(pair.$1, pair.$2),
            greaterThanOrEqualTo(4.5),
            reason: '$label is ${_ratio(pair.$1, pair.$2).toStringAsFixed(2)}',
          );
        });
      });
    });
  }
}
