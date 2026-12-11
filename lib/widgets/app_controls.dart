import 'package:liquid_glass_widgets/liquid_glass_widgets.dart';
import 'package:material_ui/material_ui.dart';

import '../theme/app_dimens.dart';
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
    // Reference call shape (796dbaf): icon + label params, not a custom child.
    // The package only applies `activeColor` to the icon/label layout.
    final pill = GlassToggle.button(
      value: selected,
      onChanged: (_) => onPressed?.call(),
      icon: leading,
      label: label,
      width: width,
      minHeight: AppDimens.controlHeight,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      activeColor: scheme.primary,
      activeForegroundColor: scheme.onPrimary,
      foregroundColor: scheme.onSurface,
      color: mode == LiquidGlassMode.off ? scheme.surfaceContainerLow : null,
      surfaceStyle: mode == LiquidGlassMode.off
          ? GlassSurfaceStyle.solid
          : GlassSurfaceStyle.glass,
      shape: const LiquidRoundedSuperellipse(
        borderRadius: GlassTokens.capsuleRadius,
      ),
      // Reference quality: chips sit inside scrolling content, where the
      // lightweight shader is both cheaper and renders the active tint
      // correctly.
      quality: mode == LiquidGlassMode.off
          ? null
          : mode == LiquidGlassMode.frosted
          ? GlassQuality.minimal
          : LiquidGlassTheme.scrollingContentQuality,
      semanticLabel: label,
      semanticsInMutuallyExclusiveGroup: true,
    );

    if (mode != LiquidGlassMode.off) return pill;
    // "Off" keeps the same capsule with a flat fill and a hairline outline.
    return DecoratedBox(
      decoration: BoxDecoration(
        color: scheme.surfaceContainerLow,
        borderRadius: BorderRadius.circular(GlassTokens.capsuleRadius),
        border: Border.all(color: scheme.outlineVariant),
      ),
      child: pill,
    );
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
    final button = GlassIconButton(
      icon: Icon(icon, color: scheme.onSurface),
      onPressed: onPressed,
      semanticLabel: label,
      size: GlassTokens.iconButtonSize,
      shape: GlassIconButtonShape.roundedSquare,
      borderRadius: GlassTokens.iconButtonRadius,
      color: mode == LiquidGlassMode.off ? scheme.surfaceContainerLow : null,
      surfaceStyle: mode == LiquidGlassMode.off
          ? GlassSurfaceStyle.solid
          : GlassSurfaceStyle.glass,
      quality: mode == LiquidGlassMode.off
          ? null
          : mode == LiquidGlassMode.frosted
          ? GlassQuality.minimal
          : quality,
    );
    if (mode != LiquidGlassMode.off) return button;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: scheme.surfaceContainerLow,
        borderRadius: BorderRadius.circular(GlassTokens.iconButtonRadius),
        border: Border.all(color: scheme.outlineVariant),
      ),
      child: button,
    );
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

class _PlainSegmentedState extends State<_PlainSegmented> {
  void _selectFromDx(double dx, double width) {
    if (widget.options.isEmpty) return;
    final slot = width / widget.options.length;
    final index = (dx / slot).floor().clamp(0, widget.options.length - 1);
    if (index != widget.selectedIndex) widget.onSelected(index);
  }

  @override
  Widget build(BuildContext context) {
    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    final duration = reduceMotion
        ? Duration.zero
        : const Duration(milliseconds: 300);
    return LayoutBuilder(
      builder: (context, constraints) {
        final slotWidth = constraints.maxWidth / widget.options.length;
        final alignment = widget.options.length == 1
            ? Alignment.centerLeft
            : Alignment(
                -1 + 2 * widget.selectedIndex / (widget.options.length - 1),
                0,
              );
        return GestureDetector(
          behavior: HitTestBehavior.opaque,
          onHorizontalDragUpdate: (details) => _selectFromDx(
            details.localPosition.dx,
            constraints.maxWidth,
          ),
          child: GlassSurface(
            mode: widget.mode,
            quality: widget.quality,
            borderRadius: GlassTokens.capsuleRadius,
            child: Padding(
              padding: const EdgeInsets.all(2),
              child: Stack(
                children: [
                  AnimatedAlign(
                    alignment: alignment,
                    duration: duration,
                    curve: Curves.easeOutCubic,
                    child: SizedBox(
                      width: slotWidth - 4,
                      height: double.infinity,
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
                      for (var index = 0; index < widget.options.length; index++)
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
                              onTap: () => widget.onSelected(index),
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
/// `full` / `simplified` use the package's [GlassTabBar] exactly like the
/// reference design: one capsule, a soft tinted indicator and no extra glow.
class AppBottomNavigationBar extends StatelessWidget {
  const AppBottomNavigationBar({
    required this.selectedIndex,
    required this.onSelected,
    required this.mode,
    required this.quality,
    super.key,
  });

  static const _destinations = <(IconData, IconData, String)>[
    (Icons.assignment_outlined, Icons.assignment, 'Приёмка'),
    (Icons.history, Icons.history, 'Журнал'),
    (Icons.bar_chart, Icons.bar_chart, 'Статистика'),
    (Icons.info_outline, Icons.info, 'О тестере'),
  ];

  final int selectedIndex;
  final ValueChanged<int> onSelected;
  final LiquidGlassMode mode;
  final GlassQuality quality;

  @override
  Widget build(BuildContext context) {
    if (mode.usesShader) {
      return GlassTabBar.bottom(
        tabs: const [
          GlassTab(
            icon: Icon(Icons.assignment_outlined),
            activeIcon: Icon(Icons.assignment),
            label: 'Приёмка',
          ),
          GlassTab(icon: Icon(Icons.history), label: 'Журнал'),
          GlassTab(icon: Icon(Icons.bar_chart), label: 'Статистика'),
          GlassTab(icon: Icon(Icons.info_outline), label: 'О тестере'),
        ],
        selectedIndex: selectedIndex,
        onTabSelected: onSelected,
        quality: quality,
        labelFontSize: AppDimens.bottomNavLabelFontSize,
      );
    }

    // `off` keeps the reference capsule shape and metrics: only the surface
    // treatment changes, so switching modes never reflows the layout.
    return _PlainTabBar(
      selectedIndex: selectedIndex,
      onSelected: onSelected,
      mode: mode,
      quality: quality,
    );
  }
}

/// Frosted / opaque bottom bar: the reference layout without the shader.
class _PlainTabBar extends StatelessWidget {
  const _PlainTabBar({
    required this.selectedIndex,
    required this.onSelected,
    required this.mode,
    required this.quality,
  });

  final int selectedIndex;
  final ValueChanged<int> onSelected;
  final LiquidGlassMode mode;
  final GlassQuality quality;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: GlassTokens.barHorizontalPadding,
          vertical: GlassTokens.barVerticalPadding,
        ),
        child: SizedBox(
          height: GlassTokens.barHeight,
          child: GlassSurface(
            mode: mode,
            quality: quality,
            borderRadius: GlassTokens.barRadius,
            shadow: true,
            child: LayoutBuilder(
              builder: (context, constraints) {
                final slotWidth =
                    constraints.maxWidth / AppBottomNavigationBar._destinations.length;
                final alignment = Alignment(
                  -1 +
                      2 *
                          selectedIndex /
                          (AppBottomNavigationBar._destinations.length - 1),
                  0,
                );
                return Stack(
                  children: [
                    AnimatedAlign(
                      alignment: alignment,
                      duration: reduceMotion
                          ? Duration.zero
                          : const Duration(milliseconds: 300),
                      curve: Curves.easeOutCubic,
                      child: SizedBox(
                        width: slotWidth,
                        height: double.infinity,
                        child: Center(
                          child: Container(
                            width: slotWidth - 12,
                            height: GlassTokens.barHeight - 12,
                            decoration: BoxDecoration(
                              color: scheme.primary.withValues(alpha: 0.16),
                              borderRadius: BorderRadius.circular(20),
                            ),
                          ),
                        ),
                      ),
                    ),
                    Row(
                      children: [
                        for (var index = 0;
                            index < AppBottomNavigationBar._destinations.length;
                            index++)
                          Expanded(
                            child: Semantics(
                              button: true,
                              selected: index == selectedIndex,
                              label:
                                  AppBottomNavigationBar._destinations[index].$3,
                              child: InkWell(
                                key: ValueKey(
                                  'bottom-nav-${AppBottomNavigationBar._destinations[index].$3}',
                                ),
                                borderRadius: BorderRadius.circular(20),
                                onTap: () => onSelected(index),
                                child: _PlainTabItem(
                                  icon: index == selectedIndex
                                      ? AppBottomNavigationBar
                                            ._destinations[index]
                                            .$2
                                      : AppBottomNavigationBar
                                            ._destinations[index]
                                            .$1,
                                  label:
                                      AppBottomNavigationBar
                                          ._destinations[index]
                                          .$3,
                                  selected: index == selectedIndex,
                                  color: index == selectedIndex
                                      ? scheme.primary
                                      : scheme.onSurface,
                                ),
                              ),
                            ),
                          ),
                      ],
                    ),
                  ],
                );
              },
            ),
          ),
        ),
      ),
    );
  }
}

class _PlainTabItem extends StatelessWidget {
  const _PlainTabItem({
    required this.icon,
    required this.label,
    required this.selected,
    required this.color,
  });

  final IconData icon;
  final String label;
  final bool selected;
  final Color color;

  @override
  Widget build(BuildContext context) => Column(
    mainAxisAlignment: MainAxisAlignment.center,
    children: [
      Icon(icon, size: AppDimens.bottomNavIconSize, color: color),
      const SizedBox(height: AppDimens.bottomNavIconLabelGap),
      Text(
        label,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: TextStyle(
          color: color,
          fontSize: AppDimens.bottomNavLabelFontSize,
          fontWeight: selected
              ? FontWeight.w700
              : AppDimens.controlFontWeight,
        ),
      ),
    ],
  );
}
