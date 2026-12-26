import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../l10n/app_localizations.dart';
import '../../theme/app_theme_colors.dart';
import '../../theme/design_tokens.dart';
import '../../ui/motion/motion.dart';

/// How an [InfoRow] value should read.
enum InfoStatus {
  /// A real value is present.
  normal,

  /// The device does not report the field: a short «Недоступно» marker with
  /// the reason behind the ⓘ tooltip.
  unavailable,

  /// The source failed: the marker plus the error accent.
  error,
}

/// A small badge next to a value (for example «≈ оценка»).
@immutable
class InfoBadge {
  const InfoBadge(this.label, {this.tooltip});

  final String label;
  final String? tooltip;
}

/// The shared label + value + status row of the «Устройство» screen.
///
/// * label on the left, value right-aligned;
/// * values never wrap: `maxLines: 1` + ellipsis, full text in a tooltip;
/// * every row has the same minimum height, so an «Недоступно» marker can
///   never stretch a line to three rows;
/// * unavailable values are the short marker (never the long sentence) and
///   carry the reason in a tooltip and an ⓘ glyph.
class InfoRow extends StatelessWidget {
  const InfoRow({
    required this.label,
    required this.value,
    this.status = InfoStatus.normal,
    this.tooltip,
    this.badge,
    this.copyValue,
    this.copyTooltip,
    this.copiedTooltip,
    this.minHeight = 44,
    this.monospace = true,
    super.key,
  }) : assert(value != '', 'InfoRow value must never be empty');

  final String label;

  /// Short display text. For [InfoStatus.unavailable] this is the localised
  /// «Недоступно» marker.
  final String value;

  final InfoStatus status;

  /// Reason / provenance / full value behind the tooltip.
  final String? tooltip;

  final InfoBadge? badge;

  /// Raw value offered by the copy affordance (null hides it).
  final String? copyValue;
  final String? copyTooltip;
  final String? copiedTooltip;

  /// 8-pt grid minimum row height (44 dp keeps the touch target).
  final double minHeight;

  /// Values use tabular monospace; labels stay in the body face.
  final bool monospace;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final tokens = AppThemeColors.of(context);
    final scheme = theme.colorScheme;
    final l10n = AppLocalizations.of(context);
    final unavailable = status != InfoStatus.normal;
    final valueColor = switch (status) {
      InfoStatus.normal => scheme.onSurface,
      InfoStatus.unavailable => tokens.unavailableValue,
      InfoStatus.error => scheme.error,
    };
    final valueStyle = theme.textTheme.bodyMedium?.copyWith(
      color: valueColor,
      fontFamily: monospace ? 'Menlo' : null,
      fontFamilyFallback: monospace
          ? const ['Menlo', 'Consolas', 'monospace']
          : null,
      fontFeatures: const [FontFeature.tabularFigures()],
      fontWeight: status == InfoStatus.normal
          ? AppTokens.weightMedium
          : AppTokens.weightRegular,
    );

    Widget valueText = Text(
      value,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      textAlign: TextAlign.end,
      style: valueStyle,
    );
    if (unavailable) {
      valueText = Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Flexible(child: valueText),
          const SizedBox(width: AppTokens.space1),
          Icon(
            status == InfoStatus.error
                ? Icons.error_outline
                : Icons.info_outline,
            size: 14,
            color: valueColor,
          ),
        ],
      );
    }
    final valueKey = ValueKey('info-value-${status.name}-$value');
    Widget animatedValue = AnimatedSwitcher(
      duration: MotionDurations.fast,
      switchInCurve: MotionCurves.enter,
      switchOutCurve: MotionCurves.exit,
      layoutBuilder: (current, previous) => Stack(
        alignment: Alignment.centerRight,
        children: [...previous, if (current != null) current],
      ),
      child: KeyedSubtree(key: valueKey, child: valueText),
    );
    if (tooltip != null && tooltip!.isNotEmpty) {
      animatedValue = Tooltip(message: tooltip!, child: animatedValue);
    }

    final labelText = Text(
      label,
      maxLines: 2,
      overflow: TextOverflow.ellipsis,
      style: theme.textTheme.bodySmall?.copyWith(color: tokens.secondaryText),
    );

    return ConstrainedBox(
      constraints: BoxConstraints(minHeight: minHeight),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: AppTokens.space2),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            // Tight Expanded columns (never loose Flexible): labels share
            // one column width and every value ends on the exact same
            // vertical line on both narrow and wide cards.
            Expanded(flex: 5, child: labelText),
            const SizedBox(width: AppTokens.space3),
            Expanded(
              flex: 6,
              child: Row(
                mainAxisAlignment: MainAxisAlignment.end,
                mainAxisSize: MainAxisSize.max,
                children: [
                  if (badge != null)
                    Padding(
                      padding: const EdgeInsets.only(right: AppTokens.space2),
                      child: _BadgePill(badge: badge!),
                    ),
                  Flexible(child: animatedValue),
                ],
              ),
            ),
            // Uniform trailing slot reserved on EVERY row (even without copy
            // icon) so copyable serial values never shift left of others.
            Padding(
              padding: const EdgeInsets.only(left: AppTokens.space1),
              child: SizedBox(
                width: 32,
                height: 32,
                child: copyValue != null && status == InfoStatus.normal
                    ? _CopyValueButton(
                        value: copyValue!,
                        tooltip: copyTooltip ?? l10n.deviceCopy,
                        copiedTooltip: copiedTooltip ?? l10n.deviceCopied,
                      )
                    : null,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// The «≈ оценка» style pill: one typography and the token colours in both
/// themes.
class _BadgePill extends StatelessWidget {
  const _BadgePill({required this.badge});

  final InfoBadge badge;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final tokens = AppThemeColors.of(context);
    final pill = Container(
      key: ValueKey('info-badge-${badge.label}'),
      padding: const EdgeInsets.symmetric(
        horizontal: AppTokens.space2,
        vertical: 2,
      ),
      decoration: BoxDecoration(
        color: tokens.estimateBadgeBackground,
        borderRadius: BorderRadius.circular(AppTokens.radiusCapsule),
      ),
      child: Text(
        badge.label,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: theme.textTheme.labelSmall?.copyWith(
          color: tokens.estimateBadgeForeground,
          fontWeight: AppTokens.weightSemibold,
        ),
      ),
    );
    if (badge.tooltip != null) {
      return Tooltip(message: badge.tooltip!, child: pill);
    }
    return pill;
  }
}

/// Copy icon that swaps to a check mark for a moment; the raw value stays
/// untouched in the clipboard.
class _CopyValueButton extends StatefulWidget {
  const _CopyValueButton({
    required this.value,
    required this.tooltip,
    required this.copiedTooltip,
  });

  final String value;
  final String tooltip;
  final String copiedTooltip;

  @override
  State<_CopyValueButton> createState() => _CopyValueButtonState();
}

class _CopyValueButtonState extends State<_CopyValueButton> {
  bool _copied = false;

  @override
  Widget build(BuildContext context) {
    final tokens = AppThemeColors.of(context);
    return IconButton(
      tooltip: _copied ? widget.copiedTooltip : widget.tooltip,
      visualDensity: VisualDensity.compact,
      padding: const EdgeInsets.all(AppTokens.space1),
      constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
      iconSize: 16,
      icon: Icon(
        _copied ? Icons.check : Icons.copy,
        size: 16,
        color: tokens.infoIcon,
      ),
      onPressed: () async {
        await Clipboard.setData(ClipboardData(text: widget.value));
        if (!mounted) return;
        setState(() => _copied = true);
        await Future<void>.delayed(MotionDurations.undoWindow);
        if (mounted) setState(() => _copied = false);
      },
    );
  }
}

/// One unavailable field in the collapsed «Недоступно (N)» block: the field
/// name and the reason it is missing, on the quiet card surface.
class UnavailableTile extends StatelessWidget {
  const UnavailableTile({
    required this.label,
    required this.reason,
    this.icon = Icons.info_outline,
    super.key,
  }) : assert(reason != '', 'an unavailable field must explain why');

  final String label;
  final String reason;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final tokens = AppThemeColors.of(context);
    return Container(
      key: ValueKey('unavailable-$label'),
      margin: const EdgeInsets.only(bottom: AppTokens.space2),
      padding: const EdgeInsets.symmetric(
        horizontal: AppTokens.space3,
        vertical: AppTokens.space2,
      ),
      decoration: BoxDecoration(
        color: theme.colorScheme.surfaceContainerLow,
        borderRadius: BorderRadius.circular(AppTokens.radiusSm),
        border: Border.all(color: tokens.cardBorder),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Icon(icon, size: 16, color: tokens.infoIcon),
          const SizedBox(width: AppTokens.space2),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurface,
                    fontWeight: AppTokens.weightMedium,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  reason,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: tokens.secondaryText,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
