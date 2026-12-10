import 'package:liquid_glass_widgets/liquid_glass_widgets.dart';
import 'package:material_ui/material_ui.dart';

import '../theme/liquid_glass_theme.dart';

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
    if (!enabled) return child;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final rim = isDark ? LiquidGlassTheme.darkRim : LiquidGlassTheme.lightRim;
    return DecoratedBox(
      decoration: BoxDecoration(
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
      ),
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
    required this.quality,
    required this.onPressed,
    super.key,
  });

  final IconData icon;
  final IconData selectedIcon;
  final String label;
  final bool selected;
  final GlassQuality quality;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final foreground = selected ? scheme.onPrimary : scheme.onSurfaceVariant;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
      child: GlassButton.custom(
        label: label,
        onTap: onPressed,
        width: 92,
        height: 68,
        shape: const LiquidRoundedSuperellipse(borderRadius: 18),
        style: selected ? GlassButtonStyle.prominent : GlassButtonStyle.filled,
        surfaceStyle: GlassSurfaceStyle.glass,
        tintColor: selected ? scheme.primary.withValues(alpha: 0.82) : null,
        quality: quality,
        useOwnLayer: true,
        isSelected: selected,
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(selected ? selectedIcon : icon, size: 19, color: foreground),
            const SizedBox(height: 4),
            Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: Theme.of(context).textTheme.labelSmall?.copyWith(
                color: foreground,
                fontSize: 11,
                fontWeight: selected ? FontWeight.w700 : FontWeight.w600,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
