import 'package:liquid_glass_widgets/liquid_glass_widgets.dart';
import 'package:material_ui/material_ui.dart';

import '../theme/app_dimens.dart';
import '../theme/app_theme_colors.dart';
import '../theme/liquid_glass_theme.dart';
import 'app_controls.dart';
import 'glass_surface.dart';

class GlassSidebar extends StatelessWidget {
  const GlassSidebar({
    required this.child,
    required this.mode,
    required this.quality,
    required this.vertical,
    this.width,
    super.key,
  });

  final Widget child;
  final LiquidGlassMode mode;
  final GlassQuality quality;
  final bool vertical;
  final double? width;

  @override
  Widget build(BuildContext context) => GlassSurface(
    mode: mode,
    quality: quality,
    borderRadius: LiquidGlassTheme.sidebarRadius,
    clipBehavior: Clip.antiAlias,
    shadow: true,
    child: SizedBox(
      width: width ?? (vertical ? LiquidGlassTheme.sidebarWidth : null),
      child: child,
    ),
  );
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
    this.compact = false,
    super.key,
  });

  final IconData icon;
  final IconData selectedIcon;
  final String label;
  final bool selected;
  final LiquidGlassMode mode;
  final GlassQuality quality;
  final VoidCallback onPressed;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final tokens = AppThemeColors.of(context);
    // One pair of theme tokens for the active pill in light and dark: the
    // accent fill with its on-accent content, and the muted foreground for
    // inactive destinations. Never a per-brightness branch.
    final foreground = selected
        ? tokens.navActiveForeground
        : tokens.navInactiveForeground;
    // One structure for every mode: the selected pill carries the same primary
    // tint (and onPrimary content), unselected pills stay glass through the
    // shared surface. Only the glass treatment differs — never the layout,
    // sizes, icon/label colors or the pill shape.
    return Padding(
      padding: AppDimens.sidebarItemMargin,
      child: AppSurfaceButton(
        mode: mode,
        quality: quality,
        width: compact
            ? AppDimens.sidebarRailItemWidth
            : AppDimens.sidebarItemWidth,
        height: compact
            ? AppDimens.sidebarRailItemHeight
            : AppDimens.sidebarItemHeight,
        borderRadius: BorderRadius.circular(AppDimens.sidebarItemRadius),
        padding: EdgeInsets.zero,
        onPressed: onPressed,
        selected: selected,
        solidColor: selected ? tokens.navActiveBackground : null,
        tintColor: selected
            ? tokens.navActiveBackground.withValues(alpha: 0.82)
            : null,
        foregroundColor: foreground,
        useOwnLayer: true,
        semanticLabel: label,
        child: compact
            ? Center(
                child: Icon(
                  selected ? selectedIcon : icon,
                  size: AppDimens.iconSize,
                ),
              )
            : Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(
                    selected ? selectedIcon : icon,
                    size: AppDimens.iconSize,
                  ),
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
