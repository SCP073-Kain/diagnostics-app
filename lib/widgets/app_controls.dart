import 'package:material_ui/material_ui.dart';
import 'package:liquid_glass_widgets/liquid_glass_widgets.dart';

import '../theme/app_dimens.dart';
import '../theme/liquid_glass_theme.dart';
import 'app_motion.dart';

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
    this.style = GlassButtonStyle.filled,
    this.showBorder = true,
    this.useOwnLayer = false,
    this.alignment = Alignment.center,
    this.semanticLabel,
    this.glass = false,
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
  final GlassButtonStyle style;
  final bool showBorder;
  final bool useOwnLayer;
  final AlignmentGeometry alignment;
  final String? semanticLabel;

  /// Opts this control into a real glass surface.
  ///
  /// Glass is reserved for panels, the header, sheets and the few active
  /// elements that must stand out. Ordinary controls (chips, segmented
  /// indicators, list rows) use a plain fill with the same geometry: a
  /// backdrop blur behind every one of them is what makes scrolling and
  /// answering questions expensive on mid-range phones.
  final bool glass;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final fill =
        solidColor ??
        (selected ? scheme.secondaryContainer : scheme.surfaceContainerHigh);
    final foreground =
        foregroundColor ??
        (selected ? scheme.onSecondaryContainer : scheme.onSurfaceVariant);
    final selectedDecoration = selected
        ? BoxDecoration(
            borderRadius: borderRadius,
            border: Border.all(
              color: foreground.withValues(alpha: 0.9),
              width: AppDimens.selectedBorderWidth,
            ),
            boxShadow: [
              BoxShadow(
                color: fill.withValues(alpha: 0.34),
                blurRadius: AppDimens.selectionGlowBlur,
                spreadRadius: 1,
              ),
            ],
          )
        : const BoxDecoration();
    final content = Padding(
      padding: padding,
      child: IconTheme.merge(
        data: IconThemeData(color: foreground),
        child: DefaultTextStyle.merge(
          style: TextStyle(color: foreground),
          child: child,
        ),
      ),
    );

    if (glass && mode != LiquidGlassMode.off) {
      return AppPressScale(
        enabled: onPressed != null,
        child: DecoratedBox(
          decoration: selectedDecoration,
          child: GlassButton.custom(
            label: semanticLabel ?? '',
            onTap: onPressed ?? () {},
            enabled: onPressed != null,
            width: width,
            height: height,
            shape: LiquidRoundedSuperellipse(
              borderRadius: borderRadius.topLeft.x,
            ),
            style: style,
            surfaceStyle: GlassSurfaceStyle.glass,
            tintColor: tintColor,
            quality: quality,
            useOwnLayer: useOwnLayer,
            interactionScale: 1,
            stretch: 0,
            alignment: alignment,
            isSelected: selected,
            child: content,
          ),
        ),
      );
    }

    final shape = RoundedRectangleBorder(
      borderRadius: borderRadius,
      side: showBorder || selected
          ? BorderSide(
              color: selected
                  ? foreground.withValues(alpha: 0.9)
                  : scheme.outlineVariant,
              width: selected ? AppDimens.selectedBorderWidth : 1,
            )
          : BorderSide.none,
    );
    return AppPressScale(
      enabled: onPressed != null,
      child: Semantics(
        button: true,
        selected: selected,
        label: semanticLabel,
        child: DecoratedBox(
          decoration: selectedDecoration,
          child: Material(
            color: fill,
            shape: shape,
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              onTap: onPressed,
              borderRadius: borderRadius,
              child: SizedBox(
                width: width,
                height: height,
                child: Align(
                  alignment: alignment,
                  widthFactor: width == null ? 1 : null,
                  child: content,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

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
    final foreground = selected ? scheme.onPrimary : scheme.onSurfaceVariant;
    return AppSurfaceButton(
      mode: mode,
      quality: quality,
      width: width,
      height: AppDimens.controlHeight,
      borderRadius: BorderRadius.circular(AppDimens.controlRadius),
      padding: AppDimens.controlPadding,
      onPressed: onPressed,
      selected: selected,
      solidColor: selected ? scheme.primary : scheme.surfaceContainerHighest,
      tintColor: selected ? scheme.primary.withValues(alpha: 0.82) : null,
      foregroundColor: foreground,
      style: selected ? GlassButtonStyle.prominent : GlassButtonStyle.filled,
      semanticLabel: label,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (leading != null) ...[
            IconTheme.merge(
              data: IconThemeData(size: AppDimens.iconSize, color: foreground),
              child: DefaultTextStyle.merge(
                style: TextStyle(
                  color: foreground,
                  fontSize: AppDimens.iconSize,
                ),
                child: leading!,
              ),
            ),
            const SizedBox(width: 6),
          ],
          Flexible(
            child: Text(
              label,
              maxLines: 1,
              softWrap: false,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontSize: AppDimens.controlFontSize,
                fontWeight: AppDimens.controlFontWeight,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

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
    return AppSurfaceButton(
      mode: mode,
      quality: quality,
      width: AppDimens.headerActionSize,
      height: AppDimens.headerActionSize,
      borderRadius: BorderRadius.circular(AppDimens.headerActionRadius),
      onPressed: onPressed,
      padding: EdgeInsets.zero,
      solidColor: scheme.surfaceContainerHigh,
      foregroundColor: scheme.onSurface,
      semanticLabel: label,
      child: Icon(icon, size: AppDimens.iconSize),
    );
  }
}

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
  final String? selectedValue;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final selectedFill = selectedValue == null
        ? scheme.secondaryContainer
        : LiquidGlassTheme.answerBackground(selectedValue!, theme.brightness);
    final selectedForeground = selectedValue == null
        ? scheme.onSecondaryContainer
        : LiquidGlassTheme.answerForeground(selectedValue!, theme.brightness);
    final animationDuration = MediaQuery.disableAnimationsOf(context)
        ? Duration.zero
        : const Duration(milliseconds: 300);
    final statusIcons = {
      'да': Icons.check_rounded,
      'нет': Icons.close_rounded,
      'не проверено': Icons.remove_rounded,
      'не замерено': Icons.remove_rounded,
      'не замерялся': Icons.remove_rounded,
    };

    return LayoutBuilder(
      builder: (context, constraints) {
        final slotWidth = constraints.maxWidth / options.length;
        final indicatorAlignment = options.length == 1
            ? Alignment.centerLeft
            : Alignment(-1 + 2 * selectedIndex / (options.length - 1), 0);
        return SizedBox(
          height: AppDimens.segmentedHeight,
          child: Stack(
            children: [
              AnimatedAlign(
                alignment: indicatorAlignment,
                duration: animationDuration,
                curve: Curves.easeOutCubic,
                child: IgnorePointer(
                  child: ExcludeSemantics(
                    child: AppSurfaceButton(
                      mode: mode,
                      quality: quality,
                      width: slotWidth - AppDimens.segmentedGap,
                      height: AppDimens.segmentedHeight,
                      borderRadius: BorderRadius.circular(
                        AppDimens.segmentedRadius,
                      ),
                      padding: EdgeInsets.zero,
                      selected: true,
                      solidColor: selectedFill,
                      tintColor: selectedFill.withValues(alpha: 0.9),
                      foregroundColor: selectedForeground,
                      showBorder: false,
                      style: GlassButtonStyle.filled,
                      semanticLabel: '',
                      onPressed: null,
                      child: const SizedBox.expand(),
                    ),
                  ),
                ),
              ),
              Row(
                children: [
                  for (var index = 0; index < options.length; index++)
                    Expanded(
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: AppDimens.segmentedGap / 2,
                        ),
                        child: AppPressScale(
                          child: Semantics(
                            button: true,
                            selected: index == selectedIndex,
                            label: options[index],
                            child: InkWell(
                              key: ValueKey('segment-$index-${options[index]}'),
                              onTap: () => onSelected(index),
                              borderRadius: BorderRadius.circular(
                                AppDimens.segmentedRadius,
                              ),
                              child: SizedBox(
                                height: AppDimens.segmentedHeight,
                                child: Center(
                                  child: selectedValue == null
                                      ? Text(
                                          options[index],
                                          maxLines: 1,
                                          softWrap: false,
                                          overflow: TextOverflow.ellipsis,
                                          textAlign: TextAlign.center,
                                          style: TextStyle(
                                            color: index == selectedIndex
                                                ? selectedForeground
                                                : LiquidGlassTheme.mutedForeground(
                                                    theme.brightness,
                                                  ),
                                            fontSize:
                                                AppDimens.segmentedFontSize,
                                            fontWeight: index == selectedIndex
                                                ? FontWeight.w700
                                                : AppDimens.controlFontWeight,
                                          ),
                                        )
                                      : Row(
                                          mainAxisSize: MainAxisSize.min,
                                          children: [
                                            Icon(
                                              statusIcons[options[index]
                                                      .toLowerCase()] ??
                                                  Icons.remove_rounded,
                                              size: AppDimens.answerIconSize,
                                              color: index == selectedIndex
                                                  ? selectedForeground
                                                  : Colors.transparent,
                                            ),
                                            const SizedBox(width: 3),
                                            Flexible(
                                              child: Text(
                                                options[index],
                                                maxLines: 1,
                                                softWrap: false,
                                                overflow: TextOverflow.ellipsis,
                                                textAlign: TextAlign.center,
                                                style: TextStyle(
                                                  color: index == selectedIndex
                                                      ? selectedForeground
                                                      : LiquidGlassTheme.mutedForeground(
                                                          theme.brightness,
                                                        ),
                                                  fontSize: AppDimens
                                                      .segmentedFontSize,
                                                  fontWeight:
                                                      index == selectedIndex
                                                      ? FontWeight.w700
                                                      : AppDimens
                                                            .controlFontWeight,
                                                ),
                                              ),
                                            ),
                                          ],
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
            ],
          ),
        );
      },
    );
  }
}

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
    final scheme = Theme.of(context).colorScheme;
    final content = Padding(
      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 4),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final slotWidth = constraints.maxWidth / _destinations.length;
          final animationDuration = MediaQuery.disableAnimationsOf(context)
              ? Duration.zero
              : const Duration(milliseconds: 300);
          final indicatorAlignment = Alignment(
            -1 + 2 * selectedIndex / (_destinations.length - 1),
            0,
          );
          return SizedBox(
            height: AppDimens.bottomNavItemHeight,
            child: Stack(
              children: [
                AnimatedAlign(
                  alignment: indicatorAlignment,
                  duration: animationDuration,
                  curve: Curves.easeOutCubic,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 2),
                    child: IgnorePointer(
                      child: ExcludeSemantics(
                        child: AppSurfaceButton(
                          mode: mode,
                          quality: quality,
                          width: slotWidth - 4,
                          height: AppDimens.bottomNavItemHeight,
                          borderRadius: BorderRadius.circular(
                            AppDimens.bottomNavItemRadius,
                          ),
                          padding: EdgeInsets.zero,
                          selected: true,
                          // The active tab pill is one of the few "active
                          // elements" that keeps a real glass surface.
                          glass: true,
                          solidColor: scheme.primary,
                          tintColor: scheme.primary.withValues(alpha: 0.82),
                          foregroundColor: scheme.onPrimary,
                          style: GlassButtonStyle.prominent,
                          showBorder: false,
                          onPressed: null,
                          semanticLabel: '',
                          child: const SizedBox.expand(),
                        ),
                      ),
                    ),
                  ),
                ),
                Row(
                  children: [
                    for (var index = 0; index < _destinations.length; index++)
                      Expanded(
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 2),
                          child: AppPressScale(
                            child: Semantics(
                              button: true,
                              selected: index == selectedIndex,
                              label: _destinations[index].$3,
                              child: InkWell(
                                key: ValueKey(
                                  'bottom-nav-${_destinations[index].$3}',
                                ),
                                onTap: () => onSelected(index),
                                borderRadius: BorderRadius.circular(
                                  AppDimens.bottomNavItemRadius,
                                ),
                                child: SizedBox(
                                  height: AppDimens.bottomNavItemHeight,
                                  child: Column(
                                    mainAxisAlignment: MainAxisAlignment.center,
                                    children: [
                                      Icon(
                                        index == selectedIndex
                                            ? _destinations[index].$2
                                            : _destinations[index].$1,
                                        size: AppDimens.bottomNavIconSize,
                                        color: index == selectedIndex
                                            ? scheme.onPrimary
                                            : scheme.onSurfaceVariant,
                                      ),
                                      const SizedBox(
                                        height: AppDimens.bottomNavIconLabelGap,
                                      ),
                                      Text(
                                        _destinations[index].$3,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: TextStyle(
                                          color: index == selectedIndex
                                              ? scheme.onPrimary
                                              : scheme.onSurfaceVariant,
                                          fontSize:
                                              AppDimens.bottomNavLabelFontSize,
                                          fontWeight:
                                              AppDimens.controlFontWeight,
                                        ),
                                      ),
                                    ],
                                  ),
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
          );
        },
      ),
    );

    final bar = mode == LiquidGlassMode.off
        ? Material(
            color: scheme.surfaceContainerLow,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(AppDimens.bottomBarRadius),
              side: BorderSide(color: scheme.outlineVariant),
            ),
            child: content,
          )
        : GlassContainer(
            padding: EdgeInsets.zero,
            shape: const LiquidRoundedSuperellipse(
              borderRadius: AppDimens.bottomBarRadius,
            ),
            useOwnLayer: true,
            quality: quality,
            clipBehavior: Clip.antiAlias,
            allowElevation: true,
            child: content,
          );
    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: AppDimens.bottomBarHorizontalInset,
          vertical: AppDimens.bottomBarVerticalInset,
        ),
        child: SizedBox(height: AppDimens.bottomBarSurfaceHeight, child: bar),
      ),
    );
  }
}
