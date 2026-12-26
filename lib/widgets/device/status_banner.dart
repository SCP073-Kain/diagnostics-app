import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../l10n/app_localizations.dart';
import '../../theme/app_theme_colors.dart';
import '../../theme/design_tokens.dart';
import '../../theme/liquid_glass_theme.dart';

/// Explicit states of the «Устройство» screen. Each one has its own icon,
/// wording and action — the UI never flashes an empty line or a lone glyph
/// between them.
enum DeviceStatusKind {
  /// First statistics round is still in flight.
  loading,

  /// A snapshot is available (possibly several seconds old).
  ready,

  /// Android probe is not installed / produced no report.
  probeMissing,

  /// The device disappeared from the bus (or the probe saw it go offline).
  disconnected,

  /// The device or its probe reported an error.
  error,
}

/// One status line for a device: [message] is required and never empty.
@immutable
class DeviceStatus {
  const DeviceStatus({
    required this.kind,
    required this.message,
    this.actionLabel,
    this.onAction,
    this.enabled = true,
  }) : assert(message != '', 'a status line must never be empty');

  final DeviceStatusKind kind;
  final String message;
  final String? actionLabel;
  final VoidCallback? onAction;

  /// When false the action is shown disabled (for example «Обновить» on a
  /// disconnected tombstone whose transport is gone until it returns).
  final bool enabled;

  bool get hasAction => actionLabel != null;

  DeviceStatus copyWith({
    DeviceStatusKind? kind,
    String? message,
    String? actionLabel,
    VoidCallback? onAction,
    bool? enabled,
  }) => DeviceStatus(
    kind: kind ?? this.kind,
    message: message ?? this.message,
    actionLabel: actionLabel ?? this.actionLabel,
    onAction: onAction ?? this.onAction,
    enabled: enabled ?? this.enabled,
  );
}

/// The shared status banner: a tinted row with an icon, a one-line (at most
/// two lines) message and an optional action. The text is never empty; the
/// icon always travels together with its text (no lone icons).
class StatusBanner extends StatelessWidget {
  const StatusBanner({required this.status, this.compact = false, super.key});

  final DeviceStatus status;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final tokens = AppThemeColors.of(context);
    final (
      Color accent,
      Color foreground,
      Color background,
      IconData? icon,
    ) = switch (status.kind) {
      DeviceStatusKind.loading => (
        tokens.secondaryText,
        tokens.bannerNeutralForeground,
        tokens.bannerNeutralBackground,
        null,
      ),
      DeviceStatusKind.ready => (
        LiquidGlassTheme.success(theme.brightness),
        theme.colorScheme.onSurface,
        tokens.bannerNeutralBackground,
        Icons.check_circle_outline,
      ),
      DeviceStatusKind.probeMissing => (
        LiquidGlassTheme.warning(theme.brightness),
        LiquidGlassTheme.warning(theme.brightness),
        LiquidGlassTheme.warning(theme.brightness).withValues(alpha: 0.10),
        Icons.science_outlined,
      ),
      DeviceStatusKind.disconnected => (
        theme.colorScheme.error,
        theme.colorScheme.error,
        theme.colorScheme.error.withValues(alpha: 0.10),
        Icons.link_off,
      ),
      DeviceStatusKind.error => (
        theme.colorScheme.error,
        theme.colorScheme.error,
        theme.colorScheme.error.withValues(alpha: 0.10),
        Icons.error_outline,
      ),
    };
    final label = status.actionLabel;
    return Container(
      key: ValueKey('status-banner-${status.kind.name}'),
      constraints: BoxConstraints(minHeight: compact ? 32 : 40),
      padding: EdgeInsets.symmetric(
        horizontal: compact ? AppTokens.space2 : AppTokens.space3,
        vertical: AppTokens.space1,
      ),
      decoration: BoxDecoration(
        color: compact && status.kind == DeviceStatusKind.ready
            ? LiquidGlassTheme.success(theme.brightness).withValues(alpha: 0.08)
            : background,
        borderRadius: BorderRadius.circular(AppTokens.radiusSm),
        border: Border.all(
          color: accent.withValues(alpha: compact ? 0.16 : 0.30),
        ),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          SizedBox(
            width: 18,
            height: 18,
            child: icon == null
                ? CircularProgressIndicator(
                    strokeWidth: 2,
                    color: accent,
                    semanticsLabel: status.message,
                  )
                : Icon(icon, size: 18, color: accent),
          ),
          const SizedBox(width: AppTokens.space2),
          Expanded(
            child: Text(
              status.message,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.bodySmall?.copyWith(
                color: foreground,
                fontWeight: AppTokens.weightMedium,
              ),
            ),
          ),
          if (status.hasAction && label != null) ...[
            const SizedBox(width: AppTokens.space1),
            TextButton(
              key: ValueKey('status-action-${status.kind.name}'),
              style: TextButton.styleFrom(
                foregroundColor: accent,
                minimumSize: const Size(0, 36),
                padding: const EdgeInsets.symmetric(
                  horizontal: AppTokens.space2,
                ),
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                textStyle: const TextStyle(
                  fontSize: AppTokens.fontBodySm,
                  fontWeight: AppTokens.weightSemibold,
                ),
              ),
              onPressed: status.enabled ? status.onAction : null,
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                semanticsLabel: label,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// «обновлено N с назад» — ticks once a second on its own, so the polling
/// label never forces the whole device screen to rebuild. Turns into the
/// warning colour once the snapshot is older than [staleAfter].
class UpdatedAgoLabel extends StatefulWidget {
  const UpdatedAgoLabel({
    required this.updatedAt,
    this.staleAfter = const Duration(seconds: 30),
    super.key,
  });

  final DateTime updatedAt;
  final Duration staleAfter;

  @override
  State<UpdatedAgoLabel> createState() => _UpdatedAgoLabelState();
}

class _UpdatedAgoLabelState extends State<UpdatedAgoLabel> {
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _timer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final tokens = AppThemeColors.of(context);
    final l10n = AppLocalizations.of(context);
    final age = DateTime.now().difference(widget.updatedAt);
    final seconds = age.inSeconds < 0 ? 0 : age.inSeconds;
    final stale = age >= widget.staleAfter;
    final text = seconds < 1
        ? l10n.deviceUpdatedJustNow
        : l10n.deviceUpdatedAgo(seconds);
    return Row(
      key: const ValueKey('updated-ago'),
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(
          stale ? Icons.schedule : Icons.update,
          size: 14,
          color: stale
              ? LiquidGlassTheme.warning(theme.brightness)
              : tokens.secondaryText,
        ),
        const SizedBox(width: AppTokens.space1),
        Flexible(
          child: Text(
            stale ? '$text · ${l10n.deviceStatusStale}' : text,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: theme.textTheme.bodySmall?.copyWith(
              color: stale
                  ? LiquidGlassTheme.warning(theme.brightness)
                  : tokens.secondaryText,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
        ),
      ],
    );
  }
}
