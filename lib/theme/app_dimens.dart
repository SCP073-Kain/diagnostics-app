import 'package:material_ui/material_ui.dart';

import '../ui/motion/motion.dart';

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
  // Package pill label metrics, so the opaque capsule matches the glass
  // ones pixel for pixel (Cupertino nav title parity).
  static const double capsuleFontSize = 17;
  static const double capsuleLetterSpacing = -0.41;
  static const double selectedBorderWidth = 1.75;
  static const double selectionGlowBlur = 12;
  static const double answerIconSize = 15;
  // Press feedback follows the canon: scale 0.97 over ~100 ms; both values
  // are owned by Motion. Geometry stays here.
  static const double pressedScale = Motion.pressScale;
  // Motion timing lives in lib/ui/motion/motion.dart; geometry stays here.
  static const Duration pressDuration = Motion.pressDuration;
  static const Duration releaseDuration = MotionDurations.release;
  static const Duration collapseDuration = MotionDurations.collapse;
  static const Duration collapseFadeDuration = MotionDurations.collapseFade;
  static const Duration rotationDuration = MotionDurations.rotation;
  static const Duration entranceStagger = MotionDurations.stagger;
  static const Duration entranceMaxDelay = MotionDurations.entranceMaxDelay;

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
