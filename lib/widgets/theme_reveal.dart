import 'dart:async';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';

import '../ui/motion/motion.dart';

/// Telegram-style theme switch: captures the current look, applies the new
/// theme and reveals it with a circle expanding from the control that was
/// tapped (navigation spec fallback: RepaintBoundary → ui.Image →
/// Overlay + inverted ClipPath → AnimationController).
///
/// Place [ThemeRevealScope] at the highest level ([MaterialApp.builder]),
/// then trigger from any control:
/// ```dart
/// Builder(
///   builder: (buttonContext) => IconButton(
///     onPressed: () =>
///         ThemeRevealScope.of(buttonContext)?.reveal(
///           context: buttonContext,
///           onToggle: () => setState(() => dark = !dark),
///         ),
///   ),
/// )
/// ```
/// Every control gets its own circle origin (its own [BuildContext]).
/// The scope works uniformly in every glass mode: it snapshots whatever is
/// painted under it, no mode-specific branches.
class ThemeRevealScope extends StatefulWidget {
  const ThemeRevealScope({
    required this.child,
    this.duration = MotionDurations.collapse,
    this.curve = MotionCurves.move,
    super.key,
  });

  final Widget child;
  final Duration duration;
  final Curve curve;

  static ThemeRevealScopeState? of(BuildContext context) =>
      context.findAncestorStateOfType<ThemeRevealScopeState>();

  @override
  State<ThemeRevealScope> createState() => ThemeRevealScopeState();
}

class ThemeRevealScopeState extends State<ThemeRevealScope>
    with TickerProviderStateMixin {
  // Regular TickerProviderStateMixin (not Single): the scope creates one
  // controller per reveal; the previous one is disposed before the next.
  final GlobalKey _boundaryKey = GlobalKey();

  OverlayEntry? _entry;
  AnimationController? _controller;
  ui.Image? _snapshot;
  Offset _center = Offset.zero;
  double _maxRadius = 0;

  bool get _inFlight => _entry != null;

  /// Test seam: whether an overlay is currently in flight.
  @visibleForTesting
  bool get revealInFlight => _inFlight;

  /// Test seam: finishes the reveal immediately (the real path completes
  /// through the ticker, which tests cannot advance reliably).
  @visibleForTesting
  void debugFinishNow() {
    _controller?.stop();
    _finish();
  }

  /// Test seam: current controller value (diagnostics).
  @visibleForTesting
  double? get revealProgress => _controller?.value;

  /// Test seam: the center the circle is anchored at while a reveal is in
  /// flight (diagnostics for the circle-origin regression).
  @visibleForTesting
  Offset? get revealCenter => _entry != null ? _center : null;

  /// Captures the current look, runs [onToggle] (the theme switch happens
  /// under the overlay) and reveals the new theme with a circle expanding
  /// from the center of [context].
  Future<void> reveal({
    required BuildContext context,
    required VoidCallback onToggle,
    Duration? duration,
    Curve? curve,
  }) async {
    if (_inFlight) return;
    final boundaryContext = _boundaryKey.currentContext;
    final boundary =
        boundaryContext?.findRenderObject() as RenderRepaintBoundary?;
    if (boundary == null || !boundary.hasSize) {
      // Nothing painted yet (first frame, hidden tab): switch instantly.
      onToggle();
      return;
    }
    // Captured before the async snapshot gap: the calling control may be
    // unmounted by the time toImage resolves.
    final overlay = Overlay.of(context, rootOverlay: true);
    final devicePixelRatio = MediaQuery.devicePixelRatioOf(context);
    // The controller is created in the caller's zone: one created inside
    // runAsync/tests real-time would never be advanced by fake pumps.
    // The previous one is long finished (guarded by _inFlight above).
    _controller?.dispose();
    _controller = AnimationController(
      vsync: this,
      duration: duration ?? widget.duration,
    );
    // The circle is painted inside the root overlay entry, so both the
    // center and the radius must live in the OVERLAY's coordinate space.
    // Resolving the control's center against its own render box (the old
    // `ancestor: scopeBox` math, with scopeBox being the very control)
    // produced button-local coordinates, and the circle grew from the
    // window's top-left corner instead of the tapped control. The control's
    // center is taken in window coordinates and translated through the
    // overlay's render box; the radius covers the whole window from there.
    final buttonBox = context.findRenderObject() as RenderBox?;
    final overlayBox = overlay.context.findRenderObject() as RenderBox?;
    final hasOverlayBox = overlayBox != null && overlayBox.hasSize;
    final overlaySize = hasOverlayBox
        ? overlayBox.size
        : MediaQuery.sizeOf(context);
    if (buttonBox != null && buttonBox.hasSize) {
      final globalCenter = buttonBox.localToGlobal(
        buttonBox.size.center(Offset.zero),
      );
      _center = hasOverlayBox
          ? overlayBox.globalToLocal(globalCenter)
          : globalCenter;
    } else {
      _center = overlaySize.center(Offset.zero);
    }
    _maxRadius = revealMaxRadius(_center, overlaySize);

    // The tap that triggered the reveal may have marked the tree dirty;
    // toImage asserts on debugNeedsPaint, so wait for the frame that
    // flushes it (in production this returns within a frame).
    await WidgetsBinding.instance.endOfFrame;
    final snapshot = await boundary.toImage(pixelRatio: devicePixelRatio);
    // The overlay goes up FIRST: the circle must be visibly anchored at
    // the control before the switch runs. Toggling the theme rebuilds the
    // whole tree and can stall rendering for several frames — a flip that
    // starts before the first circle frame reads as a jump from a random
    // arc instead of a reveal from the tapped icon. One rendered frame
    // puts the ring on screen, then the flip swaps the theme under the
    // expanding circle. A throwing [onToggle] leaves the cleanup to
    // _finish: the controller completes and disposes the snapshot.
    _startOverlay(overlay, snapshot, curve);
    await WidgetsBinding.instance.endOfFrame;
    onToggle();
  }

  void _startOverlay(OverlayState overlay, ui.Image snapshot, Curve? curve) {
    _snapshot = snapshot;
    final controller = _controller!;
    final animation = CurvedAnimation(
      parent: controller,
      curve: curve ?? widget.curve,
    );
    _entry = OverlayEntry(
      builder: (context) => IgnorePointer(
        child: AnimatedBuilder(
          animation: animation,
          builder: (context, _) {
            final snapshot = _snapshot;
            final controller = _controller;
            if (snapshot == null || controller == null) {
              // Finished while a rebuild was scheduled.
              return const SizedBox.shrink();
            }
            final radius = _maxRadius * animation.value;
            return CustomPaint(
              size: MediaQuery.sizeOf(context),
              painter: RevealSnapshotPainter(
                snapshot: snapshot,
                center: _center,
                radius: radius,
              ),
            );
          },
        ),
      ),
    );
    overlay.insert(_entry!);
    unawaited(controller.forward().whenComplete(_finish));
  }

  void _finish() {
    _entry?.remove();
    _entry = null;
    _controller?.dispose();
    _controller = null;
    _snapshot?.dispose();
    _snapshot = null;
  }

  @override
  void dispose() {
    _entry?.remove();
    _entry = null;
    _controller?.dispose();
    _controller = null;
    _snapshot?.dispose();
    _snapshot = null;
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return RepaintBoundary(key: _boundaryKey, child: widget.child);
  }
}

/// Paints a pre-change snapshot over the whole window minus the reveal
/// circle: inside the circle the live tree shows through. Used only by the
/// theme switch ([ThemeRevealScope]) — the circle originates from the theme
/// button and from nothing else.
class RevealSnapshotPainter extends CustomPainter {
  RevealSnapshotPainter({
    required this.snapshot,
    required this.center,
    required this.radius,
  });

  final ui.Image snapshot;
  final Offset center;
  final double radius;

  @override
  void paint(Canvas canvas, Size size) {
    final bounds = Offset.zero & size;
    final circle = Path()
      ..addOval(Rect.fromCircle(center: center, radius: radius));
    final clip = Path.combine(
      PathOperation.difference,
      Path()..addRect(bounds),
      circle,
    );
    canvas.save();
    canvas.clipPath(clip);
    canvas.drawImageRect(
      snapshot,
      Rect.fromLTWH(
        0,
        0,
        snapshot.width.toDouble(),
        snapshot.height.toDouble(),
      ),
      bounds,
      Paint(),
    );
    canvas.restore();
    // A thin edge so the expanding border reads on both themes.
    canvas.drawCircle(
      center,
      radius,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1,
    );
  }

  @override
  bool shouldRepaint(RevealSnapshotPainter oldDelegate) =>
      oldDelegate.snapshot != snapshot ||
      oldDelegate.center != center ||
      oldDelegate.radius != radius;
}

/// Radius that covers the whole [size] window from [center]: the farthest
/// corner. Both reveal callers expand to this bound.
double revealMaxRadius(Offset center, Size size) {
  double distanceTo(Offset corner) => (corner - center).distance;
  return distanceTo(Offset.zero) >= distanceTo(Offset(size.width, size.height))
      ? distanceTo(Offset.zero)
      : distanceTo(Offset(size.width, size.height));
}
