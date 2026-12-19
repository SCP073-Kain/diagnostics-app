import 'package:flutter/services.dart';
import 'package:flutter/foundation.dart' show defaultTargetPlatform;
import 'dart:ui' as ui;

import 'package:liquid_glass_widgets/liquid_glass_widgets.dart';
import 'package:material_ui/material_ui.dart';

import '../theme/app_accessibility.dart';
import '../theme/app_dimens.dart';
import '../theme/design_tokens.dart';
import '../theme/liquid_glass_theme.dart';
import '../ui/motion/motion.dart';
import 'app_controls.dart';
import 'glass_surface.dart';
import 'theme_reveal.dart';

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
/// When the caller supplies a [snapshot] of the pre-open look and the
/// [revealOrigin] (the hamburger button center, in window coordinates), the
/// panel is revealed Telegram-style: the route paints the snapshot over
/// itself and a circle expanding from the button shows the drawer beneath —
/// the same motion as the theme switch, started from the control that was
/// tapped, and the panel itself hangs from the top right under that button.
/// Closing plays the route animation in reverse, so the circle
/// shrinks back into the button: the open and close paths are symmetric.
/// Without a snapshot (capture failed) the glass panel slides in from the
/// left over an [AppTokens.scrim]; reduced motion swaps both for a fast
/// cross-fade. The route closes on a tap anywhere outside the panel (the
/// barrier, including the collapsed bottom-bar bubble), on Escape (desktop)
/// and on the system back gesture (Android) — the last two pop the route.
Future<void> showAppDrawer(
  BuildContext context, {
  required List<AppDrawerDestination> destinations,
  required ValueChanged<int> onSelected,
  ui.Image? snapshot,
  Offset? revealOrigin,
}) {
  final reduce =
      AppAccessibility.reduceMotionOf(context) ||
      MediaQuery.disableAnimationsOf(context);
  // Final locals: the transition builder reads them inside closures, so the
  // null promotion must survive the capture.
  final snapshotImage = snapshot;
  final origin = revealOrigin;
  final reveal = snapshotImage != null && origin != null && !reduce;
  return showGeneralDialog<void>(
    context: context,
    barrierDismissible: true,
    barrierLabel: MaterialLocalizations.of(context).modalBarrierDismissLabel,
    barrierColor: AppTokens.scrim(Theme.of(context).brightness),
    transitionDuration: AppTokens.duration(
      context,
      reduce ? MotionDurations.fast : MotionDurations.slow,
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
            ),
          ),
        ),
      );
      if (reveal) {
        // The panel and the barrier are already in place; the snapshot of
        // the pre-open look covers them and the expanding circle peels it
        // away from the button. The route's own animation drives the circle,
        // so popping (barrier tap, Escape, back) reverses it symmetrically.
        final curved = CurvedAnimation(parent: animation, curve: MotionCurves.enter);
        return Stack(
          children: [
            panel,
            AnimatedBuilder(
              animation: curved,
              builder: (context, _) {
                if (animation.status == AnimationStatus.completed) {
                  return const SizedBox.shrink();
                }
                return CustomPaint(
                  size: MediaQuery.sizeOf(context),
                  painter: RevealSnapshotPainter(
                    snapshot: snapshotImage,
                    center: origin,
                    radius: revealMaxRadius(
                      origin,
                      MediaQuery.sizeOf(context),
                    ) *
                    curved.value,
                  ),
                );
              },
            ),
          ],
        );
      }
      if (reduce) {
        return FadeTransition(
          opacity: CurvedAnimation(
            parent: animation,
            curve: AppTokens.easeMove,
          ),
          child: panel,
        );
      }
      // Capture failed (or the caller chose not to snapshot): the previous
      // slide remains the fallback.
      return SlideTransition(
        position: Tween<Offset>(begin: const Offset(-1, 0), end: Offset.zero)
            .animate(
              CurvedAnimation(parent: animation, curve: AppTokens.easeMove),
            ),
        child: panel,
      );
    },
  );
}

/// The glass drawer panel: the sidebar surface at [LiquidGlassTheme]
/// geometry with one destination row per navigation section.
class _AppDrawerPanel extends StatelessWidget {
  const _AppDrawerPanel({required this.destinations, required this.onSelected});

  final List<AppDrawerDestination> destinations;
  final ValueChanged<int> onSelected;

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
                  _AppDrawerTile(
                    key: ValueKey('drawer-${destinations[index].key}'),
                    destination: destinations[index],
                    mode: mode,
                    quality: quality,
                    onPressed: () => onSelected(index),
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
        tintColor: selected ? scheme.primary.withValues(alpha: 0.82) : null,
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
