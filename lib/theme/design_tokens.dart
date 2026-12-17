import 'package:material_ui/material_ui.dart';

import '../ui/motion/motion.dart';
import 'app_accessibility.dart';

/// One ready accent palette: a stable storage [id] and the single [seed]
/// colour both the light and dark schemes derive from.
class AccentPalette {
  const AccentPalette(this.id, this.seed);

  /// Stable storage identifier (not a display string).
  final String id;

  /// Seed colour for `ColorScheme.fromSeed` in both brightnesses.
  final Color seed;
}


/// Design tokens for the whole app.
///
/// Every component reads its colours, type, spacing, radii, strokes, shadows,
/// glass materials and motion from here. Hard-coded values in widgets are not
/// allowed: add a token instead.
///
/// The system borrows from Apple HIG (touch targets, hierarchy, motion feel)
/// and Material 3 (semantic colour roles, state layers, elevation), while
/// staying a single, recognisably native-to-this-app style.
class AppTokens {
  const AppTokens._();

  // ── Spacing: 4 pt base grid ──────────────────────────────────────────────
  static const double space1 = 4;
  static const double space2 = 8;
  static const double space3 = 12;
  static const double space4 = 16;
  static const double space5 = 20;
  static const double space6 = 24;
  static const double space8 = 32;
  static const double space10 = 40;

  // ── Touch targets ────────────────────────────────────────────────────────
  /// iOS HIG minimum.
  static const double minTouchTargetIos = 44;

  /// Material minimum.
  static const double minTouchTargetAndroid = 48;

  /// Size used by every tappable control in this app (satisfies both).
  static const double touchTarget = 48;

  /// Minimum gap between two independent tap targets.
  static const double touchTargetGap = 8;

  // ── Radii ────────────────────────────────────────────────────────────────
  static const double radiusXs = 8;
  static const double radiusSm = 12;
  static const double radiusMd = 16;
  static const double radiusLg = 20;
  static const double radiusXl = 28;
  static const double radiusCapsule = 999;

  // ── Strokes ──────────────────────────────────────────────────────────────
  static const double strokeHairline = 0.75;
  static const double strokeThin = 1;
  static const double strokeMedium = 1.5;
  static const double strokeThick = 2;

  // ── Icons ────────────────────────────────────────────────────────────────
  static const double iconSm = 16;
  static const double iconMd = 18;
  static const double iconLg = 20;
  static const double iconXl = 24;

  // ── Typography ───────────────────────────────────────────────────────────
  /// Base scale. Sizes are logical pixels at textScaleFactor 1; Flutter scales
  /// them automatically with Dynamic Type / font scale.
  static const double fontCaption = 11;
  static const double fontLabel = 12;
  static const double fontBodySm = 13;
  static const double fontBody = 14;
  static const double fontBodyLg = 15;
  static const double fontTitle = 18;
  static const double fontHeadline = 22;
  static const double fontDisplay = 28;

  static const FontWeight weightRegular = FontWeight.w400;
  static const FontWeight weightMedium = FontWeight.w500;
  static const FontWeight weightSemibold = FontWeight.w600;
  static const FontWeight weightBold = FontWeight.w700;

  static const double lineHeightTight = 1.2;
  static const double lineHeightNormal = 1.35;
  static const double lineHeightRelaxed = 1.5;

  /// Text theme derived from the tokens, used by [ThemeData].
  static TextTheme textTheme(ColorScheme scheme) => TextTheme(
    displaySmall: TextStyle(
      fontSize: fontDisplay,
      fontWeight: weightBold,
      height: lineHeightTight,
      // Large headings track tighter (canon: negative letter spacing).
      letterSpacing: -0.5,
      color: scheme.onSurface,
    ),
    headlineSmall: TextStyle(
      fontSize: fontHeadline,
      fontWeight: weightSemibold,
      height: lineHeightTight,
      letterSpacing: -0.4,
      color: scheme.onSurface,
    ),
    titleLarge: TextStyle(
      fontSize: fontTitle,
      fontWeight: weightSemibold,
      height: lineHeightNormal,
      color: scheme.onSurface,
    ),
    titleMedium: TextStyle(
      fontSize: fontBodyLg,
      fontWeight: weightSemibold,
      height: lineHeightNormal,
      color: scheme.onSurface,
    ),
    bodyLarge: TextStyle(
      fontSize: fontBody,
      fontWeight: weightRegular,
      height: lineHeightNormal,
      color: scheme.onSurface,
    ),
    bodyMedium: TextStyle(
      fontSize: fontBodySm,
      fontWeight: weightRegular,
      height: lineHeightNormal,
      color: scheme.onSurfaceVariant,
    ),
    bodySmall: TextStyle(
      fontSize: fontLabel,
      fontWeight: weightRegular,
      height: lineHeightNormal,
      color: scheme.onSurfaceVariant,
    ),
    labelLarge: TextStyle(
      fontSize: fontBody,
      fontWeight: weightSemibold,
      height: lineHeightTight,
      color: scheme.onSurface,
    ),
    labelMedium: TextStyle(
      fontSize: fontLabel,
      fontWeight: weightMedium,
      height: lineHeightTight,
      color: scheme.onSurfaceVariant,
    ),
    labelSmall: TextStyle(
      fontSize: fontCaption,
      fontWeight: weightMedium,
      height: lineHeightTight,
      color: scheme.onSurfaceVariant,
    ),
  );

  // ── Semantic colours ─────────────────────────────────────────────────────
  /// Text/icon colour that reaches at least 4.5:1 on [background].
  static Color onColor(Color background) => background.computeLuminance() > 0.45
      ? const Color(0xff1c1c1e)
      : const Color(0xffffffff);

  /// Danger colour for destructive actions, contrast-safe on surfaces.
  static Color danger(Brightness brightness) => brightness == Brightness.dark
      ? const Color(0xffffb4ab)
      : const Color(0xffb3261e);

  /// Container behind a danger action (icon or label).
  static Color dangerContainer(Brightness brightness) =>
      brightness == Brightness.dark
      ? const Color(0x4d8c1d18)
      : const Color(0x1fb3261e);

  static Color warning(Brightness brightness) => brightness == Brightness.dark
      ? const Color(0xffffc266)
      : const Color(0xff8a4b08);

  static Color success(Brightness brightness) => brightness == Brightness.dark
      ? const Color(0xff86efac)
      : const Color(0xff166534);

  // ── Accent palettes («Кастомизация» → «Цвета») ───────────────────────────

  /// Storage id of the default palette.
  static const String defaultAccentId = 'default';

  /// Ready accent palettes built from one seed colour each: light and dark
  /// [ColorScheme]s derive from the same seed via `ColorScheme.fromSeed`.
  ///
  /// The first entry is the app default; its seed MUST stay identical to
  /// `LiquidGlassTheme.seedColor` so that the default setting reproduces the
  /// pre-customization look bit for bit (guarded by a test).
  static const List<AccentPalette> accents = [
    AccentPalette('default', Color(0xff2563eb)),
    AccentPalette('violet', Color(0xff6750a4)),
    AccentPalette('green', Color(0xff2e7d32)),
    AccentPalette('teal', Color(0xff00695c)),
    AccentPalette('orange', Color(0xffbf360c)),
    AccentPalette('red', Color(0xffb3261e)),
    AccentPalette('pink', Color(0xff984061)),
    AccentPalette('cyan', Color(0xff006978)),
  ];

  /// The seed of the stored accent id; an unknown id falls back to the
  /// default palette (an upgrade never resets a valid choice this way).
  static Color accentSeed(String id) => accents
      .firstWhere((palette) => palette.id == id, orElse: () => accents.first)
      .seed;

  /// Display name key of the stored accent id (see the localization layer).
  static AccentPalette accentById(String id) => accents.firstWhere(
    (palette) => palette.id == id,
    orElse: () => accents.first,
  );

  // Glass materials live in lib/theme/glass_tokens.dart (GlassTokens) — the
  // single source for the frosted/sheen/rim values the surfaces actually
  // render.

  /// Elevation shadow for overlays (dialogs, sheets, menus).
  static List<BoxShadow> shadowOverlay(Brightness brightness) => [
    BoxShadow(
      color: brightness == Brightness.dark
          ? const Color(0x99000000)
          : const Color(0x330D1B36),
      blurRadius: space8,
      offset: const Offset(0, space3),
    ),
  ];

  /// Scrim behind modal overlays.
  ///
  /// Kept light enough that selected elements under a dialog stay readable
  /// (≥3:1) — the dialogs themselves carry a dense fill, so the scrim does
  /// not need to do the contrast work.
  static Color scrim(Brightness brightness) => brightness == Brightness.dark
      ? const Color(0x59000000)
      : const Color(0x33000000);

  // ── Motion ───────────────────────────────────────────────────────────────
  // Canonical values live in lib/ui/motion/motion.dart; these aliases keep
  // the existing call sites stable.
  /// Response to a touch: press, highlight (≤120 ms).
  static const Duration motionInstant = MotionDurations.instant;

  /// Fast transition: small state changes, chips (150–200 ms).
  static const Duration motionFast = MotionDurations.fast;

  /// Standard transition: tabs, overlays, panels (200–300 ms).
  static const Duration motionNormal = MotionDurations.normal;

  /// Large transition: screens, sheets (300–350 ms).
  static const Duration motionSlow = MotionDurations.slow;

  /// How long the undo toast stays on screen.
  static const Duration undoWindow = MotionDurations.undoWindow;

  /// Enter easing: decelerate, never linear.
  static const Curve easeEnter = MotionCurves.enter;

  /// Exit easing.
  static const Curve easeExit = MotionCurves.exit;

  /// For elements that move between two resting positions.
  static const Curve easeMove = MotionCurves.move;

  /// Emphasised easing for large surfaces.
  static const Curve easeEmphasised = MotionCurves.emphasised;

  /// Spring for the tab indicator: follows the finger, then settles.
  static const SpringDescription springIndicator = Motion.indicator;

  /// Softer spring for sheets and dialogs.
  static const SpringDescription springOverlay = Motion.overlay;

  /// Reduce-motion fallback duration.
  static const Duration motionReduced = MotionDurations.reduced;

  /// Picks a duration that respects reduce-motion: the system flag or the
  /// in-app "reduce motion" setting.
  static Duration duration(BuildContext context, Duration value) =>
      MediaQuery.disableAnimationsOf(context) ||
          AppAccessibility.reduceMotionOf(context)
      ? motionReduced
      : value;

  /// Picks a curve that respects reduce-motion.
  static Curve curve(BuildContext context, Curve value) =>
      MediaQuery.disableAnimationsOf(context) ||
          AppAccessibility.reduceMotionOf(context)
      ? MotionCurves.reduced
      : value;
}
