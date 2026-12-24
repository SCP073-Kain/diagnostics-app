import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../theme/app_theme_colors.dart';
import '../../theme/design_tokens.dart';
import '../../ui/motion/motion.dart';

/// What the ring is showing: measured wear or the current-charge fallback.
enum BatteryRingMode { health, charge }

/// The battery ring shared by the summary card and the tests.
///
/// * A known [percent] draws the animated arc on the token track.
/// * `null` never renders an empty circle with a bare «—»: the ring stays a
///   quiet track with a battery-unknown glyph and an optional tooltip, so
///   «no data yet» cannot be mistaken for a measured 0 %.
///
/// Colours come from [AppThemeColors] (theme tokens, never literals).
class BatteryRing extends StatelessWidget {
  const BatteryRing({
    this.percent,
    this.size = 96,
    this.mode = BatteryRingMode.health,
    this.unknownTooltip,
    super.key,
  });

  /// 0…100, or null when the device has not reported either value.
  final double? percent;

  /// Diameter in logical pixels.
  final double size;

  final BatteryRingMode mode;

  /// Tooltip shown over the unknown glyph (reason / hint).
  final String? unknownTooltip;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final tokens = AppThemeColors.of(context);
    final reduced = MediaQuery.disableAnimationsOf(context);
    final value = (percent ?? 0).clamp(0, 100).toDouble();
    final color = mode == BatteryRingMode.charge
        ? tokens.ringCharge
        : tokens.ringHealth;
    final ring = SizedBox(
      key: ValueKey('battery-ring-${mode.name}-${size.round()}'),
      width: size,
      height: size,
      child: TweenAnimationBuilder<double>(
        tween: Tween<double>(begin: 0, end: value),
        duration: reduced ? MotionDurations.reduced : MotionDurations.slow,
        curve: MotionCurves.enter,
        builder: (context, animated, _) {
          final shown = percent == null ? 0.0 : animated;
          return CustomPaint(
            painter: _RingPainter(
              percent: shown,
              color: color,
              track: tokens.ringTrack,
            ),
            child: Center(
              child: percent == null
                  ? Icon(
                      Icons.battery_unknown_outlined,
                      size: size * 0.34,
                      color: tokens.unavailableValue,
                    )
                  : Text(
                      '${animated.toStringAsFixed(0)}%',
                      key: ValueKey('battery-ring-value-${percent!.round()}'),
                      maxLines: 1,
                      overflow: TextOverflow.clip,
                      textAlign: TextAlign.center,
                      style: theme.textTheme.titleMedium?.copyWith(
                        color: theme.colorScheme.onSurface,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
            ),
          );
        },
      ),
    );
    if (percent == null && unknownTooltip != null) {
      return Tooltip(message: unknownTooltip!, child: ring);
    }
    return Semantics(
      label: percent == null
          ? (unknownTooltip ?? '—')
          : '${percent!.round()}%',
      child: ring,
    );
  }
}

/// Full track circle plus the progress arc; angles in radians.
class _RingPainter extends CustomPainter {
  const _RingPainter({
    required this.percent,
    required this.color,
    required this.track,
  });

  final double percent;
  final Color color;
  final Color track;

  @override
  void paint(Canvas canvas, Size size) {
    final stroke = size.shortestSide * 0.09;
    final rect = Offset.zero & size;
    final inset = rect.deflate(stroke / 2 + 2);
    final trackPaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke
      ..color = track;
    canvas.drawArc(inset, 0, 2 * math.pi, false, trackPaint);
    if (percent <= 0) return;
    final progressPaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke
      ..strokeCap = StrokeCap.round
      ..color = color;
    canvas.drawArc(
      inset,
      -math.pi / 2,
      2 * math.pi * (percent.clamp(0, 100) / 100),
      false,
      progressPaint,
    );
  }

  @override
  bool shouldRepaint(_RingPainter oldDelegate) =>
      oldDelegate.percent != percent ||
      oldDelegate.color != color ||
      oldDelegate.track != track;
}

/// Spacing helper so the ring geometry stays on the 8-pt grid.
const double batteryRingGap = AppTokens.space2;
