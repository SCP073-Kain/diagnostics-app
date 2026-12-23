import 'dart:math' as math;

import 'package:flutter/physics.dart';
import 'package:flutter/services.dart';
import 'package:liquid_glass_widgets/liquid_glass_widgets.dart' hide GlassStyle;
import 'package:material_ui/material_ui.dart';

import '../theme/app_accessibility.dart';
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
  ///
  /// The bottom bar keeps the four original tabs; «Устройство» and the rest
  /// of the full section list are reachable through the navigation drawer.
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

  /// The bar-local selected tab (0…3), or null when the active section has
  /// no tab of its own («Устройство», opened through the drawer): no tab is
  /// highlighted and the indicator stays hidden until a tab is tapped.
  final int? selectedIndex;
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
    value: (widget.selectedIndex ?? 0).toDouble(),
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
    _lastNotified = widget.selectedIndex ?? -1;
  }

  @override
  void didUpdateWidget(AppBottomNavigationBar oldWidget) {
    super.didUpdateWidget(oldWidget);
    final selection = widget.selectedIndex;
    if (selection != null &&
        oldWidget.selectedIndex != selection &&
        _position.value.round() != selection) {
      _settleTo(selection.toDouble(), velocity: 0);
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
                      // No active tab («Устройство» from the drawer): the
                      // indicator stays hidden, the tabs render unselected.
                      if (widget.selectedIndex != null)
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

/// The narrow-layout bottom bar that collapses into one bubble while the
/// navigation drawer is open.
///
/// One widget plays the whole transition, so there is never a panel↔bubble
/// swap: a single AnimationController drives t (0 = expanded, 1 = collapsed)
/// through three overlapping stages —
///
/// * 0.00–0.35 — labels and inactive icons fade out and drift a little
///   toward the active tab;
/// * 0.15–0.85 — the capsule shrinks to a circle of its own height
///   ([GlassTokens.barHeight]) with its right edge fixed, so the active tab
///   glides to the bubble's centre while the others converge on it;
/// * 0.60–1.00 — the active-tab highlight and the icon colour settle into
///   the drawer's selected-row look ([GlassStyle.selectedTintOpacity]).
///
/// Expanding replays the stages in reverse from the current t, so opening
/// and immediately closing the drawer never jumps. The vertical position
/// never animates: the panel stays pinned to the bottom-right under its
/// usual SafeArea and padding. Reduced motion switches instantly.
///
/// The tab strip (indicator spring, drag-to-switch, haptics) mirrors
/// [AppBottomNavigationBar]; the resting desktop and golden bar is that
/// widget unchanged.
class AppCollapsingBottomBar extends StatefulWidget {
  const AppCollapsingBottomBar({
    required this.selectedIndex,
    required this.onSelected,
    required this.mode,
    required this.quality,
    required this.collapsed,
    required this.bubbleIcon,
    super.key,
  });

  /// The bar-local selected tab (see [AppBottomNavigationBar.selectedIndex]),
  /// or null when the active section has no tab («Устройство»): the bubble
  /// then shows [bubbleIcon] on `onSurface` without the accent highlight.
  final int? selectedIndex;
  final ValueChanged<int> onSelected;
  final LiquidGlassMode mode;
  final GlassQuality quality;

  /// True while the navigation drawer is open.
  final bool collapsed;

  /// Icon of the collapsed bubble when [selectedIndex] is null.
  final IconData bubbleIcon;

  @override
  State<AppCollapsingBottomBar> createState() => _AppCollapsingBottomBarState();
}

class _AppCollapsingBottomBarState extends State<AppCollapsingBottomBar>
    with TickerProviderStateMixin {
  static int get _tabCount => AppBottomNavigationBar._destinations.length;

  /// Collapse progress: 0 expanded, 1 collapsed. forward()/reverse() run
  /// from the current value, so the transition is interruptible (canon
  /// rule 3); the direction curve is applied over the remaining distance,
  /// so an interrupted flight never jumps.
  late final AnimationController _collapse = AnimationController(
    vsync: this,
    duration: MotionDurations.bottomBarCollapseDuration,
    value: widget.collapsed ? 1 : 0,
  );

  /// User-driven fold: 0 — the full four-tab panel, 1 — the compact handle
  /// pill. The drawer morph owns [_collapse]; this controller is only driven
  /// by a vertical pull or a tap on the handle.
  late final AnimationController _fold = AnimationController(
    vsync: this,
    lowerBound: 0,
    upperBound: 1,
    duration: MotionDurations.normal,
  );
  SpringSimulation? _foldSim;
  bool _folded = false;
  bool _verticalDragging = false;

  /// Horizontal scrub offset of the tab strip, in logical pixels: the tabs
  /// follow the finger and spring back when the swipe settles.
  late final AnimationController _tabDrag = AnimationController.unbounded(
    vsync: this,
    value: 0,
  );
  bool _horizontalDragging = false;

  // ── Tab indicator: the same spring as [AppBottomNavigationBar] ───────────
  late final AnimationController _position = AnimationController.unbounded(
    vsync: this,
    value: (widget.selectedIndex ?? 0).toDouble(),
  );
  SpringSimulation? _sim;
  int _lastNotified = 0;

  /// True between drag start and end, so the tap that the InkWell reports
  /// after a swipe does not move the indicator a second time.
  bool _dragging = false;

  bool get _reduceMotion =>
      AppAccessibility.reduceMotionOf(context) ||
      MediaQuery.disableAnimationsOf(context);

  /// The drawer owns the morph while it is open or its route is still
  /// closing; the fold gesture only applies to the resting bar.
  bool get _drawerMorph => widget.collapsed || _collapse.value > 0;

  /// Current velocity of the indicator's flight, so a new settle started
  /// mid-flight inherits it instead of dropping the speed (canon rule 3).
  double _currentVelocity() {
    final sim = _sim;
    final elapsed = _position.lastElapsedDuration;
    if (sim == null || elapsed == null || !_position.isAnimating) return 0;
    return sim.dx(elapsed.inMicroseconds / Duration.microsecondsPerSecond);
  }

  /// Velocity of the fold spring while it is still flying, in fold units/s.
  double _currentFoldVelocity() {
    final sim = _foldSim;
    final elapsed = _fold.lastElapsedDuration;
    if (sim == null || elapsed == null || !_fold.isAnimating) return 0;
    return sim.dx(elapsed.inMicroseconds / Duration.microsecondsPerSecond);
  }

  @override
  void initState() {
    super.initState();
    _lastNotified = widget.selectedIndex ?? -1;
  }

  @override
  void didUpdateWidget(AppCollapsingBottomBar oldWidget) {
    super.didUpdateWidget(oldWidget);
    final selection = widget.selectedIndex;
    if (selection != null &&
        oldWidget.selectedIndex != selection &&
        _position.value.round() != selection &&
        // A selection this widget just committed itself already has a spring
        // in flight with the finger's release velocity; re-settling here
        // would drop that velocity.
        _lastNotified != selection) {
      _settleTo(selection.toDouble(), velocity: 0);
    }
    if (widget.collapsed == oldWidget.collapsed) return;
    if (widget.collapsed) {
      // The drawer bubble is a different morph; drop any user fold so the
      // closing animation always starts from the full bar.
      _fold.stop();
      _foldSim = null;
      _fold.value = 0;
      _folded = false;
      _verticalDragging = false;
    }
    final target = widget.collapsed ? 1.0 : 0.0;
    if (_reduceMotion) {
      _collapse.stop();
      _collapse.value = target;
    } else if (widget.collapsed) {
      _collapse.animateTo(1, curve: MotionCurves.bottomBarCollapseCurve);
    } else {
      _collapse.animateTo(0, curve: MotionCurves.bottomBarExpandCurve);
    }
  }

  @override
  void dispose() {
    _collapse.dispose();
    _fold.dispose();
    _tabDrag.dispose();
    _position.dispose();
    super.dispose();
  }

  /// Animates the indicator to [target] (a fractional tab position).
  void _settleTo(double target, {required double velocity}) {
    final clamped = target.clamp(0.0, (_tabCount - 1).toDouble());
    if (_reduceMotion) {
      _position.value = clamped;
    } else {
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

  /// Settles the fold from the current value, handing the release velocity
  /// to the standard spring. Under reduce motion the result is the same, but
  /// lands instantly.
  void _settleFold(double target, {required double velocity}) {
    final clamped = target.clamp(0.0, 1.0);
    final folded = clamped >= 0.5;
    if (_folded != folded) {
      _folded = folded;
      hapticSelectionClick();
    }
    if (_reduceMotion) {
      _fold.stop();
      _foldSim = null;
      _fold.value = clamped;
      return;
    }
    final sim = SpringSimulation(
      Motion.standard,
      _fold.value,
      clamped,
      velocity != 0 ? velocity : _currentFoldVelocity(),
    );
    _foldSim = sim;
    _fold.animateWith(sim).whenComplete(() {
      if (mounted && !_verticalDragging) _fold.value = clamped;
    });
  }

  /// Accessible alternative to the vertical gesture: the handle is a button
  /// that toggles between the full panel and the compact pill.
  void _toggleFold() {
    if (_drawerMorph) return;
    _settleFold(_fold.value < 0.5 ? 1.0 : 0.0, velocity: 0);
  }

  /// Springs the scrubbed tab strip back to rest, continuing briefly in the
  /// finger's direction before settling.
  void _settleTabDrag(double velocity) {
    if (_reduceMotion) {
      _tabDrag.stop();
      _tabDrag.value = 0;
      return;
    }
    _tabDrag.animateWith(
      SpringSimulation(Motion.standard, _tabDrag.value, 0, velocity),
    );
  }

  void _notifySelection(int index) {
    if (index == _lastNotified) return;
    _lastNotified = index;
    hapticSelectionClick();
    widget.onSelected(index);
  }

  /// Stage progress of [t] inside the `[start; end]` window (0→1, clamped).
  static double _stage(double t, double start, double end) =>
      ((t - start) / (end - start)).clamp(0.0, 1.0);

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
          child: LayoutBuilder(
            builder: (context, constraints) {
              final fullWidth = constraints.maxWidth;
              // The drawer bubble stays pinned bottom-right; the resting bar
              // and its folded pill shrink toward the bottom centre.
              return AnimatedBuilder(
                animation: _collapse,
                builder: (context, child) => Align(
                  alignment: _drawerMorph
                      ? Alignment.bottomRight
                      : Alignment.bottomCenter,
                  child: child,
                ),
                child: RepaintBoundary(
                  // AnimatedBuilder rebuilds only the panel, never the
                  // screens behind it.
                  child: AnimatedBuilder(
                    animation: Listenable.merge([
                      _collapse,
                      _position,
                      _fold,
                      _tabDrag,
                    ]),
                    builder: (context, _) => _panel(
                      context,
                      fullWidth: fullWidth,
                      scheme: scheme,
                      brightness: brightness,
                      l10n: l10n,
                    ),
                  ),
                ),
              );
            },
          ),
        ),
      ),
    );
  }

  Widget _panel(
    BuildContext context, {
    required double fullWidth,
    required ColorScheme scheme,
    required Brightness brightness,
    required AppLocalizations l10n,
  }) {
    final t = _collapse.value.clamp(0.0, 1.0);
    final drawerMorph = _drawerMorph;
    // While the drawer morph is active it owns the shape; the user fold is
    // ignored then so the bubble always starts from the full bar.
    final fold = drawerMorph ? 0.0 : _fold.value.clamp(0.0, 1.0);
    final labelStage = _stage(t, 0.00, 0.35); // 1 = labels gone
    final widthStage = _stage(t, 0.15, 0.85);
    final formStage = _stage(t, 0.60, 1.00); // drawer look settled
    const diameter = GlassTokens.barHeight;
    final foldedWidth = math.min(GlassTokens.barFoldedWidth, fullWidth);
    final width = drawerMorph
        ? fullWidth + (diameter - fullWidth) * widthStage
        : fullWidth + (foldedWidth - fullWidth) * fold;
    final height = drawerMorph
        ? diameter
        : diameter + (GlassTokens.barFoldedHeight - diameter) * fold;
    const inset = GlassTokens.barIndicatorInset;
    final slotWidth = fullWidth / _tabCount;
    final selected = widget.selectedIndex;
    final tabsOpacity = (1 - fold).clamp(0.0, 1.0);
    final tabDrag = _tabDrag.value;
    final handleColor = scheme.onSurfaceVariant.withValues(
      alpha: brightness == Brightness.dark ? 0.62 : 0.45,
    );
    final handleTop =
        GlassTokens.barHandleTop +
        ((GlassTokens.barFoldedHeight - GlassTokens.barHandleHeight) / 2 -
                GlassTokens.barHandleTop) *
            fold;
    final handleHitTop =
        handleTop -
        (GlassTokens.barHandleHitHeight - GlassTokens.barHandleHeight) / 2;

    final style = AppAccessibility.reduceTransparencyOf(context)
        ? GlassTokens.styleOf(widget.mode).densified()
        : GlassTokens.styleOf(widget.mode);

    // The drawer route's scrim covers the bubble but not the drawer itself
    // (the panel is part of the route, the bar sits under it), so the
    // resting glass colours would land scrim.a darker than the menu. At
    // full collapse the fill, highlight and icon colours are lifted by the
    // same factor — computed from the same scrim token, no copied
    // constants — easing in with the form stage so nothing jumps at the
    // end. The drawer look itself (GlassStyle.selectedTintOpacity over the
    // same panel fill) is shared with the drawer's selected row.
    final scrim = AppTokens.scrim(brightness);
    double liftChannel(double v) => math.min(1.0, v / (1 - scrim.a));
    Color lifted(Color target) => Color.from(
      alpha: target.a,
      red: liftChannel(target.r),
      green: liftChannel(target.g),
      blue: liftChannel(target.b),
    );
    final panelFill = GlassTokens.fill(scheme, brightness, style, panel: true);
    final bubbleFill = formStage > 0
        ? Color.lerp(panelFill, lifted(panelFill), formStage)
        : null;
    final menuHighlight = Color.alphaBlend(
      scheme.primary.withValues(alpha: GlassStyle.selectedTintOpacity),
      panelFill,
    );

    // The whole strip glides right so the active tab lands centred inside
    // the collapsing capsule; the capsule's right edge never moves, so the
    // panel stays pinned to the bottom-right corner.
    final selectedSlot = (selected ?? _tabCount - 1).toDouble();
    final travel =
        (_tabCount - 1 - selectedSlot) * slotWidth +
        slotWidth / 2 -
        diameter / 2;
    final unselectedColor = brightness == Brightness.dark
        ? scheme.onSurface
        : scheme.onSurfaceVariant;
    // The highlight and the icon settle into the drawer's selected row:
    // primary accent at the bar's indicator alpha → the menu's dense accent
    // with the on-primary foreground, interpolated with no jump.
    final activeColor = Color.lerp(
      scheme.primary,
      lifted(scheme.onPrimary),
      formStage,
    )!;
    final highlightTint = Color.lerp(
      scheme.primary.withValues(alpha: style.indicatorTintOpacity),
      // Opaque lifted menu highlight: the collapsed bubble then displays
      // exactly the drawer's selected-row fill once the scrim dims it.
      lifted(menuHighlight).withValues(alpha: 1),
      formStage,
    )!;

    return GlassSurface(
      key: widget.collapsed
          ? const ValueKey('bottom-bar-bubble')
          : const ValueKey('bottom-bar'),
      mode: widget.mode,
      quality: widget.quality,
      // Radius is always half the height: a capsule while wide or folded, a
      // perfect circle once the drawer morph's width reaches the height.
      borderRadius: height / 2,
      oval: width <= height,
      shadow: true,
      panel: true,
      // Scrim-compensated panel fill (null while expanded: the resolver
      // keeps the untouched glass look).
      tintColor: bubbleFill,
      child: SizedBox(
        width: width,
        height: height,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onHorizontalDragStart: (_) {
            // The drawer owns the surface while open or closing; a folded
            // pill is a handle, not a tab strip.
            if (_drawerMorph || _fold.value > 0.05) return;
            _dragging = true;
            _horizontalDragging = true;
            _tabDrag.stop();
            _tabDrag.value = 0;
          },
          onHorizontalDragUpdate: (details) {
            if (!_horizontalDragging) return;
            // The tabs themselves follow the finger 1:1. Beyond one slot the
            // strip resists with a rubber band instead of hitting a wall.
            final next = _tabDrag.value + details.delta.dx;
            if (next.abs() <= slotWidth) {
              _tabDrag.value = next;
            } else {
              _tabDrag.value =
                  next.sign *
                  (slotWidth + rubberBand(next.abs() - slotWidth, slotWidth));
            }
          },
          onHorizontalDragEnd: (details) {
            if (!_horizontalDragging) return;
            _horizontalDragging = false;
            // Swiping left reveals the next tab (the pager direction), the
            // opposite of the old indicator-drag mapping which clamped at
            // the first tab and made the natural swipe a no-op.
            final draggedSlots = -_tabDrag.value / slotWidth;
            final flingSlotsPerSecond =
                -details.velocity.pixelsPerSecond.dx / slotWidth;
            var target = _lastNotified.toDouble();
            if (flingSlotsPerSecond.abs() > 1.5) {
              target += flingSlotsPerSecond > 0 ? 1 : -1;
            } else if (draggedSlots.abs() > 0.5) {
              target += draggedSlots > 0 ? 1 : -1;
            }
            target = target.clamp(0.0, (_tabCount - 1).toDouble());
            _settleTabDrag(details.velocity.pixelsPerSecond.dx);
            _settleTo(target, velocity: flingSlotsPerSecond);
            _dragging = false;
          },
          onHorizontalDragCancel: () {
            if (!_horizontalDragging) return;
            _horizontalDragging = false;
            _settleTabDrag(0);
            _settleTo(_lastNotified.toDouble(), velocity: 0);
            _dragging = false;
          },
          onVerticalDragStart: (_) {
            if (_drawerMorph) return;
            _verticalDragging = true;
            _fold.stop();
            _foldSim = null;
          },
          onVerticalDragUpdate: (details) {
            if (!_verticalDragging) return;
            // The panel's top edge follows the finger 1:1: the fold progress
            // is the drag distance over the height the pill can give up.
            const travel = GlassTokens.barHeight - GlassTokens.barFoldedHeight;
            _fold.value = (_fold.value + details.delta.dy / travel).clamp(
              0.0,
              1.0,
            );
          },
          onVerticalDragEnd: (details) {
            if (!_verticalDragging) return;
            _verticalDragging = false;
            const travel = GlassTokens.barHeight - GlassTokens.barFoldedHeight;
            final velocityPx = details.velocity.pixelsPerSecond.dy;
            // Project the release inertia to choose a snap point, then hand
            // the velocity to the standard spring.
            final projected = _fold.value + project(velocityPx, 0.99) / travel;
            _settleFold(
              projected >= 0.5 ? 1.0 : 0.0,
              velocity: velocityPx / travel,
            );
          },
          onVerticalDragCancel: () {
            if (!_verticalDragging) return;
            _verticalDragging = false;
            _settleFold(_fold.value >= 0.5 ? 1.0 : 0.0, velocity: 0);
          },
          child: ClipRect(
            child: Stack(
              clipBehavior: Clip.none,
              children: [
                if (selected != null && fold < 1)
                  Positioned(
                    right:
                        inset +
                        (_tabCount - 1 - selected) *
                            slotWidth *
                            (1 - widthStage),
                    top: inset,
                    width:
                        (slotWidth - inset * 2) +
                        ((diameter - inset * 2) - (slotWidth - inset * 2)) *
                            widthStage,
                    height: diameter - inset * 2,
                    child: IgnorePointer(
                      child: Opacity(
                        opacity: (1 - fold).clamp(0.0, 1.0),
                        child: GlassSurface(
                          mode: widget.mode,
                          quality: widget.quality,
                          borderRadius: (diameter - inset * 2) / 2,
                          tintColor: highlightTint,
                          child: const SizedBox.expand(),
                        ),
                      ),
                    ),
                  ),
                if (fold < 1)
                  for (var index = 0; index < _tabCount; index++)
                    Positioned(
                      right: (_tabCount - 1 - index) * slotWidth,
                      top: 0,
                      width: slotWidth,
                      height: diameter,
                      child: ExcludeSemantics(
                        excluding: index != selected && labelStage >= 1,
                        // Fully collapsed: only the active tab stays in the tree
                        // (the bubble shows just its icon), so hidden tabs are
                        // removed, not merely faded. The folded pill removes
                        // the whole strip.
                        child: index != selected && labelStage >= 1
                            ? const SizedBox.shrink()
                            : Opacity(
                                opacity:
                                    ((index == selected ? 1 : 1 - labelStage) *
                                            tabsOpacity)
                                        .clamp(0.0, 1.0),
                                child: Transform.translate(
                                  // Inactive tabs drift a little toward the
                                  // active one while the labels fade, then
                                  // follow it to the bubble's centre. The
                                  // horizontal scrub offset keeps the strip
                                  // under the finger during a swipe.
                                  offset: Offset(
                                    travel * widthStage +
                                        (index == selected
                                                ? 0
                                                : (selected ?? _tabCount - 1) -
                                                      index) *
                                            slotWidth *
                                            0.25 *
                                            labelStage +
                                        tabDrag,
                                    0,
                                  ),
                                  child: Semantics(
                                    button: true,
                                    selected: index == selected,
                                    label: AppBottomNavigationBar.labelFor(
                                      l10n,
                                      index,
                                    ),
                                    child: InkWell(
                                      key: ValueKey(
                                        'bottom-nav-'
                                        '${AppBottomNavigationBar._destinations[index].$3}',
                                      ),
                                      borderRadius: BorderRadius.circular(
                                        diameter / 2,
                                      ),
                                      onTap: () {
                                        // A swipe ends with a tap event on the widget
                                        // under the finger; ignore it.
                                        if (_dragging) return;
                                        _settleTo(
                                          index.toDouble(),
                                          velocity: 0,
                                        );
                                      },
                                      child: _TabItem(
                                        icon: index == selected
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
                                        selected: index == selected,
                                        selectedColor: activeColor,
                                        unselectedColor: unselectedColor,
                                        iconColor: index == selected
                                            ? activeColor
                                            : null,
                                        labelOpacity: index == selected
                                            ? 1 - labelStage
                                            : 1,
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                      ),
                    ),
                if (selected == null)
                  Positioned.fill(
                    child: ExcludeSemantics(
                      excluding: formStage < 1,
                      child: Opacity(
                        opacity: formStage,
                        child: Center(
                          child: Icon(
                            widget.bubbleIcon,
                            size: GlassTokens.barIconSize,
                            color: lifted(scheme.onSurface),
                          ),
                        ),
                      ),
                    ),
                  ),
                if (!drawerMorph)
                  Positioned(
                    key: const ValueKey('bottom-bar-handle-slot'),
                    top: handleHitTop,
                    left: 0,
                    right: 0,
                    child: Center(
                      child: CallbackShortcuts(
                        bindings: {
                          const SingleActivator(
                            LogicalKeyboardKey.arrowDown,
                          ): () =>
                              _settleFold(1, velocity: 0),
                          const SingleActivator(
                            LogicalKeyboardKey.arrowUp,
                          ): () =>
                              _settleFold(0, velocity: 0),
                        },
                        child: Semantics(
                          key: const ValueKey('bottom-bar-handle'),
                          container: true,
                          button: true,
                          expanded: fold < 0.5,
                          label: fold < 0.5
                              ? l10n.bottomBarCollapse
                              : l10n.bottomBarExpand,
                          hint: l10n.bottomBarHandleHint,
                          onTap: _toggleFold,
                          onExpand: fold >= 0.5 ? _toggleFold : null,
                          onCollapse: fold < 0.5 ? _toggleFold : null,
                          child: ExcludeSemantics(
                            child: InkWell(
                              key: const ValueKey('bottom-bar-handle-button'),
                              borderRadius: BorderRadius.circular(
                                AppTokens.radiusCapsule,
                              ),
                              onTap: _toggleFold,
                              child: SizedBox(
                                width: 48,
                                height: GlassTokens.barHandleHitHeight,
                                child: Center(
                                  child: DecoratedBox(
                                    key: const ValueKey(
                                      'bottom-bar-handle-capsule',
                                    ),
                                    decoration: BoxDecoration(
                                      color: handleColor,
                                      borderRadius: BorderRadius.circular(
                                        AppTokens.radiusCapsule,
                                      ),
                                    ),
                                    child: const SizedBox(
                                      width: GlassTokens.barHandleWidth,
                                      height: GlassTokens.barHandleHeight,
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
              ],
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
    this.iconColor,
    this.labelOpacity = 1,
  });

  final IconData icon;
  final String label;
  final bool selected;
  final Color selectedColor;
  final Color unselectedColor;

  /// Overrides the icon colour while the label keeps its own (the collapsing
  /// bar lerps the active icon toward the drawer's selected foreground).
  final Color? iconColor;

  /// 1 — the label is laid out as usual; fading to 0 also collapses the
  /// label's height, so the icon stays centred inside the collapsed bubble.
  final double labelOpacity;

  @override
  Widget build(BuildContext context) {
    final color = selected ? selectedColor : unselectedColor;
    return Column(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Icon(icon, size: GlassTokens.barIconSize, color: iconColor ?? color),
        SizedBox(height: GlassTokens.barIconLabelSpacing * labelOpacity),
        // Fully collapsed the label leaves the tree (not just fades), so the
        // bubble really contains only the active icon.
        if (labelOpacity > 0)
          Opacity(
            opacity: labelOpacity,
            child: ExcludeSemantics(
              excluding: labelOpacity == 0,
              child: ClipRect(
                child: Align(
                  alignment: Alignment.topCenter,
                  heightFactor: labelOpacity,
                  child: Padding(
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
                ),
              ),
            ),
          )
        else
          const SizedBox.shrink(),
      ],
    );
  }
}

/// Answer choice row for free-form (non yes/no) questions, «лаконично»:
/// fewer lines, separation by space instead of hairlines.
///
/// Two layouts, decided by measurement at build time ([TextPainter] with the
/// current text scaler):
///
/// * compact — every label fits an equal cell (one line, or two lines without
///   ellipsis): one glass capsule of [AppDimens.segmentedHeight] with equal
///   cells and no dividers. The selected answer is a sliding indicator
///   capsule — the same spring pattern as `_PlainSegmented` and
///   [AppBottomNavigationBar] ([AppTokens.springIndicator], retargeting
///   inherits the current velocity), tinted by the active glass mode.
/// * stacked — some label does not fit an equal cell: full-width glass
///   buttons in a vertical column, label on the left, an outline circle
///   (empty) or a check mark (selected) on the right. No outer surface wraps
///   the stack — each row is its own glass layer, so a [BackdropFilter] never
///   nests inside another one.
///
/// A value whose label is [emptyLabel] (`не проверено` / `не замерено` /
/// `не замерялся`) is the empty state: it is never rendered as a choice, and
/// when the current answer is such a value no choice is selected. Tapping the
/// selected choice again clears the answer through [onDeselected]; without
/// the hook the old contract holds and the same value is re-reported through
/// [onSelected]. Selection commits on release (the tap), press feedback is a
/// 0.96 scale on touch-down.
///
/// Under reduce motion nothing slides: the indicator crossfades — a short
/// opacity dip hides the jump to the new slot — and the press scale lands
/// instantly.
class AppAnswerChoices extends StatefulWidget {
  const AppAnswerChoices({
    required this.values,
    required this.labels,
    required this.selectedValue,
    required this.onSelected,
    required this.mode,
    required this.quality,
    this.columns,
    this.onDeselected,
    super.key,
  });

  /// Canonical stored answers (`да` / `не замерено` / dataset values).
  final List<String> values;

  /// Display labels, aligned with [values].
  final List<String> labels;

  /// Canonical value of the stored answer; `null` (or a value whose label is
  /// [emptyLabel]) means that no choice is selected.
  final String? selectedValue;

  /// Called with the canonical value when an unselected choice is tapped.
  final ValueChanged<String> onSelected;

  /// Called when the selected choice is tapped again: the answer returns to
  /// the empty state (`не замерено`). When null, the repeated tap keeps the
  /// old contract and re-reports the value through [onSelected].
  final VoidCallback? onDeselected;

  final LiquidGlassMode mode;
  final GlassQuality quality;

  /// Forces the grid layout: [columns] equal glass cells per row, the
  /// selection drawn on the cell itself (tint, rim, bold primary label —
  /// the stacked layout's style). Null keeps the automatic one-row/stacked
  /// choice; use it for settings pickers whose labels must stay on one
  /// line in every cell.
  final int? columns;

  /// Label standing for the empty state (`не проверено` / `не замерено` /
  /// `не замерялся` are displayed as `—` by the call site).
  static const String emptyLabel = '—';

  /// Indices of the choices that are actually rendered.
  static List<int> visibleIndices(List<String> values, List<String> labels) => [
    for (var index = 0; index < values.length; index++)
      if (labels[index] != emptyLabel) index,
  ];

  @override
  State<AppAnswerChoices> createState() => _AppAnswerChoicesState();
}

class _AppAnswerChoicesState extends State<AppAnswerChoices>
    with TickerProviderStateMixin {
  late final AnimationController _position;

  /// Current velocity of the indicator's flight, so a retarget started
  /// mid-flight inherits it instead of dropping the speed (canon rule 3).
  SpringSimulation? _sim;

  /// Reduce-motion crossfade driver: instead of the spring the indicator
  /// dips out, jumps to the target while invisible and dips back in —
  /// short fades, no sliding (canon rule 14, same pattern as the
  /// collapsible crossfade in app_motion.dart).
  late final AnimationController _crossfade = AnimationController(
    vsync: this,
    duration: MotionDurations.fast,
    value: 1,
  );

  /// The 1 → 0 → 1 opacity dip over one [_crossfade] run; the resting
  /// value (1) maps back to full opacity.
  late final Animatable<double> _crossfadeOpacity = TweenSequence<double>([
    TweenSequenceItem(
      tween: Tween<double>(
        begin: 1,
        end: 0,
      ).chain(CurveTween(curve: Curves.easeIn)),
      weight: 1,
    ),
    TweenSequenceItem(
      tween: Tween<double>(
        begin: 0,
        end: 1,
      ).chain(CurveTween(curve: Curves.easeOut)),
      weight: 1,
    ),
  ]);

  /// Slot the indicator jumps to at the invisible midpoint of a reduce-motion
  /// crossfade; null when no crossfade is in flight.
  double? _crossfadeTarget;

  @override
  void initState() {
    super.initState();
    final slot = _slotOf(widget.selectedValue);
    _position = AnimationController.unbounded(
      vsync: this,
      value: slot >= 0 ? slot.toDouble() : 0,
    );
    _crossfade.addListener(_jumpWhenHidden);
  }

  @override
  void didUpdateWidget(AppAnswerChoices oldWidget) {
    super.didUpdateWidget(oldWidget);
    final slot = _slotOf(widget.selectedValue);
    if (slot != _slotOf(oldWidget.selectedValue) &&
        slot >= 0 &&
        _position.value.round() != slot) {
      _settleTo(slot.toDouble(), velocity: 0);
    }
  }

  @override
  void dispose() {
    _crossfade.dispose();
    _position.dispose();
    super.dispose();
  }

  /// Jumps the indicator to [_crossfadeTarget] once the crossfade reaches its
  /// invisible midpoint, so the position change itself is never seen.
  void _jumpWhenHidden() {
    final target = _crossfadeTarget;
    if (target != null && _crossfade.value >= 0.5) {
      _crossfadeTarget = null;
      _position.stop();
      _position.value = target;
    }
  }

  /// Slot of [value] among the rendered choices, `-1` when the answer is the
  /// empty state (nothing selected).
  int _slotOf(String? value) {
    if (value == null) return -1;
    final index = widget.values.indexOf(value);
    if (index < 0 || widget.labels[index] == AppAnswerChoices.emptyLabel) {
      return -1;
    }
    return AppAnswerChoices.visibleIndices(
      widget.values,
      widget.labels,
    ).indexOf(index);
  }

  double _currentVelocity() {
    final sim = _sim;
    final elapsed = _position.lastElapsedDuration;
    if (sim == null || elapsed == null || !_position.isAnimating) return 0;
    return sim.dx(elapsed.inMicroseconds / Duration.microsecondsPerSecond);
  }

  /// Animates the indicator to [target] (a fractional slot position) on the
  /// no-bounce indicator spring, starting from the current position and
  /// velocity so mid-flight retargets stay interruptible (canon rule 3).
  void _settleTo(double target, {required double velocity}) {
    final visible = AppAnswerChoices.visibleIndices(
      widget.values,
      widget.labels,
    );
    if (visible.isEmpty) return;
    final clamped = target.clamp(0.0, (visible.length - 1).toDouble());
    final reduceMotion =
        AppAccessibility.reduceMotionOf(context) ||
        MediaQuery.disableAnimationsOf(context);
    if (reduceMotion) {
      _sim = null;
      // Reduce motion: no spring slide — a short crossfade instead (canon
      // rule 14). The indicator dips out, jumps to the target while it is
      // invisible and dips back in; the jump itself is never seen.
      _crossfadeTarget = clamped;
      _crossfade.forward(from: 0);
      return;
    }
    // A spring retarget cancels a crossfade still in flight.
    _crossfadeTarget = null;
    _crossfade.value = 1;
    final sim = SpringSimulation(
      AppTokens.springIndicator,
      _position.value,
      clamped,
      velocity != 0 ? velocity : _currentVelocity(),
    );
    _sim = sim;
    // The spring controller stops with a tolerance, so pin the exact resting
    // value when the simulation completes; a run canceled by a newer settle
    // never completes the future.
    _position.animateWith(sim).whenComplete(() {
      if (mounted) _position.value = clamped;
    });
  }

  void _handleTap(int index) {
    final value = widget.values[index];
    if (value == widget.selectedValue) {
      // Repeated tap: the answer returns to the empty state.
      if (widget.onDeselected != null) {
        hapticSelectionClick();
        widget.onDeselected!();
      } else {
        // No deselect hook: keep the old contract and re-report the value.
        widget.onSelected(value);
      }
      return;
    }
    hapticSelectionClick();
    final slot = AppAnswerChoices.visibleIndices(
      widget.values,
      widget.labels,
    ).indexOf(index);
    _settleTo(slot.toDouble(), velocity: 0);
    widget.onSelected(value);
  }

  @override
  Widget build(BuildContext context) {
    final visible = AppAnswerChoices.visibleIndices(
      widget.values,
      widget.labels,
    );
    if (visible.isEmpty) return const SizedBox.shrink();
    final scaler = MediaQuery.textScalerOf(context);
    const labelStyle = TextStyle(
      fontSize: AppDimens.segmentedFontSize,
      fontWeight: AppDimens.controlFontWeight,
    );

    return LayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.maxWidth;
        // Forced grid: no measuring fallbacks, labels wrap inside their cell.
        if (widget.columns != null) {
          return _buildGrid(context, visible, widget.columns!, width);
        }
        // Compact layout: every label must fit its equal cell (with the cell
        // padding) on one line or on two lines without ellipsis.
        final cellTextWidth =
            (width - AppDimens.segmentedPadding * 2) / visible.length -
            AppDimens.segmentedPadding * 2;
        // Stacked layout: what remains of a full-width row after its padding
        // and the trailing check indicator.
        final rowTextWidth =
            width -
            AppDimens.controlPadding.horizontal * 2 -
            AppDimens.answerIconSize -
            AppDimens.buttonGap;

        var maxCellTextHeight = 0.0;
        var compactFits = true;
        final rowHeights = List<double>.filled(
          visible.length,
          AppTokens.touchTarget,
        );
        final rowMaxLines = List<int?>.filled(visible.length, 2);
        for (var slot = 0; slot < visible.length; slot++) {
          final label = widget.labels[visible[slot]];

          final cellPainter = TextPainter(
            text: TextSpan(text: label, style: labelStyle),
            textDirection: TextDirection.ltr,
            textScaler: scaler,
            maxLines: 2,
          )..layout(maxWidth: cellTextWidth);
          maxCellTextHeight = math.max(maxCellTextHeight, cellPainter.height);
          if (cellPainter.didExceedMaxLines) compactFits = false;
          cellPainter.dispose();

          final rowPainter = TextPainter(
            text: TextSpan(text: label, style: labelStyle),
            textDirection: TextDirection.ltr,
            textScaler: scaler,
            maxLines: 2,
          )..layout(maxWidth: rowTextWidth);
          if (rowPainter.didExceedMaxLines) {
            // No ellipsis ever: let the row grow and the label wrap further.
            final tallPainter = TextPainter(
              text: TextSpan(text: label, style: labelStyle),
              textDirection: TextDirection.ltr,
              textScaler: scaler,
            )..layout(maxWidth: rowTextWidth);
            rowHeights[slot] = math.max(
              AppTokens.touchTarget,
              tallPainter.height + AppDimens.answerRowVerticalPadding * 2,
            );
            rowMaxLines[slot] = null;
            tallPainter.dispose();
          } else {
            rowHeights[slot] = math.max(
              AppTokens.touchTarget,
              rowPainter.height + AppDimens.answerRowVerticalPadding * 2,
            );
          }
          rowPainter.dispose();
        }

        if (compactFits) {
          return _buildCapsule(context, visible, width, maxCellTextHeight);
        }
        return _buildStack(context, visible, rowHeights, rowMaxLines);
      },
    );
  }

  /// Grid layout: [columns] equal glass cells per row, one static selection
  /// style per cell (the stacked layout's tint, rim and bold primary label),
  /// no moving indicator and no ellipsis — labels wrap to fit their cell.
  Widget _buildGrid(
    BuildContext context,
    List<int> visible,
    int columns,
    double width,
  ) {
    final scheme = Theme.of(context).colorScheme;
    final brightness = Theme.of(context).brightness;
    final scaler = MediaQuery.textScalerOf(context);
    final rowCount = (visible.length + columns - 1) ~/ columns;
    const labelStyle = TextStyle(
      fontSize: AppDimens.segmentedFontSize,
      fontWeight: AppDimens.controlFontWeight,
    );
    // Cell text width mirrors the compact measurement: the full width minus
    // the outer padding, split over the columns, minus each cell's padding.
    final cellTextWidth =
        (width - AppDimens.segmentedPadding * 2) / columns -
        AppDimens.segmentedPadding * 2;
    final cellHeights = <int, double>{
      for (final index in visible)
        index: math.max(
          AppTokens.touchTarget,
          (TextPainter(
                text: TextSpan(text: widget.labels[index], style: labelStyle),
                textDirection: TextDirection.ltr,
                textScaler: scaler,
              )..layout(maxWidth: cellTextWidth)).height +
              AppDimens.answerRowVerticalPadding * 2,
        ),
    };
    Widget cell(int index) {
      if (index >= visible.length) return const Expanded(child: SizedBox());
      final valueIndex = visible[index];
      final selected = widget.values[valueIndex] == widget.selectedValue;
      return Expanded(
        child: _PressScale(
          child: GlassSurfaceButton(
            mode: widget.mode,
            quality: widget.quality,
            onPressed: () => _handleTap(valueIndex),
            scaleFeedback: false,
            height: cellHeights[valueIndex]!,
            borderRadius: AppDimens.controlRadius,
            padding: const EdgeInsets.symmetric(
              horizontal: AppDimens.segmentedPadding,
              vertical: AppDimens.answerRowVerticalPadding,
            ),
            selected: selected,
            tintColor: selected
                ? scheme.primary.withValues(
                    alpha: GlassTokens.styleOf(widget.mode)
                        .indicatorTintOpacity,
                  )
                : null,
            foregroundColor: selected
                ? scheme.primary
                : LiquidGlassTheme.mutedForeground(brightness),
            semanticLabel: widget.labels[valueIndex],
            alignment: Alignment.center,
            child: Text(
              widget.labels[valueIndex],
              textAlign: TextAlign.center,
              softWrap: true,
              maxLines: 2,
              overflow: TextOverflow.visible,
              style: TextStyle(
                fontSize: AppDimens.segmentedFontSize,
                fontWeight: selected
                    ? FontWeight.w700
                    : AppDimens.controlFontWeight,
              ),
            ),
          ),
        ),
      );
    }

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (var row = 0; row < rowCount; row++)
          Padding(
            // The row gap matches the stacked layout's 8 px.
            padding: EdgeInsets.only(top: row == 0 ? 0 : AppDimens.buttonGap),
            child: Row(
              children: [
                for (var col = 0; col < columns; col++)
                  cell(row * columns + col),
              ],
            ),
          ),
      ],
    );
  }

  /// Compact layout: one capsule, equal cells, no dividers, one sliding
  /// indicator behind the labels.
  Widget _buildCapsule(
    BuildContext context,
    List<int> visible,
    double width,
    double maxTextHeight,
  ) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final reduceMotion =
        AppAccessibility.reduceMotionOf(context) ||
        MediaQuery.disableAnimationsOf(context);
    final cellCount = visible.length;
    final cellWidth = (width - AppDimens.segmentedPadding * 2) / cellCount;
    final innerHeight = math.max(
      maxTextHeight,
      AppDimens.segmentedHeight - AppDimens.segmentedPadding * 2,
    );
    return GlassSurface(
      mode: widget.mode,
      quality: widget.quality,
      borderRadius: AppDimens.segmentedRadius,
      child: Padding(
        padding: const EdgeInsets.all(AppDimens.segmentedPadding),
        child: SizedBox(
          height: innerHeight,
          child: Stack(
            children: [
              // Sliding indicator capsule: spring physics as in
              // _PlainSegmented / AppBottomNavigationBar, tint and rim from
              // the active glass mode, identical in all four modes.
              AnimatedBuilder(
                animation: _position,
                builder: (context, _) {
                  return Positioned(
                    left: _position.value * cellWidth,
                    top: 0,
                    bottom: 0,
                    width: cellWidth,
                    child: RepaintBoundary(
                      child: AnimatedOpacity(
                        opacity: _slotOf(widget.selectedValue) >= 0 ? 1 : 0,
                        // Reduce motion keeps a short crossfade instead of
                        // an instant cut, but never a spring slide.
                        duration: reduceMotion
                            ? MotionDurations.fast
                            : AppTokens.duration(context, AppTokens.motionFast),
                        child: FadeTransition(
                          opacity: _crossfadeOpacity.animate(_crossfade),
                          child: IgnorePointer(
                            child: DecoratedBox(
                              decoration: BoxDecoration(
                                borderRadius: BorderRadius.circular(
                                  AppDimens.segmentedRadius,
                                ),
                                border: Border.all(
                                  color: scheme.primary,
                                  width: AppDimens.selectedBorderWidth,
                                ),
                              ),
                              child: GlassSurface(
                                mode: widget.mode,
                                quality: widget.quality,
                                borderRadius: AppDimens.segmentedRadius,
                                tintColor: scheme.primary.withValues(
                                  alpha: GlassTokens.styleOf(widget.mode)
                                      .indicatorTintOpacity,
                                ),
                                child: const SizedBox.expand(),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  );
                },
              ),
              Row(
                children: [
                  for (final (slot, index) in visible.indexed)
                    Expanded(
                      child: _AnswerCell(
                        label: widget.labels[index],
                        selected: slot == _slotOf(widget.selectedValue),
                        onTap: () => _handleTap(index),
                      ),
                    ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// Stacked layout: full-width glass buttons with an 8 px gap, no outer
  /// surface and no dividers.
  Widget _buildStack(
    BuildContext context,
    List<int> visible,
    List<double> rowHeights,
    List<int?> rowMaxLines,
  ) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final (slot, index) in visible.indexed) ...[
          if (slot > 0) const SizedBox(height: AppDimens.buttonGap),
          _AnswerRow(
            label: widget.labels[index],
            selected: widget.values[index] == widget.selectedValue,
            height: rowHeights[slot],
            maxLines: rowMaxLines[slot],
            mode: widget.mode,
            quality: widget.quality,
            onTap: () => _handleTap(index),
          ),
        ],
      ],
    );
  }
}

/// Press feedback shared by both layouts: a 0.96 scale on touch-down (canon
/// rule 1), reverted on up/cancel; instant under reduce motion. The selection
/// itself still commits on release (the tap).
class _PressScale extends StatefulWidget {
  const _PressScale({required this.child});

  final Widget child;

  @override
  State<_PressScale> createState() => _PressScaleState();
}

class _PressScaleState extends State<_PressScale> {
  bool _pressed = false;

  void _setPressed(bool value) {
    // A pointer-up/cancel can arrive after the row scrolled out of the lazy
    // list and was disposed; a defunct state must not rebuild.
    if (!mounted) return;
    if (_pressed != value) setState(() => _pressed = value);
  }

  @override
  Widget build(BuildContext context) {
    final reduceMotion =
        AppAccessibility.reduceMotionOf(context) ||
        MediaQuery.disableAnimationsOf(context);
    return AnimatedScale(
      scale: _pressed && !reduceMotion ? AppDimens.answerPressScale : 1,
      duration: reduceMotion
          ? Duration.zero
          : _pressed
          ? AppDimens.pressDuration
          : AppDimens.releaseDuration,
      curve: _pressed ? MotionCurves.press : MotionCurves.pressRelease,
      child: Listener(
        behavior: HitTestBehavior.translucent,
        onPointerDown: (_) => _setPressed(true),
        onPointerUp: (_) => _setPressed(false),
        onPointerCancel: (_) => _setPressed(false),
        child: widget.child,
      ),
    );
  }
}

/// One equal cell of the compact capsule.
class _AnswerCell extends StatelessWidget {
  const _AnswerCell({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final brightness = Theme.of(context).brightness;
    return Semantics(
      button: true,
      selected: selected,
      label: label,
      child: _PressScale(
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(AppDimens.segmentedRadius),
          child: Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: AppDimens.segmentedPadding,
            ),
            child: Center(
              child: Text(
                label,
                textAlign: TextAlign.center,
                maxLines: 2,
                overflow: TextOverflow.visible,
                style: TextStyle(
                  color: selected
                      ? scheme.primary
                      : LiquidGlassTheme.mutedForeground(brightness),
                  fontSize: AppDimens.segmentedFontSize,
                  fontWeight: selected
                      ? FontWeight.w700
                      : AppDimens.controlFontWeight,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// One full-width choice of the stacked layout: a glass button with the label
/// on the left and the empty-circle/check indicator on the right. No outer
/// surface wraps the stack — each row is its own glass layer, so a blur never
/// nests inside another one.
class _AnswerRow extends StatelessWidget {
  const _AnswerRow({
    required this.label,
    required this.selected,
    required this.height,
    required this.maxLines,
    required this.mode,
    required this.quality,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final double height;
  final int? maxLines;
  final LiquidGlassMode mode;
  final GlassQuality quality;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final brightness = Theme.of(context).brightness;
    return _PressScale(
      child: GlassSurfaceButton(
        mode: mode,
        quality: quality,
        onPressed: onTap,
        // The row carries its own 0.96 press scale (_PressScale); the
        // button's built-in 0.97 fallback would squeeze it twice in
        // frosted/off.
        scaleFeedback: false,
        height: height,
        borderRadius: AppDimens.controlRadius,
        padding: EdgeInsets.symmetric(
          horizontal: AppDimens.controlPadding.horizontal,
          vertical: AppDimens.answerRowVerticalPadding,
        ),
        selected: selected,
        tintColor: selected
            ? scheme.primary.withValues(
                alpha: GlassTokens.styleOf(mode).indicatorTintOpacity,
              )
            : null,
        foregroundColor: selected
            ? scheme.primary
            : LiquidGlassTheme.mutedForeground(brightness),
        semanticLabel: label,
        alignment: Alignment.centerLeft,
        child: Row(
          children: [
            Expanded(
              child: Text(
                label,
                maxLines: maxLines,
                softWrap: true,
                overflow: TextOverflow.visible,
                style: TextStyle(
                  fontSize: AppDimens.segmentedFontSize,
                  fontWeight: selected
                      ? FontWeight.w700
                      : AppDimens.controlFontWeight,
                ),
              ),
            ),
            const SizedBox(width: AppDimens.buttonGap),
            _AnswerCheck(selected: selected),
          ],
        ),
      ),
    );
  }
}

/// Empty outline circle ↔ check mark of the stacked layout: a short
/// crossfade with scale, instant under reduce motion.
class _AnswerCheck extends StatelessWidget {
  const _AnswerCheck({required this.selected});

  final bool selected;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return AnimatedSwitcher(
      duration: AppTokens.duration(context, AppTokens.motionFast),
      transitionBuilder: (child, animation) => FadeTransition(
        opacity: animation,
        child: ScaleTransition(
          scale: Tween<double>(begin: 0.6, end: 1).animate(animation),
          child: child,
        ),
      ),
      child: selected
          ? Icon(
              Icons.check,
              key: const ValueKey('answer-check'),
              size: AppDimens.answerIconSize,
              color: scheme.primary,
            )
          : Container(
              key: const ValueKey('answer-circle'),
              width: AppDimens.answerIconSize,
              height: AppDimens.answerIconSize,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                border: Border.all(
                  color: scheme.outline,
                  width: AppTokens.strokeMedium,
                ),
              ),
            ),
    );
  }
}
