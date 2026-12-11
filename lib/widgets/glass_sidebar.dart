import 'package:liquid_glass_widgets/liquid_glass_widgets.dart';
import 'package:material_ui/material_ui.dart';

import '../theme/app_dimens.dart';
import '../theme/liquid_glass_theme.dart';
import 'app_controls.dart';

class GlassSidebar extends StatelessWidget {
  const GlassSidebar({
    required this.child,
    required this.enabled,
    required this.quality,
    required this.vertical,
    super.key,
  });

  final Widget child;
  final bool enabled;
  final GlassQuality quality;
  final bool vertical;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final rim = isDark ? LiquidGlassTheme.darkRim : LiquidGlassTheme.lightRim;
    final shellDecoration = BoxDecoration(
      borderRadius: BorderRadius.circular(LiquidGlassTheme.sidebarRadius),
      boxShadow: [
        BoxShadow(
          color: isDark
              ? LiquidGlassTheme.darkPanelShadow
              : LiquidGlassTheme.lightPanelShadow,
          blurRadius: 24,
          offset: const Offset(0, 8),
        ),
      ],
    );
    if (!enabled) {
      return DecoratedBox(
        decoration: shellDecoration,
        child: Material(
          color: Theme.of(context).colorScheme.surfaceContainerLow,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(LiquidGlassTheme.sidebarRadius),
            side: BorderSide(
              color: Theme.of(context).colorScheme.outlineVariant,
            ),
          ),
          clipBehavior: Clip.antiAlias,
          child: SizedBox(
            width: vertical ? LiquidGlassTheme.sidebarWidth : null,
            child: child,
          ),
        ),
      );
    }

    return DecoratedBox(
      decoration: shellDecoration,
      child: GlassContainer(
        width: vertical ? LiquidGlassTheme.sidebarWidth : null,
        padding: EdgeInsets.zero,
        shape: const LiquidRoundedSuperellipse(
          borderRadius: LiquidGlassTheme.sidebarRadius,
        ),
        useOwnLayer: true,
        quality: quality,
        clipBehavior: Clip.antiAlias,
        allowElevation: true,
        child: Stack(
          children: [
            child,
            Positioned.fill(
              child: IgnorePointer(
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(
                      LiquidGlassTheme.sidebarRadius,
                    ),
                    border: Border.all(color: rim, width: 0.75),
                  ),
                ),
              ),
            ),
            Positioned(
              top: 0,
              left: LiquidGlassTheme.sidebarRadius,
              right: LiquidGlassTheme.sidebarRadius,
              child: IgnorePointer(
                child: Container(
                  height: 1,
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      colors: [
                        Colors.transparent,
                        rim,
                        rim,
                        Colors.transparent,
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class GlassSidebarDestination extends StatelessWidget {
  const GlassSidebarDestination({
    required this.icon,
    required this.selectedIcon,
    required this.label,
    required this.selected,
    required this.mode,
    required this.quality,
    required this.onPressed,
    super.key,
  });

  final IconData icon;
  final IconData selectedIcon;
  final String label;
  final bool selected;
  final LiquidGlassMode mode;
  final GlassQuality quality;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final foreground = selected ? scheme.onPrimary : scheme.onSurfaceVariant;
    return Padding(
      padding: AppDimens.sidebarItemMargin,
      child: AppSurfaceButton(
        mode: mode,
        quality: quality,
        width: AppDimens.sidebarItemWidth,
        height: AppDimens.sidebarItemHeight,
        borderRadius: BorderRadius.circular(AppDimens.sidebarItemRadius),
        padding: EdgeInsets.zero,
        onPressed: onPressed,
        selected: selected,
        // The sidebar is a panel, so its destinations keep a glass surface;
        // they are static and therefore cached in their own layers.
        glass: true,
        solidColor: selected ? scheme.primary : scheme.surfaceContainerLow,
        tintColor: selected ? scheme.primary.withValues(alpha: 0.82) : null,
        foregroundColor: foreground,
        style: selected ? GlassButtonStyle.prominent : GlassButtonStyle.filled,
        useOwnLayer: true,
        semanticLabel: label,
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(selected ? selectedIcon : icon, size: AppDimens.iconSize),
            const SizedBox(height: 4),
            Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontSize: AppDimens.sidebarLabelFontSize,
                fontWeight: AppDimens.controlFontWeight,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
