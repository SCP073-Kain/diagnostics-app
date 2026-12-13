import 'package:liquid_glass_widgets/liquid_glass_widgets.dart';
import 'package:material_ui/material_ui.dart';

import '../theme/app_dimens.dart';
import '../theme/liquid_glass_theme.dart';
import 'app_controls.dart';
import 'glass_surface.dart';

/// Sidebar / rail panel.
///
/// The panel is resolved by [GlassSurface] like every other glass surface, so
/// all four modes look the same here as in the rest of the app: the shader
/// glass keeps its refraction, frosted gets the dense backing that keeps the
/// labels readable, and "off" falls back to an opaque surface.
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
  Widget build(BuildContext context) {
    return SizedBox(
      width: vertical ? LiquidGlassTheme.sidebarWidth : null,
      child: GlassSurface(
        mode: mode,
        quality: quality,
        borderRadius: LiquidGlassTheme.sidebarRadius,
        shadow: true,
        child: child,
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
    // Only the matte mode fills the selected item with the solid accent. The
    // shader glass paints its own light surface and the opaque mode keeps the
    // neutral fill, so their labels follow the theme instead of the accent.
    final foreground = selected
        ? mode == LiquidGlassMode.frosted
              ? scheme.onPrimary
              : LiquidGlassTheme.foreground(Theme.of(context).brightness)
        : scheme.onSurfaceVariant;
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
        solidColor: selected ? scheme.primary : scheme.surfaceContainerLow,
        // The shader glass draws its own selected state; the matte and opaque
        // surfaces need a solid accent, otherwise the white label sits on a
        // translucent tint and disappears on light wallpapers.
        tintColor: selected
            ? mode.usesShader
                  ? scheme.primary.withValues(alpha: 0.82)
                  : scheme.primary
            : null,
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
