import 'package:material_ui/material_ui.dart';

/// Shared geometry and material parameters for every glass surface.
///
/// All glass widgets resolve their look through these tokens, so switching the
/// glass mode never changes sizes, radii or spacing — only the surface
/// treatment. Reference design: commit 796dbaf.
class GlassTokens {
  const GlassTokens._();

  // ── Geometry (identical in every mode) ───────────────────────────────────
  /// Capsule radius for pills, chips and segmented indicators.
  static const double capsuleRadius = 999;

  /// Rounded-square radius for the icon buttons in the header.
  static const double iconButtonRadius = 16;
  static const double iconButtonSize = 44;

  /// Height of a segmented control and of a chip row.
  static const double segmentedHeight = 44;

  /// Floating bottom bar.
  ///
  /// These mirror `GlassTabBar.bottom` defaults exactly, so switching the
  /// glass mode never moves the content above the bar.
  static const double barHeight = 62;
  static const double barHorizontalPadding = 21;
  static const double barVerticalPadding = 20;
  static const double barRadius = capsuleRadius;

  /// Tab metrics, identical in every glass mode (reference: GlassTabBar).
  static const double barIconSize = 27.5;
  static const double barIconLabelSpacing = 2;
  static const double barLabelFontSize = 11;
  static const double barTabPadding = 4;

  /// Active indicator inset inside the bar.
  static const double barIndicatorInset = 6;

  /// Vertical space the bar reserves, including its outer padding.
  static const double barTotalHeight =
      barHeight + barVerticalPadding * 2;

  // ── Selection ────────────────────────────────────────────────────────────
  /// Rim drawn around the selected answer segment / active element.
  static const double selectedRimWidth = 1.75;

  // ── Frosted mode ─────────────────────────────────────────────────────────
  /// Blur radius of the frosted surface.
  ///
  /// Frosted has to read as "matte": a wide blur plus a dense backing, clearly
  /// different from the shader glass, which stays transparent and refracts the
  /// backdrop instead of flattening it.
  static const double frostedSigma = 16;

  /// Hairline rim on frosted surfaces.
  static const double frostedRimWidth = 1;

  // ── Per-mode colour helpers ──────────────────────────────────────────────
  /// Fill of a frosted surface: the theme surface, slightly translucent.
  ///
  /// Dense enough to hide the backdrop detail, so frosted never looks like the
  /// transparent shader glass.
  static Color frostedFill(ColorScheme scheme, Brightness brightness) =>
      (brightness == Brightness.dark
              ? scheme.surfaceContainerHigh
              : scheme.surfaceContainerLowest)
          .withValues(alpha: brightness == Brightness.dark ? 0.86 : 0.92);

  /// Top-to-bottom sheen that keeps frosted surfaces from looking flat.
  static LinearGradient frostedSheen(Brightness brightness) => LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: brightness == Brightness.dark
        ? const [Color(0x1FFFFFFF), Color(0x08FFFFFF)]
        : const [Color(0x8CFFFFFF), Color(0x1FFFFFFF)],
  );

  /// Rim colour for frosted surfaces.
  static Color frostedRim(Brightness brightness) =>
      brightness == Brightness.dark
      ? const Color(0x33FFFFFF)
      : const Color(0xB3FFFFFF);

  /// Soft drop shadow used by floating panels (bar, sheets).
  static List<BoxShadow> panelShadow(Brightness brightness) => [
    BoxShadow(
      color: brightness == Brightness.dark
          ? const Color(0x66000000)
          : const Color(0x1F0D1B36),
      blurRadius: 24,
      offset: const Offset(0, 8),
    ),
  ];
}
