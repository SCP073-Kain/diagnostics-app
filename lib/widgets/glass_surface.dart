import 'dart:ui' show ImageFilter;

import 'package:flutter/foundation.dart' show defaultTargetPlatform;

import 'package:liquid_glass_widgets/liquid_glass_widgets.dart' hide GlassStyle;
import 'package:material_ui/material_ui.dart';

import '../theme/app_dimens.dart';
import '../theme/app_accessibility.dart';
import '../theme/glass_tokens.dart';
import '../theme/liquid_glass_theme.dart';
import '../ui/motion/motion.dart';

/// Single entry point for every glass-looking surface.
///
/// Screens never branch on [LiquidGlassMode]; they build one of these widgets
/// and the resolver picks the implementation:
///
/// * `full` — the package's shader glass (`GlassButton`, `GlassContainer`,
///   `GlassSegmentedControl`, `GlassTabBar`), which brings refraction,
///   specular rim, LiquidStretch drag and the jelly indicator.
/// * `simplified` — a light [BackdropFilter] blur plus a sheen and a rim. No
///   shader, no deformation.
/// * `frosted` — a dense translucent fill over a strong [BackdropFilter]
///   blur. No sheen, no deformation.
/// * `off` — an opaque Material fill with a border.
///
/// Every parameter comes from [GlassTokens.styleOf], so the modes stay apart
/// on every surface. Geometry (height, radius, padding) is identical in all
/// modes, so switching modes never reflows the layout.
class GlassSurface extends StatelessWidget {
  const GlassSurface({
    required this.mode,
    required this.quality,
    required this.child,
    this.borderRadius = AppDimens.controlRadius,
    this.padding = EdgeInsets.zero,
    this.tintColor,
    this.clipBehavior = Clip.antiAlias,
    this.shadow = false,
    this.panel = false,
    this.disabled = false,
    this.borderOverride,
    this.oval = false,
    super.key,
  });

  final LiquidGlassMode mode;
  final GlassQuality quality;
  final Widget child;
  final double borderRadius;
  final EdgeInsetsGeometry padding;
  final Color? tintColor;
  final Clip clipBehavior;
  final bool shadow;

  /// Large panel surfaces (dialogs, sheets, sidebar, bottom bar): text sits
  /// directly on the fill, so panels use the denser panel fill and blur from
  /// [GlassStyle]. Small controls pass `false`.
  final bool panel;

  /// Renders the opaque `off` surface with muted fill and outline, matching
  /// disabled Material buttons.
  final bool disabled;

  /// Replaces the opaque surface outline (e.g. a primary rim on a selected
  /// control). Ignored by glass modes, which use [GlassTokens.rim].
  final Color? borderOverride;

  /// Renders the shader surface as a perfect oval — a circle once
  /// `width == height`. The blur and opaque modes already resolve
  /// `borderRadius = height / 2` as a circle, so only the shader lens needs
  /// the explicit shape.
  final bool oval;

  @override
  Widget build(BuildContext context) {
    final brightness = Theme.of(context).brightness;
    final scheme = Theme.of(context).colorScheme;
    final radius = BorderRadius.circular(borderRadius);
    final style = AppAccessibility.reduceTransparencyOf(context)
        ? GlassTokens.styleOf(mode).densified()
        : GlassTokens.styleOf(mode);
    final fill =
        tintColor ??
        (style.shader || style.blurSigma > 0
            ? GlassTokens.fill(scheme, brightness, style, panel: panel)
            : panel
            // A panel without blur (`off`) is a container for text: in dark
            // mode it sits on the fully opaque page surface so no translucent
            // backdrop can bleed through, keeping the theme's outline border.
            ? GlassTokens.panelFallbackFill(scheme, brightness)
            : GlassTokens.offFill(scheme, brightness));
    final settings = panel
        ? LiquidGlassSettings(
            thickness: style.thickness,
            blur: style.panelBlurSigmaOf(),
            refractiveIndex: style.refraction,
            chromaticAberration: style.chromatic,
            lightIntensity: style.light,
          )
        : GlassTokens.shaderSettings(style);

    if (style.shader) {
      // The package ignores `color` on glass surfaces, so a dense panel fill
      // or an explicit tint never reaches the shader body through it. Paint
      // the fill in-tree instead: above the glass face (which keeps the
      // backdrop blur, refraction and specular rim), below the content, so
      // the page behind a dialog stays a blurred texture while dialog text
      // and tinted indicators keep full contrast.
      final denseFill = (panel || tintColor != null) && fill.a > 0
          ? DecoratedBox(
              decoration: BoxDecoration(color: fill),
              child: child,
            )
          : child;
      return GlassContainer(
        padding: padding,
        shape: oval
            ? const LiquidOval()
            : LiquidRoundedSuperellipse(borderRadius: borderRadius),
        useOwnLayer: true,
        quality: quality,
        color: fill,
        settings: settings,
        clipBehavior: clipBehavior,
        allowElevation: shadow,
        child: denseFill,
      );
    }

    if (style.blurSigma > 0) {
      // The blur is clipped to the surface, so it never covers more pixels
      // than the element itself.
      return DecoratedBox(
        decoration: BoxDecoration(
          borderRadius: radius,
          boxShadow: shadow
              ? GlassTokens.panelShadow(brightness)
              : const <BoxShadow>[],
        ),
        child: ClipRRect(
          borderRadius: radius,
          child: BackdropFilter(
            filter: ImageFilter.blur(
              sigmaX: panel ? style.panelBlurSigmaOf() : style.blurSigma,
              sigmaY: panel ? style.panelBlurSigmaOf() : style.blurSigma,
            ),
            child: _RimmedFill(
              brightness: brightness,
              style: style,
              radius: radius,
              fill: fill,
              // The top-left sheen belongs to neutral glass; over a saturated
              // tint (selected pill, indicator) it washes the colour out.
              sheen: tintColor == null,
              child: Padding(padding: padding, child: child),
            ),
          ),
        ),
      );
    }

    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: radius,
        boxShadow: shadow
            ? GlassTokens.panelShadow(brightness)
            : const <BoxShadow>[],
      ),
      child: Material(
        color: fill,
        borderRadius: radius,
        clipBehavior: clipBehavior,
        child: DecoratedBox(
          decoration: BoxDecoration(
            borderRadius: radius,
            border: Border.all(
              color:
                  borderOverride ??
                  GlassTokens.offOutline(scheme, disabled: disabled),
            ),
          ),
          child: Padding(padding: padding, child: child),
        ),
      ),
    );
  }
}

/// The filled inner layer of a blurred glass surface with the composite rim:
/// a dark outer hairline (light theme) plus the bright inner highlight, so
/// the edge reads as a boundary on any backdrop.
class _RimmedFill extends StatelessWidget {
  const _RimmedFill({
    required this.brightness,
    required this.style,
    required this.radius,
    required this.fill,
    required this.sheen,
    required this.child,
  });

  final Brightness brightness;
  final GlassStyle style;
  final BorderRadius radius;
  final Color fill;

  /// Whether the neutral glass sheen is painted; suppressed over saturated
  /// tints so a selected pill keeps its colour.
  final bool sheen;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final rim = GlassTokens.rim(brightness, style);
    final inner = GlassTokens.rimInner(brightness, style);
    final outer = brightness == Brightness.light
        ? Border.all(color: inner, width: GlassTokens.rimWidth)
        : Border.all(color: rim, width: GlassTokens.rimWidth);
    return DecoratedBox(
      decoration: BoxDecoration(
        color: fill,
        borderRadius: radius,
        border: Border.fromBorderSide(
          BorderSide(color: rim, width: GlassTokens.rimWidth),
        ),
        gradient: sheen && style.sheen
            ? GlassTokens.frostedSheen(brightness)
            : null,
      ),
      child: DecoratedBox(
        decoration: BoxDecoration(borderRadius: radius, border: outer),
        child: child,
      ),
    );
  }
}

/// A tappable glass surface with the reference press behaviour.
///
/// `full` and `simplified` keep the package's LiquidStretch: the pill follows
/// the finger, stretches and snaps back with a spring. `frosted` and `off`
/// fall back to a light scale, because deformation needs the shader surface.
class GlassSurfaceButton extends StatefulWidget {
  const GlassSurfaceButton({
    required this.mode,
    required this.quality,
    required this.onPressed,
    required this.child,
    this.height = AppDimens.controlHeight,
    this.width,
    this.borderRadius = AppDimens.controlRadius,
    this.padding = EdgeInsets.zero,
    this.solidColor,
    this.tintColor,
    this.foregroundColor,
    this.selected = false,
    this.scaleFeedback = true,
    this.showBorder = true,
    this.semanticLabel,
    this.alignment = Alignment.center,
    this.useOwnLayer = false,
    this.borderOverride,
    super.key,
  });
  final LiquidGlassMode mode;
  final GlassQuality quality;
  final VoidCallback? onPressed;
  final Widget child;
  final double height;
  final double? width;
  final double borderRadius;
  final EdgeInsetsGeometry padding;
  final Color? solidColor;
  final Color? tintColor;
  final Color? foregroundColor;
  final bool selected;
  final bool showBorder;
  final String? semanticLabel;
  final AlignmentGeometry alignment;
  final bool useOwnLayer;

  /// Replaces the opaque surface outline (e.g. the solid-primary rim of a
  /// selected pill). Ignored by glass modes.
  final Color? borderOverride;

  /// Whether the built-in press scale (the frosted/off fallback, canon
  /// 0.97) applies. Controls that bring their own press feedback — e.g. the
  /// answer rows with their 0.96 scale — opt out to avoid a double squeeze.
  final bool scaleFeedback;

  @override
  State<GlassSurfaceButton> createState() => _GlassSurfaceButtonState();
}

class _GlassSurfaceButtonState extends State<GlassSurfaceButton> {
  bool _pressed = false;

  bool get _usesScaleFeedback =>
      widget.scaleFeedback && !widget.mode.usesShader;

  void _setPressed(bool value) {
    if (!_usesScaleFeedback) return;
    if (_pressed != value) setState(() => _pressed = value);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final brightness = theme.brightness;
    final radius = BorderRadius.circular(widget.borderRadius);
    // Fallback fill: opaque for `off`, the Material selected container for a
    // selected control without an explicit tint, and null for unselected
    // glass controls — null lets [GlassSurface] resolve the per-mode glass
    // fill so every mode shares one structure.
    final fill =
        widget.solidColor ??
        switch (widget.mode) {
          LiquidGlassMode.off => GlassTokens.offFill(scheme, brightness),
          _ => widget.selected ? scheme.secondaryContainer : null,
        };
    final foreground =
        widget.foregroundColor ??
        (widget.selected
            ? scheme.onSecondaryContainer
            : scheme.onSurfaceVariant);
    final reduceMotion = MediaQuery.disableAnimationsOf(context);

    final content = Padding(
      padding: widget.padding,
      child: IconTheme.merge(
        data: IconThemeData(color: foreground),
        child: DefaultTextStyle.merge(
          style: TextStyle(color: foreground),
          child: widget.child,
        ),
      ),
    );

    if (widget.mode.usesShader) {
      return DecoratedBox(
        decoration: widget.selected
            ? BoxDecoration(
                borderRadius: radius,
                border: Border.all(
                  color: foreground.withValues(alpha: 0.9),
                  width: GlassTokens.selectedRimWidth,
                ),
              )
            : const BoxDecoration(),
        child: GlassButton.custom(
          label: widget.semanticLabel ?? '',
          onTap: widget.onPressed ?? () {},
          enabled: widget.onPressed != null,
          width: widget.width,
          height: widget.height,
          shape: LiquidRoundedSuperellipse(borderRadius: widget.borderRadius),
          style: widget.selected
              ? GlassButtonStyle.prominent
              : GlassButtonStyle.filled,
          surfaceStyle: GlassSurfaceStyle.glass,
          // A saturated selected pill comes from the glass tint; the package
          // ignores `color` for glass surfaces.
          tintColor: widget.tintColor,
          settings: GlassTokens.shaderSettings(
            GlassTokens.styleOf(widget.mode),
          ),
          quality: widget.quality,
          useOwnLayer: widget.useOwnLayer,
          alignment: widget.alignment,
          isSelected: widget.selected,
          child: content,
        ),
      );
    }

    final scale = _pressed && widget.onPressed != null && !reduceMotion
        ? AppDimens.pressedScale
        : 1.0;
    final enabled = widget.onPressed != null;
    final pressedFill =
        _pressed && enabled && widget.mode == LiquidGlassMode.off
        ? GlassTokens.offFillPressed(scheme, brightness)
        : null;
    return AnimatedScale(
      scale: scale,
      duration: reduceMotion
          ? Duration.zero
          : _pressed
          ? AppDimens.pressDuration
          : AppDimens.releaseDuration,
      curve: _pressed ? MotionCurves.press : MotionCurves.pressRelease,
      child: Listener(
        onPointerDown: enabled ? (_) => _setPressed(true) : null,
        onPointerUp: enabled ? (_) => _setPressed(false) : null,
        onPointerCancel: enabled ? (_) => _setPressed(false) : null,
        child: Semantics(
          button: true,
          selected: widget.selected,
          label: widget.semanticLabel,
          child: GlassSurface(
            mode: widget.mode,
            quality: widget.quality,
            borderRadius: widget.borderRadius,
            disabled: !enabled,
            tintColor: widget.tintColor ?? pressedFill ?? fill,
            borderOverride:
                widget.borderOverride ??
                (widget.selected ? scheme.primary : null),
            child: Material(
              type: MaterialType.transparency,
              child: InkWell(
                onTap: widget.onPressed,
                borderRadius: radius,
                child: SizedBox(
                  width: widget.width,
                  height: widget.height,
                  child: Align(
                    alignment: widget.alignment,
                    widthFactor: widget.width == null ? 1 : null,
                    child: content,
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// A glass card used for result blocks.
class GlassSurfaceCard extends StatelessWidget {
  const GlassSurfaceCard({
    required this.mode,
    required this.quality,
    required this.child,
    this.borderRadius = LiquidGlassTheme.mediumRadius,
    super.key,
  });

  final LiquidGlassMode mode;
  final GlassQuality quality;
  final Widget child;
  final double borderRadius;

  @override
  Widget build(BuildContext context) {
    if (mode.usesShader) {
      return GlassContainer.card(
        shape: LiquidRoundedSuperellipse(borderRadius: borderRadius),
        padding: EdgeInsets.zero,
        quality: quality,
        child: child,
      );
    }
    return GlassSurface(
      mode: mode,
      quality: quality,
      borderRadius: borderRadius,
      child: child,
    );
  }
}

/// Active glass mode for widgets that cannot receive it as a parameter.
///
/// The bar, pills and cards get [GlassSurface.mode] from the screen; overlays
/// and the sidebar shell read it here so they follow the same mode.
class GlassModeScope extends InheritedWidget {
  const GlassModeScope({required this.mode, required super.child, super.key});

  final LiquidGlassMode mode;

  static LiquidGlassMode of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<GlassModeScope>()?.mode ??
      LiquidGlassTheme.defaultMode(defaultTargetPlatform);

  @override
  bool updateShouldNotify(GlassModeScope oldWidget) => oldWidget.mode != mode;
}
