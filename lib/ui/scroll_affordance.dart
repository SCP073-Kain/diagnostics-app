// Reusable scroll affordances for any scrollable: edge fades, scrollbar,
// one-time scroll nudge, peek padding and optional item-boundary snapping.
//
// The wrapper never rewrites screens: pass an existing ScrollController
// through [ScrollAffordance.controller], or leave it null and plain
// `ListView` / `SingleChildScrollView` children pick up the internal
// PrimaryScrollController. Physical scrolling (physics) is never changed.

import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/physics.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../theme/app_accessibility.dart';
import '../theme/design_tokens.dart';
import 'motion/motion.dart';

/// Which sides of the visible window have hidden content.
@immutable
class ScrollEdges {
  const ScrollEdges({
    required this.hasContentBefore,
    required this.hasContentAfter,
  });

  /// Hidden content before the visible window (top / left).
  final bool hasContentBefore;

  /// Hidden content after the visible window (bottom / right).
  final bool hasContentAfter;

  @override
  bool operator ==(Object other) =>
      other is ScrollEdges &&
      other.hasContentBefore == hasContentBefore &&
      other.hasContentAfter == hasContentAfter;

  @override
  int get hashCode => Object.hash(hasContentBefore, hasContentAfter);

  @override
  String toString() =>
      'ScrollEdges(before: $hasContentBefore, after: $hasContentAfter)';
}

/// Persistent store for one-time scroll hints, backed by SharedPreferences
/// (the same mechanism app.dart uses for its `diag_*_v1` settings keys).
abstract final class ScrollAffordanceHints {
  static String _storeKey(String hintKey) => 'diag_scroll_hint_${hintKey}_v1';

  /// True when the hint with [hintKey] was already shown in any session.
  /// Unreadable storage counts as "not shown" so the hint still plays.
  static Future<bool> wasShown(String hintKey) async {
    try {
      final preferences = await SharedPreferences.getInstance();
      return preferences.getBool(_storeKey(hintKey)) ?? false;
    } on Exception {
      return false;
    }
  }

  /// Marks the hint with [hintKey] as shown. Storage failures are swallowed:
  /// the hint would then repeat on the next open, which is acceptable.
  static Future<void> markShown(String hintKey) async {
    try {
      final preferences = await SharedPreferences.getInstance();
      await preferences.setBool(_storeKey(hintKey), true);
    } on Exception {
      // Ignore: the hint just repeats next time.
    }
  }
}

class ScrollAffordance extends StatefulWidget {
  const ScrollAffordance({
    required this.child,
    super.key,
    this.controller,
    this.axis = Axis.vertical,
    this.edgeFadeSize = AppTokens.space8,
    this.showScrollbar = true,
    this.hintKey,
    this.hintOffset = AppTokens.space6,
    this.peekExtent,
    this.snapItemExtent,
  });

  /// Any scrollable content. When [controller] is null the wrapper installs
  /// a PrimaryScrollController, so vertical scrollables without an explicit
  /// controller work untouched. Horizontal or custom-controlled scrollables
  /// must pass the SAME controller instance here.
  final Widget child;

  /// The child scrollable's controller (when it has one). Used for the
  /// one-time nudge and item snapping; edge fades track notifications and
  /// work regardless.
  final ScrollController? controller;

  /// Scroll direction of the child content.
  final Axis axis;

  /// Fade width at each edge, default [AppTokens.space8] (32 px). 0 disables
  /// the fades entirely.
  final double edgeFadeSize;

  /// Whether to wrap the content in a [Scrollbar]: visible interactive bar
  /// on desktop, thin on-demand indicator on mobile.
  final bool showScrollbar;

  /// Persistence key of the one-time nudge, e.g. `'stats'`. Null disables
  /// the nudge. Stored via [ScrollAffordanceHints], never repeats once
  /// shown, and is skipped entirely under reduce motion.
  final String? hintKey;

  /// How far the one-time nudge shifts the scroll before springing back.
  final double hintOffset;

  /// Extra trailing content padding (bottom for vertical, right for
  /// horizontal) so the next item peeks at the edge. Applied through a
  /// scoped MediaQuery override, which scrollables pick up when their own
  /// `padding` is null; for lists with explicit padding combine
  /// [ScrollAffordance.peekPadding] into that padding at the call site.
  final double? peekExtent;

  /// Unit extent for snapping to item boundaries on drag release (nearest
  /// boundary to position + projected inertia, via motion.dart). Null — the
  /// default — disables snapping.
  final double? snapItemExtent;

  /// Adds [extent] to the trailing edge of [padding] (bottom for vertical,
  /// right for horizontal scrolling) so the last rendered item is followed
  /// by peek room. Use at call sites whose list padding is explicit.
  static EdgeInsets peekPadding({
    required EdgeInsets padding,
    required Axis axis,
    required double extent,
  }) => axis == Axis.vertical
      ? padding.copyWith(bottom: padding.bottom + extent)
      : padding.copyWith(right: padding.right + extent);

  @override
  State<ScrollAffordance> createState() => ScrollAffordanceState();
}

class ScrollAffordanceState extends State<ScrollAffordance>
    with TickerProviderStateMixin {
  ScrollController? _internal;
  final ValueNotifier<ScrollEdges> _edges = ValueNotifier(
    const ScrollEdges(hasContentBefore: false, hasContentAfter: false),
  );
  bool _nudgeChecked = false;

  /// Current hidden-content state of the edges. Visible for tests.
  @visibleForTesting
  ValueListenable<ScrollEdges> get edges => _edges;

  ScrollController? get _scrollController => widget.controller ?? _internal;

  bool _reduceMotion(BuildContext context) =>
      AppAccessibility.reduceMotionOf(context) ||
      MediaQuery.disableAnimationsOf(context);

  @override
  void initState() {
    super.initState();
    if (widget.controller == null) _internal = ScrollController();
    WidgetsBinding.instance.addPostFrameCallback((_) => _runNudge());
  }

  @override
  void didUpdateWidget(ScrollAffordance oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.controller != oldWidget.controller &&
        widget.controller == null &&
        _internal == null) {
      _internal = ScrollController();
    }
  }

  @override
  void dispose() {
    _edges.dispose();
    _internal?.dispose();
    super.dispose();
  }

  void _updateEdges(ScrollMetrics metrics) {
    const epsilon = 0.5;
    final next = ScrollEdges(
      hasContentBefore: metrics.pixels > metrics.minScrollExtent + epsilon,
      hasContentAfter: metrics.pixels < metrics.maxScrollExtent - epsilon,
    );
    if (next != _edges.value) _edges.value = next;
  }

  /// Drives the scroll position to [to] with the standard spring, starting
  /// from the current pixels and [velocity]. Interruptible by construction:
  /// the next drag or ballistic phase replaces this activity. Returns the
  /// activity's done future (completes when the motion stops, either at the
  /// target or because the user grabbed the scroll).
  Future<void> _springTo(
    ScrollPositionWithSingleContext position, {
    required double from,
    required double to,
    double velocity = 0,
  }) {
    if (_reduceMotion(context)) {
      position.jumpTo(to);
      return Future<void>.value();
    }
    final activity = DrivenScrollActivity.simulation(
      position,
      SpringSimulation(Motion.standard, from, to, velocity),
      vsync: position.context.vsync,
    );
    position.beginActivity(activity);
    return activity.done;
  }

  void _snapOnRelease(ScrollEndNotification notification) {
    final extent = widget.snapItemExtent;
    if (extent == null || extent <= 0) return;
    final drag = notification.dragDetails;
    if (drag == null) return; // only user releases, not ballistic settles
    final metrics = notification.metrics;
    if (metrics.maxScrollExtent <= 0) return;
    final velocity = widget.axis == Axis.vertical
        ? drag.velocity.pixelsPerSecond.dy
        : drag.velocity.pixelsPerSecond.dx;
    final points = <double>[0];
    for (
      double point = extent;
      point < metrics.maxScrollExtent;
      point += extent
    ) {
      points.add(point);
    }
    points.add(metrics.maxScrollExtent);
    final target = snapByProjection(
      position: metrics.pixels,
      velocityPxPerSec: velocity,
      snapPoints: points,
    ).clamp(metrics.minScrollExtent, metrics.maxScrollExtent);
    if ((target - metrics.pixels).abs() < 0.5) return;
    // The notification carries a metrics copy, not the live position; find
    // the real one among the tracked positions.
    final controller = _scrollController;
    if (controller == null) return;
    ScrollPositionWithSingleContext? matched;
    for (final candidate in controller.positions) {
      if (candidate.axisDirection == metrics.axisDirection &&
          (candidate.pixels - metrics.pixels).abs() < 0.5) {
        matched = candidate as ScrollPositionWithSingleContext;
        break;
      }
    }
    if (matched == null) return;
    final position = matched;
    // The drag-end notification is dispatched inside the position's own
    // beginActivity (the ballistic hand-off); starting our spring here
    // would be overwritten by the outer assignment. Defer one microtask.
    scheduleMicrotask(() {
      if (!mounted || !controller.positions.contains(position)) return;
      unawaited(
        _springTo(
          position,
          from: position.pixels,
          to: target,
          velocity: velocity,
        ),
      );
    });
  }

  bool _onNotification(Notification notification) {
    if (notification is ScrollMetricsNotification) {
      _updateEdges(notification.metrics);
    } else if (notification is ScrollEndNotification) {
      _snapOnRelease(notification);
    }
    return false;
  }

  Future<void> _runNudge() async {
    if (!mounted || _nudgeChecked || widget.hintKey == null) return;
    _nudgeChecked = true;
    if (_reduceMotion(context)) return;
    final controller = _scrollController;
    if (controller == null || controller.positions.isEmpty) return;
    if (await ScrollAffordanceHints.wasShown(widget.hintKey!)) return;
    if (!mounted) return;
    final position = controller.positions.first;
    if (position.maxScrollExtent <= widget.hintOffset) return;
    final from = position.pixels;
    final out = math.min(from + widget.hintOffset, position.maxScrollExtent);
    if ((out - from).abs() < 1) return;
    // Soft one-time "there is more below" push; if the user grabs the
    // scroll the activity stops early and the return step is skipped.
    unawaited(
      _springTo(
        position as ScrollPositionWithSingleContext,
        from: from,
        to: out,
      ).then((_) {
        if (!mounted) return;
        final live = _scrollController;
        if (live == null || !live.positions.contains(position)) return;
        if ((position.pixels - out).abs() > 0.5) return; // was interrupted
        unawaited(_springTo(position, from: out, to: from));
      }),
    );
    await ScrollAffordanceHints.markShown(widget.hintKey!);
  }

  @override
  Widget build(BuildContext context) {
    final desktop = switch (defaultTargetPlatform) {
      TargetPlatform.macOS ||
      TargetPlatform.windows ||
      TargetPlatform.linux => true,
      _ => false,
    };

    Widget content = RepaintBoundary(child: widget.child);

    final peek = widget.peekExtent;
    if (peek != null && peek > 0) {
      final mediaQuery = MediaQuery.of(context);
      content = MediaQuery(
        data: mediaQuery.copyWith(
          padding: ScrollAffordance.peekPadding(
            padding: mediaQuery.padding,
            axis: widget.axis,
            extent: peek,
          ),
        ),
        child: content,
      );
    }

    final controller = _scrollController;
    if (widget.controller == null && controller != null) {
      content = PrimaryScrollController(controller: controller, child: content);
    }

    return NotificationListener<Notification>(
      onNotification: _onNotification,
      child: ValueListenableBuilder<ScrollEdges>(
        valueListenable: _edges,
        child: content,
        builder: (context, edges, child) {
          // The ShaderMask stays mounted even when nothing is hidden (its
          // gradient becomes an identity mask): the subtree shape never
          // changes mid-life, so the scrollable below is never recreated
          // and a running nudge/spring is never torn down.
          Widget result = child!;
          if (widget.edgeFadeSize > 0) {
            result = ShaderMask(
              blendMode: BlendMode.dstIn,
              shaderCallback: (bounds) => _edgeGradient(
                bounds,
                edges,
              ).createShader(Offset.zero & bounds.size),
              child: result,
            );
          }
          if (!widget.showScrollbar) return result;
          // The thumb is drawn in theme colours: the default Material
          // grey was almost invisible on the dark page and read as a dirty
          // stripe on the light one. Idle: `outlineVariant`; hovered,
          // dragged or focused: `onSurfaceVariant`. The track is never
          // painted.
          final scheme = Theme.of(context).colorScheme;
          return Theme(
            data: Theme.of(context).copyWith(
              scrollbarTheme: ScrollbarThemeData(
                // `WidgetStatePropertyAll`, not `resolveWith`: a state-
                // resolving property switches the Material scrollbar onto its
                // interactive colour-interpolation path, whose hover
                // controllers keep running idle tickers forever — that made
                // `pumpAndSettle` time out in widget tests (4 live tickers
                // before any interaction). The static colour keeps the thumb
                // visible in theme colours in both brightnesses.
                thumbColor: WidgetStatePropertyAll<Color?>(
                  scheme.outlineVariant,
                ),
                trackColor: const WidgetStatePropertyAll<Color>(
                  Colors.transparent,
                ),
                trackVisibility: const WidgetStatePropertyAll<bool>(false),
                crossAxisMargin: 0,
                mainAxisMargin: 0,
              ),
            ),
            child: Scrollbar(
              controller: controller,
              thumbVisibility: desktop,
              radius: const Radius.circular(AppTokens.radiusCapsule),
              child: result,
            ),
          );
        },
      ),
    );
  }

  Gradient _edgeGradient(Rect bounds, ScrollEdges edges) {
    const opaque = Color(0xffffffff);
    const transparent = Color(0x00000000);
    final size = widget.axis == Axis.vertical ? bounds.height : bounds.width;
    final fade = size <= 0
        ? 0.0
        : (widget.edgeFadeSize / size).clamp(0.0, 0.45);
    final (begin, end) = widget.axis == Axis.vertical
        ? (Alignment.topCenter, Alignment.bottomCenter)
        : (Alignment.centerLeft, Alignment.centerRight);
    if (edges.hasContentBefore && edges.hasContentAfter) {
      return LinearGradient(
        begin: begin,
        end: end,
        colors: const [transparent, opaque, opaque, transparent],
        stops: [0, fade, 1 - fade, 1],
      );
    }
    if (edges.hasContentBefore) {
      return LinearGradient(
        begin: begin,
        end: end,
        colors: const [transparent, opaque],
        stops: [0, fade],
      );
    }
    if (edges.hasContentAfter) {
      return LinearGradient(
        begin: begin,
        end: end,
        colors: const [opaque, transparent],
        stops: [1 - fade, 1],
      );
    }
    return const LinearGradient(colors: [opaque, opaque], stops: [0, 1]);
  }
}
