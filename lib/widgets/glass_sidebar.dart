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
    return GlassContainer.card(
      width: vertical ? LiquidGlassTheme.sidebarWidth : null,
      padding: EdgeInsets.zero,
      shape: const LiquidRoundedSuperellipse(
        borderRadius: LiquidGlassTheme.sidebarRadius,
      ),
      quality: quality,
      clipBehavior: Clip.antiAlias,
      child: child,
    );
  }
}
