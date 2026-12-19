import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:obravision_mobile/core/theme/app_typography.dart';

// ignore: always_use_package_imports
import '../helpers/load_fonts.dart';

double _width(String family, FontWeight weight) {
  final painter = TextPainter(
    text: TextSpan(
      text: 'Inspección activa Torre Costanera',
      style: TextStyle(fontFamily: family, fontSize: 16, fontWeight: weight),
    ),
    textDirection: TextDirection.ltr,
  )..layout();
  return painter.width;
}

void main() {
  setUpAll(loadAppFonts);

  test('Manrope applies the requested weight from the variable font', () {
    final regular = _width(AppFonts.sans, FontWeight.w400);
    final bold = _width(AppFonts.sans, FontWeight.w700);
    expect(bold, greaterThan(regular));
  });

  test('IBM Plex Mono keeps fixed-width digits', () {
    double digits(String text) {
      final painter = TextPainter(
        text: TextSpan(text: text, style: ObraMono.medium),
        textDirection: TextDirection.ltr,
      )..layout();
      return painter.width;
    }

    expect(digits('00:14:32'), digits('88:88:88'));
  });
}
