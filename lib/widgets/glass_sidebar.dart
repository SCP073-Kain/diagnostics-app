import 'package:liquid_glass_widgets/liquid_glass_widgets.dart';
import 'package:material_ui/material_ui.dart';

import '../theme/app_dimens.dart';
import '../theme/liquid_glass_theme.dart';
import 'app_controls.dart';
import 'glass_surface.dart';

class GlassSidebar extends StatelessWidget {
  const GlassSidebar({
    required this.child,
    required this.mode,
    required this.quality,
    required this.vertical,
    super.key,
  });

  final Widget child;
  final LiquidGlassMode mode;
  final GlassQuality quality;
  final bool vertical;

  @override
  Widget build(BuildContext context) => GlassSurface(
    mode: mode,
    quality: quality,
    borderRadius: LiquidGlassTheme.sidebarRadius,
    clipBehavior: Clip.antiAlias,
    shadow: true,
    child: SizedBox(
      width: vertical ? LiquidGlassTheme.sidebarWidth : null,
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
    // One structure for every mode: the selected pill carries the same primary
    // tint (and onPrimary content), unselected pills stay glass through the
    // shared surface. Only the glass treatment differs — never the layout,
    // sizes, icon/label colors or the pill shape.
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
        solidColor: selected ? scheme.primary : null,
        tintColor: selected ? scheme.primary.withValues(alpha: 0.82) : null,
        foregroundColor: foreground,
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
