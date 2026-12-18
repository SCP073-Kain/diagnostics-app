import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../theme/liquid_glass_theme.dart';
import '../ui/motion/motion.dart';

/// Cold-start intro: a scan line sweeps down the outline of a neutral device
/// glyph, a check mark completes inside the screen, and the overlay fades to
/// reveal the app. It runs on top of the starting UI, so it never lengthens
/// the cold start: the app underneath is built and initialized meanwhile.
///
/// * a tap skips the remaining animation;
/// * "reduce motion" shows the finished glyph without the sweep and hands
///   over almost immediately;
/// * the background colour matches the Android 12+ splash screen background
///   (`windowSplashScreenBackground`), so the system icon hands over to the
///   same glyph without a flash.
class LaunchIntro extends StatefulWidget {
  const LaunchIntro({required this.dark, required this.child, super.key});

  final bool dark;
  final Widget child;

  /// Test hook: widget tests pump a fixed number of frames, so they disable
  /// the intro instead of advancing its clock.
  @visibleForTesting
  static bool enabled = true;

  @override
  State<LaunchIntro> createState() => _LaunchIntroState();
}

class _LaunchIntroState extends State<LaunchIntro>
    with SingleTickerProviderStateMixin {
  static const _total = MotionDurations.introSequence;

  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: _total,
  );

  /// Set on the first dependency pass: with "reduce motion" the glyph starts
  /// finished and only the short handover fade remains.
  bool _started = false;

  @override
  void initState() {
    super.initState();
    _controller.forward();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    if (MediaQuery.disableAnimationsOf(context)) {
      _controller.value = 0.86;
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _skip() {
    if (_controller.isCompleted) return;
    // Jump to the start of the fade-out so the handover stays smooth.
    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    _controller.animateTo(
      0.86,
      duration: reduceMotion ? Duration.zero : MotionDurations.introSkip,
    );
  }

  @override
  Widget build(BuildContext context) {
    if (!LaunchIntro.enabled) return widget.child;
    return AnimatedBuilder(
      animation: _controller,
      builder: (context, _) {
        final t = _controller.value;
        // The overlay is removed from the tree once the fade completes.
        final visible = t < 1;
        return Stack(
          fit: StackFit.expand,
          children: [
            widget.child,
            if (visible)
              Positioned.fill(
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  // Canon: respond to the touch itself, not the release.
                  onTapDown: (_) => _skip(),
                  onTap: _skip,
                  child: FadeTransition(
                    opacity: Tween<double>(begin: 1, end: 0).animate(
                      CurvedAnimation(
                        parent: _controller,
                        curve: const Interval(
                          0.86,
                          1,
                          curve: MotionCurves.enter,
                        ),
                      ),
                    ),
                    child: ColoredBox(
                      color:
                          (widget.dark
                                  ? LiquidGlassTheme.darkBackdropBase
                                  : LiquidGlassTheme.lightBackdropBase)
                              .first,
                      child: Center(
                        child: _DeviceGlyph(progress: t, dark: widget.dark),
                      ),
                    ),
                  ),
                ),
              ),
          ],
        );
      },
    );
  }
}

/// The glyph itself: a phone outline with a camera pill, swept by a scan
/// line, completed by a check mark. Same geometry as the launcher icon.
class _DeviceGlyph extends StatelessWidget {
  const _DeviceGlyph({required this.progress, required this.dark});

  final double progress;
  final bool dark;

  @override
  Widget build(BuildContext context) {
    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    final size = MediaQuery.sizeOf(context);
    final glyphSize = math.min(size.width, size.height) * 0.22;
    return CustomPaint(
      size: Size.square(glyphSize.clamp(96, 200)),
      painter: _GlyphPainter(
        progress: reduceMotion ? 1 : progress,
        outline: LiquidGlassTheme.foreground(
          dark ? Brightness.dark : Brightness.light,
        ),
        accent: LiquidGlassTheme.seedColor,
      ),
    );
  }
}

class _GlyphPainter extends CustomPainter {
  _GlyphPainter({
    required this.progress,
    required this.outline,
    required this.accent,
  });

  /// 0–0.62 sweep, 0.62–0.86 check mark, above 0.86 the overlay fades.
  final double progress;
  final Color outline;
  final Color accent;

  static const _sweepEnd = 0.62;
  static const _checkEnd = 0.86;

  @override
  void paint(Canvas canvas, Size size) {
    final stroke = size.width * 0.045;
    final body = Rect.fromCenter(
      center: size.center(Offset.zero),
      width: size.width * 0.58,
      height: size.height * 0.92,
    );
    final bodyRect = RRect.fromRectAndRadius(
      body,
      Radius.circular(size.width * 0.16),
    );

    final outlinePaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke
      ..strokeCap = StrokeCap.round
      ..color = outline;

    // Phone body and camera pill.
    canvas.drawRRect(bodyRect, outlinePaint);
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromCenter(
          center: Offset(body.center.dx, body.top + body.height * 0.09),
          width: body.width * 0.28,
          height: body.height * 0.035 + stroke,
        ),
        Radius.circular(stroke),
      ),
      outlinePaint..color = outline.withValues(alpha: 0.55),
    );

    // Scan line travels the screen height during the sweep phase.
    if (progress < _sweepEnd) {
      final t = MotionCurves.move.transform(progress / _sweepEnd);
      final y = body.top + body.height * (0.14 + 0.72 * t);
      final glow = Paint()
        ..strokeWidth = stroke * 2.2
        ..strokeCap = StrokeCap.round
        ..color = accent.withValues(alpha: 0.18);
      final line = Paint()
        ..strokeWidth = stroke
        ..strokeCap = StrokeCap.round
        ..color = accent;
      canvas.drawLine(
        Offset(body.left + body.width * 0.14, y),
        Offset(body.right - body.width * 0.14, y),
        glow,
      );
      canvas.drawLine(
        Offset(body.left + body.width * 0.14, y),
        Offset(body.right - body.width * 0.14, y),
        line,
      );
    }

    // The check mark draws itself once the sweep reaches the bottom.
    if (progress > _sweepEnd) {
      final t = MotionCurves.enter.transform(
        ((progress - _sweepEnd) / (_checkEnd - _sweepEnd)).clamp(0.0, 1.0),
      );
      final check = Path()
        ..moveTo(body.left + body.width * 0.30, body.center.dy)
        ..lineTo(
          body.center.dx - body.width * 0.04,
          body.bottom - body.height * 0.28,
        )
        ..lineTo(body.right - body.width * 0.24, body.top + body.height * 0.30);
      final path = check.computeMetrics().first;
      canvas.drawPath(
        path.extractPath(0, path.length * t),
        outlinePaint..color = accent,
      );
    }
  }

  @override
  bool shouldRepaint(_GlyphPainter oldDelegate) =>
      oldDelegate.progress != progress ||
      oldDelegate.outline != outline ||
      oldDelegate.accent != accent;
}
