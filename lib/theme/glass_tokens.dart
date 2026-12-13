import 'package:liquid_glass_widgets/liquid_glass_widgets.dart';
import 'package:material_ui/material_ui.dart';

import 'liquid_glass_theme.dart';

/// One row of the per-mode table: everything that makes a mode look different.
class GlassStyle {
  const GlassStyle({
    this.shader = false,
    this.blurSigma = 0,
    this.fillOpacity = 1,
    this.thickness = 0,
    this.refraction = 1,
    this.chromatic = 0,
    this.light = 0,
    this.rimOpacity = 1,
    this.sheen = false,
  });

  /// Whether the package's refractive shader glass is drawn.
  final bool shader;

  /// Backdrop blur radius; 0 leaves the backdrop unsampled.
  final double blurSigma;

  /// Alpha of the theme fill painted over the backdrop.
  final double fillOpacity;

  /// Shader lens depth, refractive index, chromatic aberration and specular
  /// intensity. Ignored unless [shader] is true.
  final double thickness;
  final double refraction;
  final double chromatic;
  final double light;

  /// Alpha multiplier of the hairline rim.
  final double rimOpacity;

  /// Whether the top-left highlight is painted.
  final bool sheen;
}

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

  /// Hairline rim on glass surfaces.
  static const double rimWidth = 1;

  // ── Per-mode table ───────────────────────────────────────────────────────
  /// The single source of truth for how a mode looks.
  ///
  /// Every glass surface resolves its parameters here, so the bar, pills,
  /// sidebar and dialogs can never drift apart. Geometry is deliberately not
  /// part of the table: switching modes never reflows the layout.
  static const GlassStyle fullStyle = GlassStyle(
    shader: true,
    blurSigma: 10,
    fillOpacity: 0.18,
    thickness: 34,
    refraction: 1.35,
    chromatic: 0.06,
    light: 0.9,
    sheen: true,
  );

  /// Light blur and highlight without the refractive shader.
  static const GlassStyle simplifiedStyle = GlassStyle(
    blurSigma: 6,
    fillOpacity: 0.45,
    rimOpacity: 0.9,
    sheen: true,
  );

  /// Strong blur under a dense translucent fill, no highlight.
  static const GlassStyle frostedStyle = GlassStyle(
    blurSigma: 16,
    fillOpacity: 0.82,
    rimOpacity: 0.8,
  );

  /// Plain theme panel: no blur, no glass.
  static const GlassStyle offStyle = GlassStyle();

  static GlassStyle styleOf(LiquidGlassMode mode) => switch (mode) {
    LiquidGlassMode.full => fullStyle,
    LiquidGlassMode.simplified => simplifiedStyle,
    LiquidGlassMode.frosted => frostedStyle,
    LiquidGlassMode.off => offStyle,
  };

  /// Shader parameters of [style], shared by the container and button glass.
  static LiquidGlassSettings shaderSettings(GlassStyle style) =>
      LiquidGlassSettings(
        thickness: style.thickness,
        blur: style.blurSigma,
        refractiveIndex: style.refraction,
        chromaticAberration: style.chromatic,
        lightIntensity: style.light,
      );

  // ── Per-mode colour helpers ──────────────────────────────────────────────
  /// Translucent fill painted over the blurred backdrop.
  static Color fill(ColorScheme scheme, Brightness brightness, GlassStyle style) =>
      (brightness == Brightness.dark
              ? scheme.surfaceContainerHigh
              : scheme.surfaceContainerLowest)
          .withValues(alpha: style.fillOpacity);

  /// Top-to-bottom sheen that keeps glass surfaces from looking flat.
  static LinearGradient frostedSheen(Brightness brightness) => LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: brightness == Brightness.dark
        ? const [Color(0x1FFFFFFF), Color(0x08FFFFFF)]
        : const [Color(0x8CFFFFFF), Color(0x1FFFFFFF)],
  );

  /// Rim colour for a glass surface, scaled by [GlassStyle.rimOpacity].
  static Color rim(Brightness brightness, GlassStyle style) => Color.fromRGBO(
    255,
    255,
    255,
    (brightness == Brightness.dark ? 0.20 : 0.70) * style.rimOpacity,
  );

  // ── Off mode (opaque surfaces, no glass) ─────────────────────────────────
  /// Resting fill of an opaque surface. Contrast against the page background
  /// keeps controls readable without any glass effect.
  static Color offFill(ColorScheme scheme, Brightness brightness) =>
      brightness == Brightness.dark
      ? scheme.surfaceContainerHigh
      : scheme.surfaceContainerLow;

  /// Fill of an opaque surface while it is pressed: one step up the surface
  /// ramp, mirroring the ink feedback of Material buttons.
  static Color offFillPressed(ColorScheme scheme, Brightness brightness) =>
      brightness == Brightness.dark
      ? scheme.surfaceContainerHighest
      : scheme.surfaceContainerHigh;

  /// Resting outline of an opaque surface.
  ///
  /// `outlineVariant` sits below the required 3:1 contrast against the fill,
  /// so the `off` mode draws the theme's [ColorScheme.outline] — the same
  /// token Material outlined buttons use.
  static Color offOutline(ColorScheme scheme, {bool disabled = false}) =>
      disabled ? scheme.outline.withValues(alpha: 0.38) : scheme.outline;

  /// Static decoration of an opaque (`off`) surface: fill, outline and
  /// radius in one place, so every control in this mode matches.
  static BoxDecoration offDecoration(
    ColorScheme scheme,
    Brightness brightness,
    double radius, {
    bool selected = false,
    bool disabled = false,
  }) => BoxDecoration(
    color: selected ? scheme.secondaryContainer : offFill(scheme, brightness),
    borderRadius: BorderRadius.circular(radius),
    border: Border.all(
      color: selected ? scheme.primary : offOutline(scheme, disabled: disabled),
    ),
  );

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
