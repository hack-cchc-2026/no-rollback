import 'package:material_ui/material_ui.dart';

abstract final class AppSpacing {
  static const double xs = 4;
  static const double sm = 8;
  static const double md = 12;
  static const double cardPadding = 16;
  static const double pageMargin = 20;
  static const double lg = 24;
  static const double xl = 32;
  static const double touchTarget = 48;

  /// Space a scrollable tab screen leaves at its end. The shell extends the
  /// body behind the translucent bottom bar, so the bar's real height (system
  /// navigation bar and large fonts included) arrives as bottom padding.
  static double bottomBarSpace(BuildContext context) =>
      MediaQuery.paddingOf(context).bottom + lg;
}

abstract final class AppRadius {
  static const double sm = 8;
  static const double button = 12;
  static const double card = 16;
  static const double lg = 20;
}
