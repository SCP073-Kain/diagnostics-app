import 'dart:ui' show ImageFilter;

import 'package:liquid_glass_widgets/liquid_glass_widgets.dart';
import 'package:material_ui/material_ui.dart';

import '../theme/app_dimens.dart';
import '../theme/glass_tokens.dart';
import '../theme/liquid_glass_theme.dart';

/// Single entry point for every glass-looking surface.
///
/// Screens never branch on [LiquidGlassMode]; they build one of these widgets
/// and the resolver picks the implementation:
///
/// * `full` / `simplified` — the package's shader glass (`GlassButton`,
///   `GlassContainer`, `GlassSegmentedControl`, `GlassTabBar`), which brings
///   refraction, specular rim, LiquidStretch drag and the jelly indicator.
/// * `frosted` — a translucent fill plus a real [BackdropFilter] blur, a
///   hairline rim and a soft sheen. No shader, no deformation.
/// * `off` — an opaque Material fill with a border.
///
/// Geometry (height, radius, padding) is identical in all modes, so switching
/// modes never reflows the layout.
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

  @override
  Widget build(BuildContext context) {
    final brightness = Theme.of(context).brightness;
    final scheme = Theme.of(context).colorScheme;
    final radius = BorderRadius.circular(borderRadius);

    if (mode.usesShader) {
      return GlassContainer(
        padding: padding,
        shape: LiquidRoundedSuperellipse(borderRadius: borderRadius),
        useOwnLayer: true,
        quality: quality,
        color: tintColor,
        clipBehavior: clipBehavior,
        allowElevation: shadow,
        child: child,
      );
    }

    if (mode == LiquidGlassMode.frosted) {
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
              sigmaX: GlassTokens.frostedSigma,
              sigmaY: GlassTokens.frostedSigma,
            ),
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: tintColor ?? GlassTokens.frostedFill(scheme, brightness),
                borderRadius: radius,
                border: Border.all(
                  color: GlassTokens.frostedRim(brightness),
                  width: GlassTokens.frostedRimWidth,
                ),
                gradient: GlassTokens.frostedSheen(brightness),
              ),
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
        color: scheme.surfaceContainerLow,
        borderRadius: radius,
        clipBehavior: clipBehavior,
        child: DecoratedBox(
          decoration: BoxDecoration(
            borderRadius: radius,
            border: Border.all(color: scheme.outlineVariant),
          ),
          child: Padding(padding: padding, child: child),
        ),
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
    this.showBorder = true,
    this.semanticLabel,
    this.alignment = Alignment.center,
    this.useOwnLayer = false,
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

  @override
  State<GlassSurfaceButton> createState() => _GlassSurfaceButtonState();
}

class _GlassSurfaceButtonState extends State<GlassSurfaceButton> {
  bool _pressed = false;

  bool get _usesScaleFeedback => !widget.mode.usesShader;

  void _setPressed(bool value) {
    if (!_usesScaleFeedback) return;
    if (_pressed != value) setState(() => _pressed = value);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final radius = BorderRadius.circular(widget.borderRadius);
    final fill =
        widget.solidColor ??
        (widget.selected
            ? scheme.secondaryContainer
            : scheme.surfaceContainerHigh);
    final foreground =
        widget.foregroundColor ??
        (widget.selected ? scheme.onSecondaryContainer : scheme.onSurfaceVariant);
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
          shape: LiquidRoundedSuperellipse(
            borderRadius: widget.borderRadius,
          ),
          style: widget.selected
              ? GlassButtonStyle.prominent
              : GlassButtonStyle.filled,
          surfaceStyle: GlassSurfaceStyle.glass,
          // A saturated selected pill comes from the glass tint; the package
          // ignores `color` for glass surfaces.
          tintColor: widget.tintColor,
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
    return AnimatedScale(
      scale: scale,
      duration: reduceMotion
          ? Duration.zero
          : _pressed
          ? AppDimens.pressDuration
          : AppDimens.releaseDuration,
      curve: _pressed ? Curves.easeOutCubic : Curves.easeOutBack,
      child: Listener(
        onPointerDown: widget.onPressed == null
            ? null
            : (_) => _setPressed(true),
        onPointerUp: widget.onPressed == null ? null : (_) => _setPressed(false),
        onPointerCancel: widget.onPressed == null
            ? null
            : (_) => _setPressed(false),
        child: Semantics(
          button: true,
          selected: widget.selected,
          label: widget.semanticLabel,
          child: GlassSurface(
            mode: widget.mode,
            quality: widget.quality,
            borderRadius: widget.borderRadius,
            tintColor: widget.tintColor ?? fill,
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
