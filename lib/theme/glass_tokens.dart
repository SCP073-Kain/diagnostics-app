import 'dart:math' as math;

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
    this.panelFillOpacity,
    this.panelBlurSigma,
    this.indicatorTintOpacity = 0.30,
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

  /// Fill alpha for large panels (dialogs, sheets, the sidebar, the bottom
  /// bar): text sits directly on this fill, so panels are denser than small
  /// controls. Falls back to [fillOpacity] when unset.
  final double? panelFillOpacity;

  /// Backdrop blur radius for panels. Falls back to [blurSigma] when unset.
  final double? panelBlurSigma;

  /// Fill alpha of a panel surface built from this style.
  double panelFillOpacityOf() => panelFillOpacity ?? fillOpacity;

  /// Blur radius of a panel surface built from this style.
  double panelBlurSigmaOf() => panelBlurSigma ?? blurSigma;

  /// Alpha of the primary tint on the active tab indicator. The opaque `off`
  /// pill needs slightly less tint than the glass modes to keep its label at
  /// the same contrast.
  final double indicatorTintOpacity;

  /// Fill alpha of a selected item's accent tint — the drawer's active row
  /// and the collapsed bottom-bar bubble highlight share it, so the bubble
  /// settles exactly into the menu's selected look with no copied constant.
  static const double selectedTintOpacity = 0.82;

  /// Dense variant for the "reduce transparency" accessibility setting: the
  /// fills thicken so text keeps its contrast over the backdrop, while the
  /// blur and the shader parameters stay untouched.
  GlassStyle densified() {
    double densify(double opacity) =>
        opacity >= 1 ? opacity : 1 - (1 - opacity) / 2;
    return GlassStyle(
      shader: shader,
      blurSigma: blurSigma,
      fillOpacity: densify(fillOpacity),
      thickness: thickness,
      refraction: refraction,
      chromatic: chromatic,
      light: light,
      rimOpacity: rimOpacity,
      sheen: sheen,
      panelFillOpacity: panelFillOpacity == null
          ? null
          : densify(panelFillOpacity!),
      panelBlurSigma: panelBlurSigma,
      indicatorTintOpacity: indicatorTintOpacity,
    );
  }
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
  static const double barTabPadding = 2;

  /// Active indicator inset inside the bar.
  static const double barIndicatorInset = 6;

  /// Bottom-bar drag handle: a capsule that tells the panel can be pulled
  /// down into a compact pill or pulled back up. The hit area is taller than
  /// the visible capsule so it stays easy to grab without enlarging the bar.
  static const double barHandleWidth = 36;
  static const double barHandleHeight = 4;
  static const double barHandleHitHeight = 24;
  static const double barHandleTop = 10;

  /// Compact pill the mobile bottom bar folds into after a downward pull.
  /// It stays inside the bar's reserved [barHeight] slot, so collapsing never
  /// moves the content behind it.
  static const double barFoldedHeight = 30;
  static const double barFoldedWidth = 88;

  /// Vertical space the bar reserves, including its outer padding.
  static const double barTotalHeight = barHeight + barVerticalPadding * 2;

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
    // Panels: text sits on the fill, so the base is dense and the blur is
    // stronger, while the lens keeps its refraction and specular rim.
    panelFillOpacity: 0.62,
    panelBlurSigma: 18,
  );

  /// Light blur and highlight without the refractive shader.
  static const GlassStyle simplifiedStyle = GlassStyle(
    blurSigma: 6,
    fillOpacity: 0.45,
    rimOpacity: 0.9,
    sheen: true,
    panelFillOpacity: 0.74,
    panelBlurSigma: 14,
  );

  /// Strong blur under a dense translucent fill, no highlight.
  static const GlassStyle frostedStyle = GlassStyle(
    blurSigma: 16,
    fillOpacity: 0.82,
    rimOpacity: 0.8,
    panelFillOpacity: 0.9,
    panelBlurSigma: 24,
  );

  /// Plain theme panel: no blur, no glass.
  static const GlassStyle offStyle = GlassStyle(indicatorTintOpacity: 0.28);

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
  static Color fill(
    ColorScheme scheme,
    Brightness brightness,
    GlassStyle style, {
    bool panel = false,
  }) {
    var opacity = panel ? style.panelFillOpacityOf() : style.fillOpacity;
    // Dark panels with text (dialogs, sheets, the sidebar, the bottom bar)
    // must not let a translucent backdrop bleed through as a dirty sheen:
    // the blur stays, but the fill is floored to a dense 0.92 so the panel
    // reads as the opaque dark surface while keeping its glass rim.
    if (brightness == Brightness.dark && panel) {
      opacity = math.max(opacity, 0.92);
    }
    return (brightness == Brightness.dark
            ? scheme.surfaceContainerHigh
            : scheme.surfaceContainerLowest)
        .withValues(alpha: opacity);
  }

  /// Opaque fallback fill of a large panel that renders without blur (`off`):
  /// dialogs, sheets and the sidebar contain text, so in dark mode they use
  /// the theme's fully opaque surface instead of a translucent container.
  /// Light theme keeps the plain opaque [offFill].
  static Color panelFallbackFill(ColorScheme scheme, Brightness brightness) =>
      brightness == Brightness.dark
      ? scheme.surface
      : offFill(scheme, brightness);

  /// Top-to-bottom sheen that keeps glass surfaces from looking flat.
  ///
  /// Soft enough that a saturated selected tint under it stays saturated —
  /// the earlier 0x8C white washed the selected sidebar pill out.
  static LinearGradient frostedSheen(Brightness brightness) => LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: brightness == Brightness.dark
        ? const [Color(0x14FFFFFF), Color(0x05FFFFFF)]
        : const [Color(0x4DFFFFFF), Color(0x14FFFFFF)],
  );

  /// Rim colour for a glass surface, scaled by [GlassStyle.rimOpacity].
  ///
  /// The hairline must read as a boundary (≥3:1 against the panel fill), so
  /// the light theme uses a dark graphite line — a white line on a light
  /// panel measured 1.4:1 — while the dark theme raises the white line.
  static Color rim(Brightness brightness, GlassStyle style) =>
      brightness == Brightness.dark
      ? Color.fromRGBO(255, 255, 255, 0.55 * style.rimOpacity)
      : Color.fromRGBO(31, 31, 36, 0.60 * style.rimOpacity);

  /// Inner highlight drawn just inside the rim on light panels: the pair of
  /// the dark outer line and this bright inner line reads as glass edge.
  static Color rimInner(Brightness brightness, GlassStyle style) =>
      brightness == Brightness.dark
      ? Color.fromRGBO(255, 255, 255, 0.12 * style.rimOpacity)
      : Color.fromRGBO(255, 255, 255, 0.85 * style.rimOpacity);

  // ── Off mode (opaque surfaces, no glass) ─────────────────────────────────
  /// Resting fill of an opaque surface.
  ///
  /// Light theme draws plain [ColorScheme.surface]: most controls sit on
  /// cards, whose fill is `surfaceContainerLow` — a container fill here would
  /// blend into the card. Dark theme steps one container up for the same
  /// reason.
  static Color offFill(ColorScheme scheme, Brightness brightness) =>
      brightness == Brightness.dark
      ? scheme.surfaceContainerHigh
      : scheme.surface;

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
