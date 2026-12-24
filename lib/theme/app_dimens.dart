import 'package:material_ui/material_ui.dart';

import 'design_tokens.dart';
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
  // Intake screen spacing scale ("lean layout": sections are separated by
  // space, not lines). All values sit on the 4 pt grid of AppTokens.
  /// Gap between a field caption and the field itself.
  static const double labelFieldGap = AppTokens.space2;

  /// Vertical rhythm between two question rows.
  static const double questionGap = AppTokens.space4;

  /// Gap between two major sections of a screen.
  static const double sectionGap = AppTokens.space6;

  /// Height of the primary full-width action ("Сохранить в журнал"):
  /// the standard control height plus one grid step.
  static const double primaryActionHeight = controlHeight + AppTokens.space2;

  /// Height (and stroke width) of the thin rounded progress line.
  static const double progressLineHeight = AppTokens.space1;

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
  // Answer choices («лаконично»): press scale of a choice and the vertical
  // breathing room of a stacked full-width row. Press timing stays in Motion.
  static const double answerPressScale = 0.96;
  static const double answerRowVerticalPadding = 10;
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

  // ── Device screen layout («Устройство») ──────────────────────────────────
  /// ≥: the summary panel rides on the right of the device cards («Информация»
  /// pane); below it the summary is a compact strip above the cards.
  static const double deviceSummaryBreakpoint = 900;

  /// ≥: the «Информация» pane and a fixed right rail (summary + «Прошивка»)
  /// share the width; below it the screen is one column:
  /// summary → details → firmware.
  static const double deviceRailBreakpoint = 900;

  /// ≥: the right rail takes its wide width ([deviceRailWidth]); between
  /// [deviceRailBreakpoint] and this value it uses [deviceRailNarrowWidth].
  static const double deviceWideRailBreakpoint = 1280;

  /// Right rail width on medium windows (900–1280).
  static const double deviceRailNarrowWidth = 320;

  /// ≥: a device card lays its groups («Общее / Батарея / Память и сеть»)
  /// in one row instead of stacking them vertically.
  static const double deviceGroupsRowBreakpoint = 1500;

  /// Minimum main-column width for the three groups of a card to share one
  /// row (three readable ~232 dp columns). Used by [DeviceInfoCards] with
  /// the fixed right rail already subtracted.
  static const double deviceGroupsRowMinWidth = 940;

  /// Width of the summary panel column riding right of the cards.
  static const double deviceSummaryPanelWidth = 320;

  /// Width of the right-hand rail holding the summary and «Прошивка».
  static const double deviceRailWidth = 380;

  /// Diameter of the battery-health ring in the summary card; the compact
  /// strip uses [deviceBatteryRingCompactSize].
  static const double deviceBatteryRingSize = 96;
  static const double deviceBatteryRingCompactSize = 64;

  // ── App shell navigation ────────────────────────────────────────────────
  /// Below this width the phone portrait shell shows the bottom navigation
  /// bar (five labelled destinations).
  static const double shellPhoneBreakpoint = 600;

  /// At/above this width the desktop shell shows the permanent sidebar
  /// (expanded, or collapsed to the icon rail by the hamburger). Between
  /// [shellPhoneBreakpoint] and this value the shell shows the compact,
  /// scrollable icon rail with tooltips (phone landscape, narrow desktop).
  /// 1000 keeps the widest phones (≈960 dp in landscape) on the rail.
  static const double shellDesktopBreakpoint = 1000;

  // ── Floating header capsule (narrow layout) ──────────────────────────────
  /// Height of the floating «Диагностика» header capsule. The wide sidebar
  /// layout keeps the regular app bar.
  static const double headerCapsuleHeight = 64;

  /// Horizontal inset of the header capsule from the screen edges.
  static const double headerCapsuleHorizontalInset = AppTokens.space3;

  /// Gap between the system top inset and the header capsule.
  static const double headerCapsuleTopGap = AppTokens.space2;

  /// Accumulated user-scroll delta (px) before the header capsule hides or
  /// reveals; smaller deltas never start the reveal spring, so scroll
  /// jitter cannot make the header flicker.
  static const double headerHideThreshold = 10;

  static const double sidebarItemWidth = 92;
  static const double sidebarItemHeight = 68;
  static const double sidebarRailItemWidth = 56;
  static const double sidebarRailItemHeight = 56;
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

  // ── Side drawer (narrow layout) ──────────────────────────────────────────
  /// Width of the sliding navigation drawer. Wide layouts keep the
  /// permanent [GlassSidebar] instead.
  static const double drawerWidth = 296;

  /// Height of a drawer destination row.
  static const double drawerItemHeight = 52;

  /// Gap between the round hamburger bubble and the title capsule in the
  /// floating header.
  static const double headerHamburgerGap = buttonGap;

  /// Diameter of the round hamburger bubble: the height of the title
  /// capsule, per the navigation spec.
  static const double headerHamburgerSize = headerCapsuleHeight;
}
