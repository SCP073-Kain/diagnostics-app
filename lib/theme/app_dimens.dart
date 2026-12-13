import 'package:material_ui/material_ui.dart';

class AppDimens {
  const AppDimens._();

  static const double controlHeight = 44;
  static const double controlRadius = 22;
  static const EdgeInsets controlPadding = EdgeInsets.symmetric(horizontal: 12);
  static const double controlFontSize = 14;
  static const FontWeight controlFontWeight = FontWeight.w600;
  static const double iconSize = 18;
  static const double buttonGap = 8;

  static const double segmentedHeight = controlHeight;
  static const double segmentedRadius = controlRadius;
  static const double segmentedGap = 2;
  static const double segmentedPadding = 4;
  static const double segmentedFontSize = 13;
  static const double selectedBorderWidth = 1.75;
  static const double selectionGlowBlur = 12;
  static const double answerIconSize = 15;
  static const double pressedScale = 0.96;
  static const Duration pressDuration = Duration(milliseconds: 110);
  static const Duration releaseDuration = Duration(milliseconds: 320);
  static const Duration collapseDuration = Duration(milliseconds: 500);
  static const Duration collapseFadeDuration = Duration(milliseconds: 260);
  static const Duration rotationDuration = Duration(milliseconds: 250);
  static const Duration entranceStagger = Duration(milliseconds: 55);
  static const Duration entranceMaxDelay = Duration(milliseconds: 240);

  static const double headerActionSize = 44;
  static const double headerActionRadius = 16;

  static const double sidebarItemWidth = 92;
  static const double sidebarItemHeight = 68;
  static const double sidebarItemRadius = 18;
  static const EdgeInsets sidebarItemMargin = EdgeInsets.symmetric(
    horizontal: 6,
    vertical: 3,
  );
  static const double sidebarLabelFontSize = 11;

  static const double bottomBarSurfaceHeight = 72;
  static const double bottomBarHorizontalInset = 12;
  static const double bottomBarVerticalInset = 8;
  static const double bottomBarRadius = 28;
  static const double bottomNavItemHeight = 60;
  static const double bottomNavItemRadius = 18;
  static const double bottomNavIconSize = 20;
  static const double bottomNavLabelFontSize = 11;
  static const double bottomNavIconLabelGap = 3;
}
