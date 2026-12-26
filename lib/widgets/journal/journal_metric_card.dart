import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../theme/app_theme_colors.dart';
import '../../theme/design_tokens.dart';
import '../../theme/liquid_glass_theme.dart';

/// One journal statistic: a label («Всего случаев») and its value.
@immutable
class JournalMetric {
  const JournalMetric({required this.label, required this.value});

  final String label;
  final String value;
}

/// Three compact journal statistics — «Всего случаев», «Подтверждено»,
/// «Уникальных моделей» — laid out as a wrap of equal-height tiles.
///
/// Portrait (content narrower than [landscapeBreakpoint]): two columns with
/// the third tile wrapping to the next row. Landscape / desktop: a single
/// row of three.
///
/// The tile height is measured with a [TextPainter] for the actual text
/// scale, so it stays compact (64 dp at 1.0×) yet never clips a label that
/// wraps at 1.3× or 1.5×. All tiles share the same height so the grid never
/// looks ragged or half empty.
class JournalMetricGrid extends StatelessWidget {
  const JournalMetricGrid({
    required this.metrics,
    this.landscapeBreakpoint = 680,
    this.portraitColumns = 2,
    this.spacing = AppTokens.space2,
    super.key,
  });

  final List<JournalMetric> metrics;

  /// Content width from which all three metrics sit in one row.
  final double landscapeBreakpoint;

  /// Columns below [landscapeBreakpoint] (the third tile wraps).
  final int portraitColumns;

  final double spacing;

  /// The compact tile height before the text-scale growth: 64 dp at 1.0×.
  static const double compactHeight = 64;

  static const EdgeInsets tilePadding = EdgeInsets.symmetric(
    horizontal: AppTokens.space3,
    vertical: AppTokens.space2,
  );

  static const double _valueGap = 2;

  @override
  Widget build(BuildContext context) {
    if (metrics.isEmpty) return const SizedBox.shrink();
    return LayoutBuilder(
      builder: (context, constraints) {
        final available = constraints.maxWidth;
        final columns = available < landscapeBreakpoint
            ? portraitColumns.clamp(1, metrics.length)
            : math.min(metrics.length, 3);
        final tileWidth = math.max(
          0.0,
          (available - spacing * (columns - 1)) / columns,
        );
        final theme = Theme.of(context);
        final textTheme = theme.textTheme;
        final tokens = AppThemeColors.of(context);
        final scaler = MediaQuery.textScalerOf(context);
        final scale = (scaler.scale(14) / 14).clamp(1.0, 2.0);

        final labelStyle = _labelStyle(textTheme, tokens);
        final valueStyle = _valueStyle(textTheme, theme);

        double measure(TextStyle? style, String text) {
          final painter = TextPainter(
            text: TextSpan(text: text, style: style),
            textDirection: Directionality.of(context),
            textScaler: scaler,
          )..layout(maxWidth: math.max(1, tileWidth - tilePadding.horizontal));
          final height = painter.height;
          painter.dispose();
          return height;
        }

        var tallest = 0.0;
        for (final metric in metrics) {
          final content =
              measure(labelStyle, metric.label) +
              _valueGap +
              measure(valueStyle, metric.value);
          tallest = math.max(tallest, content);
        }
        // Compact: 64 dp at 1.0×, growing with the text scale. The measured
        // content plus the vertical padding guarantees nothing ever clips
        // when a label wraps to two lines.
        final height = math.max(
          compactHeight * scale.clamp(1.0, 1.6),
          tallest + tilePadding.vertical,
        );

        return Wrap(
          spacing: spacing,
          runSpacing: spacing,
          children: [
            for (var i = 0; i < metrics.length; i++)
              SizedBox(
                width: tileWidth,
                height: height,
                child: JournalMetricCard(metric: metrics[i], index: i),
              ),
          ],
        );
      },
    );
  }

  static TextStyle? _labelStyle(TextTheme textTheme, AppThemeColors tokens) =>
      textTheme.bodySmall?.copyWith(
        color: tokens.secondaryText,
        height: AppTokens.lineHeightTight,
      );

  static TextStyle? _valueStyle(TextTheme textTheme, ThemeData theme) =>
      textTheme.titleLarge?.copyWith(
        color: theme.colorScheme.onSurface,
        fontWeight: FontWeight.w700,
        fontFeatures: const [FontFeature.tabularFigures()],
      );
}

/// A single compact statistic tile: quiet toned surface, left-aligned label
/// and a large tabular value. Keyed `metric-card:<label>` so tests and the
/// screen can address each tile.
class JournalMetricCard extends StatelessWidget {
  const JournalMetricCard({required this.metric, this.index = 0, super.key});

  final JournalMetric metric;

  /// Stagger index for the entrance animation (owned by the caller).
  final int index;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final textTheme = theme.textTheme;
    final tokens = AppThemeColors.of(context);
    // A quiet toned tile, not a raised card: the metrics sit inside the
    // shared section shell, so a nested card surface would read as a window
    // in a window.
    return DecoratedBox(
      key: ValueKey('metric-card:${metric.label}'),
      decoration: BoxDecoration(
        color: theme.colorScheme.surfaceContainerLow,
        borderRadius: BorderRadius.circular(LiquidGlassTheme.mediumRadius),
      ),
      child: Padding(
        padding: JournalMetricGrid.tilePadding,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisAlignment: MainAxisAlignment.center,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              metric.label,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: JournalMetricGrid._labelStyle(textTheme, tokens),
            ),
            const SizedBox(height: JournalMetricGrid._valueGap),
            Text(
              metric.value,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: JournalMetricGrid._valueStyle(textTheme, theme),
            ),
          ],
        ),
      ),
    );
  }
}
