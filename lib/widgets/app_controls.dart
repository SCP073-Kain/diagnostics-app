import 'dart:math' as math;

import 'package:flutter/physics.dart';
import 'package:liquid_glass_widgets/liquid_glass_widgets.dart';
import 'package:material_ui/material_ui.dart';

import '../theme/app_dimens.dart';
import '../l10n/app_localizations.dart';
import '../ui/motion/motion.dart';
import '../theme/design_tokens.dart';
import '../theme/glass_tokens.dart';
import '../theme/liquid_glass_theme.dart';
import 'glass_surface.dart';

/// Shared glass control used by chips, header actions and pills.
///
/// The surface treatment is resolved by [GlassSurfaceButton] from the current
/// [LiquidGlassMode], so the same call site is glass in `full`/`simplified`,
/// frosted in `frosted` and a plain fill in `off` — with identical geometry.
class AppSurfaceButton extends StatelessWidget {
  const AppSurfaceButton({
    required this.mode,
    required this.quality,
    required this.child,
    required this.onPressed,
    required this.borderRadius,
    this.width,
    this.height = AppDimens.controlHeight,
    this.padding = EdgeInsets.zero,
    this.selected = false,
    this.solidColor,
    this.tintColor,
    this.foregroundColor,
    this.showBorder = true,
    this.useOwnLayer = false,
    this.alignment = Alignment.center,
    this.semanticLabel,
    super.key,
  });

  final LiquidGlassMode mode;
  final GlassQuality quality;
  final Widget child;
  final VoidCallback? onPressed;
  final double? width;
  final double height;
  final BorderRadius borderRadius;
  final EdgeInsetsGeometry padding;
  final bool selected;
  final Color? solidColor;
  final Color? tintColor;
  final Color? foregroundColor;
  final bool showBorder;
  final bool useOwnLayer;
  final AlignmentGeometry alignment;
  final String? semanticLabel;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final foreground =
        foregroundColor ??
        (selected ? scheme.onSecondaryContainer : scheme.onSurfaceVariant);
    return GlassSurfaceButton(
      mode: mode,
      quality: quality,
      onPressed: onPressed,
      height: height,
      width: width,
      borderRadius: borderRadius.topLeft.x,
      padding: padding,
      selected: selected,
      solidColor: solidColor,
      tintColor: tintColor,
      foregroundColor: foreground,
      semanticLabel: semanticLabel,
      alignment: alignment,
      useOwnLayer: useOwnLayer,
      child: child,
    );
  }
}

/// Capsule chip / pill button, e.g. the complaint selector.
///
/// One package widget renders every mode, so the capsule keeps exactly the
/// same size and shape: shader glass for `full`/`simplified`, backdrop-blur
/// glass (`GlassQuality.minimal`, no shader) for `frosted`, and a flat fill
/// for `off`. The selected pill is tinted by the package with `activeColor`,
/// which is what the reference design used.
class AppPillButton extends StatelessWidget {
  const AppPillButton({
    required this.label,
    required this.mode,
    required this.quality,
    required this.onPressed,
    this.leading,
    this.selected = false,
    this.width,
    super.key,
  });

  final String label;
  final LiquidGlassMode mode;
  final GlassQuality quality;
  final VoidCallback? onPressed;
  final Widget? leading;
  final bool selected;
  final double? width;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    if (mode == LiquidGlassMode.off) {
      // The opaque capsule goes through the shared press resolver: fill,
      // outline and shadow live in one subtree that the pressed-scale wraps,
      // exactly like the frosted mode. The package's own toggle would animate
      // its surface separately and leave a foreground outline static.
      return GlassSurfaceButton(
        mode: mode,
        quality: quality,
        onPressed: onPressed,
        height: AppDimens.controlHeight,
        width: width,
        borderRadius: GlassTokens.capsuleRadius,
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        selected: selected,
        // The selected pill keeps the package look: solid primary fill with
        // on-primary content, rimmed by the same color like the glass modes.
        solidColor: selected ? scheme.primary : null,
        foregroundColor: selected ? scheme.onPrimary : scheme.onSurface,
        borderOverride: selected ? scheme.primary : null,
        semanticLabel: label,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (leading != null) ...[leading!, const SizedBox(width: 6)],
            Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              // The metrics of the package pill label, so the opaque capsule
              // matches the glass ones pixel for pixel.
              style: const TextStyle(
                fontSize: AppDimens.capsuleFontSize,
                fontWeight: FontWeight.w400,
                letterSpacing: AppDimens.capsuleLetterSpacing,
              ),
            ),
          ],
        ),
      );
    }
    // Reference call shape (796dbaf): icon + label params, not a custom child.
    // The package only applies `activeColor` to the icon/label layout.
    final pill = GlassToggle.button(
      value: selected,
      onChanged: onPressed == null ? null : (_) => onPressed!(),
      icon: leading,
      label: label,
      width: width,
      minHeight: AppDimens.controlHeight,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      activeColor: scheme.primary,
      activeForegroundColor: scheme.onPrimary,
      foregroundColor: scheme.onSurface,
      surfaceStyle: GlassSurfaceStyle.glass,
      shape: const LiquidRoundedSuperellipse(
        borderRadius: GlassTokens.capsuleRadius,
      ),
      // Reference quality: chips sit inside scrolling content, where the
      // lightweight shader is both cheaper and renders the active tint
      // correctly.
      quality: mode == LiquidGlassMode.frosted ? GlassQuality.minimal : quality,
      // In the grouped shader tier the active tint flood is dropped and the
      // selected pill renders washed out (white label on light glass). An own
      // layer only for the one selected pill restores the saturated primary
      // flood the sidebar pill shows; unselected pills stay in the shared
      // layer.
      useOwnLayer: selected,
      semanticLabel: label,
      semanticsInMutuallyExclusiveGroup: true,
    );
    return pill;
  }
}

/// Rounded-square glass action in the header.
///
/// Mirrors the reference `GlassIconButton`; `frosted` drops to the shader-free
/// backdrop-blur tier and `off` uses a solid surface, so the square keeps its
/// size in every mode.
class AppHeaderIconButton extends StatelessWidget {
  const AppHeaderIconButton({
    required this.icon,
    required this.label,
    required this.mode,
    required this.quality,
    required this.onPressed,
    super.key,
  });

  final IconData icon;
  final String label;
  final LiquidGlassMode mode;
  final GlassQuality quality;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    if (mode == LiquidGlassMode.off) {
      // Same reasoning as the pill: one shared subtree so the pressed-scale
      // moves fill, outline and shadow together.
      return GlassSurfaceButton(
        mode: mode,
        quality: quality,
        onPressed: onPressed,
        height: GlassTokens.iconButtonSize,
        width: GlassTokens.iconButtonSize,
        borderRadius: GlassTokens.iconButtonRadius,
        semanticLabel: label,
        child: Center(child: Icon(icon, size: 22)),
      );
    }
    final button = GlassIconButton(
      icon: Icon(icon, color: scheme.onSurface),
      onPressed: onPressed,
      semanticLabel: label,
      size: GlassTokens.iconButtonSize,
      shape: GlassIconButtonShape.roundedSquare,
      borderRadius: GlassTokens.iconButtonRadius,
      surfaceStyle: mode == LiquidGlassMode.frosted
          ? GlassSurfaceStyle.solid
          : GlassSurfaceStyle.glass,
      quality: mode == LiquidGlassMode.frosted ? GlassQuality.minimal : quality,
    );
    return button;
  }
}

/// Segmented control with the reference interaction.
///
/// * `full` / `simplified` — the package's [GlassSegmentedControl]: swipe
///   between segments, jelly physics and a press glow on the indicator.
/// * `frosted` — a frosted track with a sliding capsule and the same swipe
///   gesture, but a plain eased animation instead of deformation.
/// * `off` — an opaque track with the same geometry.
class AppSegmentedControl extends StatelessWidget {
  const AppSegmentedControl({
    required this.options,
    required this.selectedIndex,
    required this.onSelected,
    required this.mode,
    required this.quality,
    this.selectedValue,
    super.key,
  });

  final List<String> options;
  final int selectedIndex;
  final ValueChanged<int> onSelected;
  final LiquidGlassMode mode;
  final GlassQuality quality;

  /// Semantic answer value (`да` / `нет` / `не проверено`), used to colour the
  /// selected segment by meaning.
  final String? selectedValue;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final brightness = theme.brightness;
    final scheme = theme.colorScheme;
    final selectedFill = selectedValue == null
        ? scheme.secondaryContainer
        : LiquidGlassTheme.answerBackground(selectedValue!, brightness);
    final selectedForeground = selectedValue == null
        ? scheme.onSecondaryContainer
        : LiquidGlassTheme.answerForeground(selectedValue!, brightness);

    if (mode.usesShader) {
      return SizedBox(
        height: AppDimens.segmentedHeight,
        child: GlassSegmentedControl(
          segments: [for (final option in options) GlassSegment(label: option)],
          selectedIndex: selectedIndex,
          onSegmentSelected: onSelected,
          height: AppDimens.segmentedHeight,
          borderRadius: GlassTokens.capsuleRadius,
          indicatorColor: selectedFill,
          activeSelectedColor: selectedForeground,
          selectedTextStyle: TextStyle(
            color: selectedForeground,
            fontSize: AppDimens.segmentedFontSize,
            fontWeight: FontWeight.w700,
          ),
          unselectedTextStyle: TextStyle(
            color: LiquidGlassTheme.mutedForeground(brightness),
            fontSize: AppDimens.segmentedFontSize,
            fontWeight: AppDimens.controlFontWeight,
          ),
          quality: quality,
        ),
      );
    }

    return SizedBox(
      height: AppDimens.segmentedHeight,
      child: _PlainSegmented(
        options: options,
        selectedIndex: selectedIndex,
        onSelected: onSelected,
        mode: mode,
        quality: quality,
        selectedFill: selectedFill,
        selectedForeground: selectedForeground,
        unselectedForeground: LiquidGlassTheme.mutedForeground(brightness),
      ),
    );
  }
}

/// Frosted / opaque segmented control with a sliding indicator.
class _PlainSegmented extends StatefulWidget {
  const _PlainSegmented({
    required this.options,
    required this.selectedIndex,
    required this.onSelected,
    required this.mode,
    required this.quality,
    required this.selectedFill,
    required this.selectedForeground,
    required this.unselectedForeground,
  });

  final List<String> options;
  final int selectedIndex;
  final ValueChanged<int> onSelected;
  final LiquidGlassMode mode;
  final GlassQuality quality;
  final Color selectedFill;
  final Color selectedForeground;
  final Color unselectedForeground;

  @override
  State<_PlainSegmented> createState() => _PlainSegmentedState();
}

class _PlainSegmentedState extends State<_PlainSegmented>
    with SingleTickerProviderStateMixin {
  late final AnimationController _position = AnimationController.unbounded(
    vsync: this,
    value: widget.selectedIndex.toDouble(),
  );
  SpringSimulation? _sim;
  int _lastNotified = 0;

  /// True between drag start and end, so the tap that the InkWell reports
  /// after a swipe does not move the indicator a second time.
  bool _dragging = false;

  /// Current velocity of the indicator's flight, so a new settle started
  /// mid-flight inherits it instead of dropping the speed (canon rule 3).
  double _currentVelocity() {
    final sim = _sim;
    final elapsed = _position.lastElapsedDuration;
    if (sim == null || elapsed == null || !_position.isAnimating) return 0;
    return sim.dx(elapsed.inMicroseconds / Duration.microsecondsPerSecond);
  }

  @override
  void initState() {
    super.initState();
    _lastNotified = widget.selectedIndex;
  }

  @override
  void didUpdateWidget(_PlainSegmented oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.selectedIndex != widget.selectedIndex &&
        _position.value.round() != widget.selectedIndex) {
      _settleTo(widget.selectedIndex.toDouble(), velocity: 0);
    }
  }

  @override
  void dispose() {
    _position.dispose();
    super.dispose();
  }

  /// Animates the indicator to [target] (a fractional segment position),
  /// inheriting the finger's velocity on release.
  void _settleTo(double target, {required double velocity}) {
    final clamped = target.clamp(0.0, (widget.options.length - 1).toDouble());
    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    if (reduceMotion) {
      _position.value = clamped;
    } else {
      // Same pattern as AppBottomNavigationBar: the spring controller stops
      // with a tolerance, so pin the exact resting value when the simulation
      // completes; a canceled run never completes the future.
      final sim = SpringSimulation(
        AppTokens.springIndicator,
        _position.value,
        clamped,
        velocity != 0 ? velocity : _currentVelocity(),
      );
      _sim = sim;
      _position.animateWith(sim).whenComplete(() {
        if (mounted && !_dragging) _position.value = clamped;
      });
    }
    _notifySelection(clamped.round());
  }

  void _notifySelection(int index) {
    if (index == _lastNotified) return;
    _lastNotified = index;
    hapticSelectionClick();
    widget.onSelected(index);
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final slotWidth = constraints.maxWidth / widget.options.length;
        return GestureDetector(
          behavior: HitTestBehavior.opaque,
          onHorizontalDragStart: (_) => _dragging = true,
          onHorizontalDragUpdate: (details) {
            // The capsule follows the finger 1:1, exactly like the bottom
            // navigation bar; the selection commits on release.
            _position.value = (_position.value + details.delta.dx / slotWidth)
                .clamp(0.0, (widget.options.length - 1).toDouble());
          },
          onHorizontalDragEnd: (details) {
            // A flick moves one segment; a slow drag settles to the nearest
            // one; velocity hands off into the spring.
            final segmentsPerSecond =
                details.velocity.pixelsPerSecond.dx / slotWidth;
            final displacement = _position.value - _lastNotified;
            var target = _lastNotified.toDouble();
            if (segmentsPerSecond.abs() > 1.5) {
              target += segmentsPerSecond > 0 ? 1 : -1;
            } else if (displacement.abs() > 0.5) {
              target += displacement > 0 ? 1 : -1;
            }
            target = target.clamp(0.0, (widget.options.length - 1).toDouble());
            _settleTo(target, velocity: segmentsPerSecond * 0.5);
            _dragging = false;
          },
          onHorizontalDragCancel: () {
            _settleTo(_position.value, velocity: 0);
            _dragging = false;
          },
          child: GlassSurface(
            mode: widget.mode,
            quality: widget.quality,
            borderRadius: GlassTokens.capsuleRadius,
            child: Padding(
              padding: const EdgeInsets.all(2),
              child: Stack(
                children: [
                  AnimatedBuilder(
                    animation: _position,
                    builder: (context, _) => Positioned(
                      left: _position.value * slotWidth,
                      top: 0,
                      bottom: 0,
                      width: slotWidth - 4,
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          color: widget.selectedFill,
                          borderRadius: BorderRadius.circular(
                            GlassTokens.capsuleRadius,
                          ),
                        ),
                      ),
                    ),
                  ),
                  Row(
                    children: [
                      for (
                        var index = 0;
                        index < widget.options.length;
                        index++
                      )
                        Expanded(
                          child: Semantics(
                            button: true,
                            selected: index == widget.selectedIndex,
                            label: widget.options[index],
                            child: InkWell(
                              key: ValueKey(
                                'segment-$index-${widget.options[index]}',
                              ),
                              borderRadius: BorderRadius.circular(
                                GlassTokens.capsuleRadius,
                              ),
                              onTap: () {
                                // A swipe ends with a tap event under the
                                // finger; ignore it and let the settle commit.
                                if (_dragging) return;
                                _settleTo(index.toDouble(), velocity: 0);
                              },
                              child: Center(
                                child: Text(
                                  widget.options[index],
                                  maxLines: 1,
                                  softWrap: false,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    color: index == widget.selectedIndex
                                        ? widget.selectedForeground
                                        : widget.unselectedForeground,
                                    fontSize: AppDimens.segmentedFontSize,
                                    fontWeight: index == widget.selectedIndex
                                        ? FontWeight.w700
                                        : AppDimens.controlFontWeight,
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}

/// Floating bottom navigation.
///
/// One implementation for every glass mode: the geometry, typography and
/// interaction come from the design tokens, and only the background material
/// changes with [mode]. The active indicator follows the finger 1:1 and snaps
/// to the nearest tab on release, so swiping works in all three modes.
class AppBottomNavigationBar extends StatefulWidget {
  const AppBottomNavigationBar({
    required this.selectedIndex,
    required this.onSelected,
    required this.mode,
    required this.quality,
    super.key,
  });

  /// Icons and stable keys; labels come from the localizations.
  static const _destinations = <(IconData, IconData, String)>[
    (Icons.assignment_outlined, Icons.assignment, 'intake'),
    (Icons.history, Icons.history, 'journal'),
    (Icons.bar_chart, Icons.bar_chart, 'statistics'),
    (Icons.info_outline, Icons.info, 'about'),
  ];

  static String labelFor(AppLocalizations l10n, int index) => switch (index) {
    0 => l10n.tabIntake,
    1 => l10n.tabJournal,
    2 => l10n.tabStatistics,
    _ => l10n.tabAbout,
  };

  final int selectedIndex;
  final ValueChanged<int> onSelected;
  final LiquidGlassMode mode;
  final GlassQuality quality;

  @override
  State<AppBottomNavigationBar> createState() => _AppBottomNavigationBarState();
}

class _AppBottomNavigationBarState extends State<AppBottomNavigationBar>
    with SingleTickerProviderStateMixin {
  static int get _tabCount => AppBottomNavigationBar._destinations.length;

  late final AnimationController _position = AnimationController.unbounded(
    vsync: this,
    value: widget.selectedIndex.toDouble(),
  );
  SpringSimulation? _sim;
  int _lastNotified = 0;

  /// True between drag start and end, so the tap that the InkWell reports
  /// after a swipe does not move the indicator a second time.
  bool _dragging = false;

  /// Current velocity of the indicator's flight, so a new settle started
  /// mid-flight inherits it instead of dropping the speed (canon rule 3).
  double _currentVelocity() {
    final sim = _sim;
    final elapsed = _position.lastElapsedDuration;
    if (sim == null || elapsed == null || !_position.isAnimating) return 0;
    return sim.dx(elapsed.inMicroseconds / Duration.microsecondsPerSecond);
  }

  @override
  void initState() {
    super.initState();
    _lastNotified = widget.selectedIndex;
  }

  @override
  void didUpdateWidget(AppBottomNavigationBar oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.selectedIndex != widget.selectedIndex &&
        _position.value.round() != widget.selectedIndex) {
      _settleTo(widget.selectedIndex.toDouble(), velocity: 0);
    }
  }

  @override
  void dispose() {
    _position.dispose();
    super.dispose();
  }

  /// Animates the indicator to [target] (a fractional tab position).
  void _settleTo(double target, {required double velocity}) {
    final clamped = target.clamp(0.0, (_tabCount - 1).toDouble());
    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    if (reduceMotion) {
      _position.value = clamped;
    } else {
      final sim = SpringSimulation(
        AppTokens.springIndicator,
        _position.value,
        clamped,
        velocity != 0 ? velocity : _currentVelocity(),
      );
      _sim = sim;
      // The spring controller stops with a tolerance, leaving the indicator a
      // fraction of a pixel off the tab; pin the exact resting value when the
      // simulation completes so the settled capsule aligns with the icon.
      // A canceled run never completes the future, so this only fires after a
      // finished settle.
      _position.animateWith(sim).whenComplete(() {
        if (mounted && !_dragging) _position.value = clamped;
      });
    }
    _notifySelection(clamped.round());
  }

  void _notifySelection(int index) {
    if (index == _lastNotified) return;
    _lastNotified = index;
    hapticSelectionClick();
    widget.onSelected(index);
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final brightness = Theme.of(context).brightness;
    final l10n = AppLocalizations.of(context);
    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: GlassTokens.barHorizontalPadding,
          vertical: GlassTokens.barVerticalPadding,
        ),
        child: SizedBox(
          height: GlassTokens.barHeight,
          // Panel treatment: the bar carries its own dense fill, so page
          // content underneath stays a blurred texture, not readable text.
          child: GlassSurface(
            mode: widget.mode,
            quality: widget.quality,
            borderRadius: GlassTokens.barRadius,
            shadow: true,
            panel: true,
            child: LayoutBuilder(
              builder: (context, constraints) {
                final slotWidth = constraints.maxWidth / _tabCount;
                return GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onHorizontalDragStart: (_) => _dragging = true,
                  onHorizontalDragUpdate: (details) {
                    _position.value =
                        (_position.value + details.delta.dx / slotWidth).clamp(
                          0.0,
                          (_tabCount - 1).toDouble(),
                        );
                  },
                  onHorizontalDragEnd: (details) {
                    // The gesture moves at most one tab: the direction comes
                    // from the flick velocity, or from the displacement when
                    // the finger stopped without a flick.
                    final tabsPerSecond =
                        details.velocity.pixelsPerSecond.dx / slotWidth;
                    final displacement = _position.value - _lastNotified;
                    var target = _lastNotified.toDouble();
                    if (tabsPerSecond.abs() > 1.5) {
                      target += tabsPerSecond > 0 ? 1 : -1;
                    } else if (displacement.abs() > 0.5) {
                      target += displacement > 0 ? 1 : -1;
                    }
                    target = target.clamp(0.0, (_tabCount - 1).toDouble());
                    _settleTo(target, velocity: tabsPerSecond * 0.5);
                    _dragging = false;
                  },
                  onHorizontalDragCancel: () {
                    _settleTo(_position.value, velocity: 0);
                    _dragging = false;
                  },
                  child: Stack(
                    children: [
                      AnimatedBuilder(
                        animation: _position,
                        builder: (context, _) {
                          return Positioned(
                            left:
                                _position.value * slotWidth +
                                GlassTokens.barIndicatorInset,
                            top: GlassTokens.barIndicatorInset,
                            width:
                                slotWidth - GlassTokens.barIndicatorInset * 2,
                            height:
                                GlassTokens.barHeight -
                                GlassTokens.barIndicatorInset * 2,
                            child: IgnorePointer(
                              // The indicator is real liquid glass in every
                              // mode: refractive shader glass in `full`,
                              // sheen + rim in `simplified`, dense translucent
                              // fill in `frosted`, outlined fill in `off`.
                              child: GlassSurface(
                                mode: widget.mode,
                                quality: widget.quality,
                                borderRadius: GlassTokens.barRadius,
                                tintColor: scheme.primary.withValues(
                                  alpha: GlassTokens.styleOf(widget.mode)
                                      .indicatorTintOpacity,
                                ),
                                child: const SizedBox.expand(),
                              ),
                            ),
                          );
                        },
                      ),
                      Row(
                        children: [
                          for (var index = 0; index < _tabCount; index++)
                            Expanded(
                              child: Semantics(
                                button: true,
                                selected: index == widget.selectedIndex,
                                label: AppBottomNavigationBar.labelFor(
                                  l10n,
                                  index,
                                ),
                                child: InkWell(
                                  key: ValueKey(
                                    'bottom-nav-${AppBottomNavigationBar._destinations[index].$3}',
                                  ),
                                  borderRadius: BorderRadius.circular(
                                    GlassTokens.barRadius,
                                  ),
                                  onTap: () {
                                    // A swipe ends with a tap event on the
                                    // widget under the finger; ignore it.
                                    if (_dragging) return;
                                    _settleTo(index.toDouble(), velocity: 0);
                                  },
                                  child: _TabItem(
                                    icon: index == widget.selectedIndex
                                        ? AppBottomNavigationBar
                                              ._destinations[index]
                                              .$2
                                        : AppBottomNavigationBar
                                              ._destinations[index]
                                              .$1,
                                    label: AppBottomNavigationBar.labelFor(
                                      l10n,
                                      index,
                                    ),
                                    selected: index == widget.selectedIndex,
                                    selectedColor: scheme.primary,
                                    unselectedColor:
                                        brightness == Brightness.dark
                                        ? scheme.onSurface
                                        : scheme.onSurfaceVariant,
                                  ),
                                ),
                              ),
                            ),
                        ],
                      ),
                    ],
                  ),
                );
              },
            ),
          ),
        ),
      ),
    );
  }
}

/// One tab: icon above a label, metrics from the design tokens.
class _TabItem extends StatelessWidget {
  const _TabItem({
    required this.icon,
    required this.label,
    required this.selected,
    required this.selectedColor,
    required this.unselectedColor,
  });

  final IconData icon;
  final String label;
  final bool selected;
  final Color selectedColor;
  final Color unselectedColor;

  @override
  Widget build(BuildContext context) {
    final color = selected ? selectedColor : unselectedColor;
    return Column(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Icon(icon, size: GlassTokens.barIconSize, color: color),
        const SizedBox(height: GlassTokens.barIconLabelSpacing),
        Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: GlassTokens.barTabPadding,
          ),
          child: Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            textAlign: TextAlign.center,
            style: TextStyle(
              color: color,
              fontSize: GlassTokens.barLabelFontSize,
              fontWeight: selected
                  ? AppTokens.weightSemibold
                  : AppTokens.weightMedium,
              height: AppTokens.lineHeightTight,
            ),
          ),
        ),
      ],
    );
  }
}

/// Answer choice row for free-form (non yes/no) questions.
///
/// Replaces a horizontally scrolled [SegmentedButton]: every choice stays
/// fully visible because the options wrap onto as many rows as needed inside
/// one closed frame, and nothing is ever cut mid-segment. Rows share one
/// height, segments spread across the row width like a segmented control, and
/// hairline dividers separate neighbours the way [SegmentedButton] does.
///
/// The frame resolves through [GlassSurface], so the look follows the active
/// glass mode; selection commits on release (the tap), matching the previous
/// behaviour.
class AppAnswerChoices extends StatelessWidget {
  const AppAnswerChoices({
    required this.values,
    required this.labels,
    required this.selectedValue,
    required this.onSelected,
    required this.mode,
    required this.quality,
    super.key,
  });

  /// Canonical stored answers (`да` / `не замерено` / dataset values).
  final List<String> values;

  /// Display labels, aligned with [values].
  final List<String> labels;

  /// Canonical value of the selected choice, used to tint the capsule by
  /// meaning (`да` red, `нет` green, `не проверено` graphite).
  final String selectedValue;

  final ValueChanged<String> onSelected;
  final LiquidGlassMode mode;
  final GlassQuality quality;

  static const double _dividerWidth = 1;

  /// Full span of the divider block between two segments.
  static double get _dividerSpan => AppDimens.segmentedGap * 2 + _dividerWidth;

  @override
  Widget build(BuildContext context) {
    if (values.isEmpty) return const SizedBox.shrink();
    final theme = Theme.of(context);
    final brightness = theme.brightness;
    final scheme = theme.colorScheme;
    final scaler = MediaQuery.textScalerOf(context);
    const labelStyle = TextStyle(
      fontSize: AppDimens.segmentedFontSize,
      fontWeight: AppDimens.controlFontWeight,
    );

    return LayoutBuilder(
      builder: (context, constraints) {
        final inner = constraints.maxWidth - AppDimens.segmentedPadding * 2;
        final contentWidth = inner - AppDimens.controlPadding.horizontal;

        // Measure every label (up to two lines) so the rows can be packed
        // deterministically and no segment is ever clipped mid-way, even at
        // large text scales.
        final widths = <double>[];
        var maxTextHeight = 0.0;
        for (final label in labels) {
          final painter = TextPainter(
            text: TextSpan(text: label, style: labelStyle),
            textDirection: TextDirection.ltr,
            textScaler: scaler,
            maxLines: 2,
          )..layout(maxWidth: contentWidth);
          widths.add(painter.width + AppDimens.controlPadding.horizontal);
          maxTextHeight = math.max(maxTextHeight, painter.height);
          painter.dispose();
        }

        // Greedy row packing: a segment moves to the next row only when it
        // would not fit with the dividers between its neighbours.
        final rows = <List<int>>[[]];
        var lineWidth = 0.0;
        for (var index = 0; index < values.length; index++) {
          final row = rows.last;
          final extra = row.isEmpty ? 0.0 : _dividerSpan;
          if (row.isNotEmpty && lineWidth + extra + widths[index] > inner) {
            rows.add([index]);
            lineWidth = widths[index];
          } else {
            row.add(index);
            lineWidth += extra + widths[index];
          }
        }

        // Every row gets one shared height: enough for two-line labels when
        // any of them wraps, otherwise the standard segmented height.
        final rowHeight = math.max(
          maxTextHeight + AppDimens.segmentedPadding * 2,
          AppDimens.segmentedHeight,
        );

        return GlassSurface(
          mode: mode,
          quality: quality,
          borderRadius: AppDimens.segmentedRadius,
          child: Padding(
            padding: const EdgeInsets.all(AppDimens.segmentedPadding),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (final row in rows)
                  SizedBox(
                    height: rowHeight,
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        for (final (position, index) in row.indexed) ...[
                          if (position > 0) ...[
                            const SizedBox(width: AppDimens.segmentedGap),
                            Container(
                              width: _dividerWidth,
                              color: scheme.outlineVariant,
                            ),
                            const SizedBox(width: AppDimens.segmentedGap),
                          ],
                          Expanded(
                            flex: (widths[index] * 10).round(),
                            child: _AnswerSegment(
                              value: values[index],
                              label: labels[index],
                              selected: values[index] == selectedValue,
                              onSelected: onSelected,
                              brightness: brightness,
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
              ],
            ),
          ),
        );
      },
    );
  }
}

/// One choice inside [AppAnswerChoices]: reacts on touch-down (pressed tint,
/// canon rule 1) while the selection itself still commits on release.
class _AnswerSegment extends StatefulWidget {
  const _AnswerSegment({
    required this.value,
    required this.label,
    required this.selected,
    required this.onSelected,
    required this.brightness,
  });

  final String value;
  final String label;
  final bool selected;
  final ValueChanged<String> onSelected;
  final Brightness brightness;

  @override
  State<_AnswerSegment> createState() => _AnswerSegmentState();
}

class _AnswerSegmentState extends State<_AnswerSegment> {
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    final selected = widget.selected;
    return Semantics(
      button: true,
      selected: selected,
      label: widget.label,
      child: Material(
        type: MaterialType.transparency,
        child: InkWell(
          borderRadius: BorderRadius.circular(AppDimens.segmentedRadius),
          onTapDown: (_) => setState(() => _pressed = true),
          onTapCancel: () => setState(() => _pressed = false),
          onTapUp: (_) => setState(() => _pressed = false),
          onTap: () => widget.onSelected(widget.value),
          child: Container(
            alignment: Alignment.center,
            decoration: selected
                ? BoxDecoration(
                    color: LiquidGlassTheme.answerBackground(
                      widget.selected ? widget.value : '',
                      widget.brightness,
                    ),
                    borderRadius: BorderRadius.circular(
                      AppDimens.segmentedRadius,
                    ),
                  )
                : (_pressed
                    ? BoxDecoration(
                        color: Theme.of(context)
                            .colorScheme
                            .surfaceContainerHighest
                            .withValues(alpha: 0.45),
                        borderRadius: BorderRadius.circular(
                          AppDimens.segmentedRadius,
                        ),
                      )
                    : null),
            child: Text(
              widget.label,
              textAlign: TextAlign.center,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: selected
                    ? LiquidGlassTheme.answerForeground(
                        widget.value,
                        widget.brightness,
                      )
                    : LiquidGlassTheme.mutedForeground(widget.brightness),
                fontSize: AppDimens.segmentedFontSize,
                fontWeight: selected
                    ? FontWeight.w700
                    : AppDimens.controlFontWeight,
              ),
            ),
          ),
        ),
      ),
    );
  }
}
