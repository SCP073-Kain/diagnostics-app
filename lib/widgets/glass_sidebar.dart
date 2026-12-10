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
