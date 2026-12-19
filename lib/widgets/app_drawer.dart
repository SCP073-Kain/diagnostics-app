import 'package:flutter/services.dart';
import 'package:flutter/foundation.dart' show defaultTargetPlatform;

import 'package:liquid_glass_widgets/liquid_glass_widgets.dart' hide GlassStyle;
import 'package:material_ui/material_ui.dart';

import '../theme/app_accessibility.dart';
import '../theme/app_dimens.dart';
import '../theme/glass_tokens.dart' show GlassStyle;
import '../theme/design_tokens.dart';
import '../theme/liquid_glass_theme.dart';
import '../ui/motion/motion.dart';
import 'app_controls.dart';
import 'glass_surface.dart';

/// One destination row of the navigation drawer.
class AppDrawerDestination {
  const AppDrawerDestination({
    required this.key,
    required this.icon,
    required this.selectedIcon,
    required this.label,
    required this.selected,
  });

  /// Stable identifier ('intake', 'device', …) reused in ValueKeys so
  /// tests and the screenshot harness can tap rows without localized text.
  final String key;
  final IconData icon;
  final IconData selectedIcon;
  final String label;
  final bool selected;
}

/// Opens the sliding side navigation drawer (narrow layout).
///
/// The panel hangs from the top, directly under the hamburger that opened
/// it, and appears as a stagger: the container fades in with a slight
/// scale-up from its top-left corner while the destination rows appear one
/// by one, top to bottom — each row fades and slides up a few pixels.
/// Closing plays the same animation in reverse, so the rows leave bottom
/// to top without a jump. Reduced motion swaps the stagger for a fast
/// cross-fade. The route closes on a tap anywhere outside the panel (the
/// barrier, including the collapsed bottom-bar bubble), on Escape (desktop)
/// and on the system back gesture (Android) — the last two pop the route.
Future<void> showAppDrawer(
  BuildContext context, {
  required List<AppDrawerDestination> destinations,
  required ValueChanged<int> onSelected,
}) {
  final reduce =
      AppAccessibility.reduceMotionOf(context) ||
      MediaQuery.disableAnimationsOf(context);
  // The stagger budget: every row starts one [MotionDurations.stagger] step
  // after the row above it and takes [MotionDurations.normal] to settle; the
  // route duration equals the last row's end, so the reverse pop mirrors the
  // entrance and the rows leave bottom to top.
  final staggerTotal =
      MotionDurations.staggerDelay(destinations.length - 1) +
      MotionDurations.normal;
  return showGeneralDialog<void>(
    context: context,
    barrierDismissible: true,
    barrierLabel: MaterialLocalizations.of(context).modalBarrierDismissLabel,
    barrierColor: AppTokens.scrim(Theme.of(context).brightness),
    transitionDuration: AppTokens.duration(
      context,
      reduce ? MotionDurations.fast : staggerTotal,
    ),
    pageBuilder: (context, animation, secondaryAnimation) =>
        const SizedBox.shrink(),
    transitionBuilder: (context, animation, secondaryAnimation, child) {
      // The panel hangs from the top, directly under the hamburger that
      // opened it (status bar + capsule top gap + capsule height + an 8 px
      // gap), so the reveal reads as the menu growing out of the button.
      Widget panel = SafeArea(
        child: Align(
          alignment: Alignment.topLeft,
          child: Padding(
            padding: const EdgeInsets.only(
              left: LiquidGlassTheme.sidebarInset,
              top:
                  AppDimens.headerCapsuleTopGap +
                  AppDimens.headerCapsuleHeight +
                  AppTokens.space2,
            ),
            child: _AppDrawerPanel(
              destinations: destinations,
              onSelected: onSelected,
              animation: animation,
              stagger: !reduce,
            ),
          ),
        ),
      );
      if (reduce) {
        return FadeTransition(
          opacity: CurvedAnimation(
            parent: animation,
            curve: AppTokens.easeMove,
          ),
          child: panel,
        );
      }
      // The container fades in with a slight scale-up from its top-left
      // corner; the rows stagger inside it (_StaggeredItem). The route's
      // reverse plays both backwards: the rows leave bottom to top.
      final curved = CurvedAnimation(
        parent: animation,
        curve: MotionCurves.enter,
      );
      return FadeTransition(
        opacity: curved,
        child: ScaleTransition(
          scale: Tween<double>(begin: 0.95, end: 1).animate(curved),
          alignment: Alignment.topLeft,
          child: panel,
        ),
      );
    },
  );
}

/// The glass drawer panel: the sidebar surface at [LiquidGlassTheme]
/// geometry with one destination row per navigation section.
class _AppDrawerPanel extends StatelessWidget {
  const _AppDrawerPanel({
    required this.destinations,
    required this.onSelected,
    required this.animation,
    required this.stagger,
  });

  final List<AppDrawerDestination> destinations;
  final ValueChanged<int> onSelected;
  final Animation<double> animation;

  /// False under reduced motion: the rows share the panel's cross-fade
  /// instead of their own stagger.
  final bool stagger;

  @override
  Widget build(BuildContext context) {
    final mode = GlassModeScope.of(context);
    final quality = LiquidGlassTheme.maxQuality(mode, defaultTargetPlatform);
    return CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.escape): () =>
            Navigator.of(context).pop(),
      },
      child: Focus(
        autofocus: true,
        child: GlassSurface(
          key: const ValueKey('drawer-panel'),
          mode: mode,
          quality: quality,
          borderRadius: LiquidGlassTheme.sidebarRadius,
          clipBehavior: Clip.antiAlias,
          shadow: true,
          panel: true,
          child: SizedBox(
            width: AppDimens.drawerWidth,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (var index = 0; index < destinations.length; index++)
                  _StaggeredItem(
                    animation: animation,
                    index: index,
                    count: destinations.length,
                    enabled: stagger,
                    child: _AppDrawerTile(
                      key: ValueKey('drawer-${destinations[index].key}'),
                      destination: destinations[index],
                      mode: mode,
                      quality: quality,
                      onPressed: () => onSelected(index),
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

/// One destination row: the sidebar pill laid out horizontally. The selected
/// row carries the same primary tint as the sidebar destination.
class _AppDrawerTile extends StatelessWidget {
  const _AppDrawerTile({
    required this.destination,
    required this.mode,
    required this.quality,
    required this.onPressed,
    super.key,
  });

  final AppDrawerDestination destination;
  final LiquidGlassMode mode;
  final GlassQuality quality;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final selected = destination.selected;
    final foreground = selected ? scheme.onPrimary : scheme.onSurfaceVariant;
    return Padding(
      padding: AppDimens.sidebarItemMargin,
      child: AppSurfaceButton(
        mode: mode,
        quality: quality,
        width: AppDimens.drawerWidth - AppDimens.sidebarItemMargin.horizontal,
        height: AppDimens.drawerItemHeight,
        borderRadius: BorderRadius.circular(AppDimens.sidebarItemRadius),
        onPressed: onPressed,
        selected: selected,
        solidColor: selected ? scheme.primary : null,
        tintColor: selected
            ? scheme.primary.withValues(alpha: GlassStyle.selectedTintOpacity)
            : null,
        foregroundColor: foreground,
        useOwnLayer: true,
        semanticLabel: destination.label,
        child: Row(
          children: [
            const SizedBox(width: AppTokens.space4),
            Icon(
              selected ? destination.selectedIcon : destination.icon,
              size: AppDimens.iconSize,
              color: foreground,
            ),
            const SizedBox(width: AppTokens.space3),
            Expanded(
              child: Text(
                destination.label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: AppDimens.controlFontSize,
                  fontWeight: AppDimens.controlFontWeight,
                  color: foreground,
                ),
              ),
            ),
            const SizedBox(width: AppTokens.space4),
          ],
        ),
      ),
    );
  }
}

/// One destination row's entrance: it fades in and slides up a few pixels
/// after the rows above it — one [MotionDurations.stagger] step per row,
/// [MotionDurations.normal] per row, [MotionCurves.enter] easing. With
/// [enabled] off (reduced motion) the row just shares the panel fade. The
/// route's reverse plays the intervals backwards, so the rows leave bottom
/// to top.
class _StaggeredItem extends StatelessWidget {
  const _StaggeredItem({
    required this.animation,
    required this.index,
    required this.count,
    required this.enabled,
    required this.child,
  });

  final Animation<double> animation;
  final int index;
  final int count;
  final bool enabled;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    if (!enabled) return child;
    final totalMs =
        MotionDurations.staggerDelay(count - 1).inMilliseconds +
        MotionDurations.normal.inMilliseconds;
    final start = MotionDurations.staggerDelay(index).inMilliseconds / totalMs;
    final end = start + MotionDurations.normal.inMilliseconds / totalMs;
    final slide = CurvedAnimation(
      parent: animation,
      curve: Interval(start, end, curve: MotionCurves.enter),
    );
    return FadeTransition(
      opacity: slide,
      child: SlideTransition(
        // ~10 px of the 52 px row: enough to read as a step, not a jump.
        position: Tween<Offset>(
          begin: const Offset(0, 0.2),
          end: Offset.zero,
        ).animate(slide),
        child: child,
      ),
    );
  }
}
