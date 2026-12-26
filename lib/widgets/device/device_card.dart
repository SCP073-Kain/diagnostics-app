import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../l10n/app_localizations.dart';
import '../../models/device.dart';
import '../../models/gpu_load.dart';
import '../../theme/app_dimens.dart';
import '../../theme/app_theme_colors.dart';
import '../../theme/design_tokens.dart';
import '../../theme/liquid_glass_theme.dart';
import '../../ui/motion/motion.dart';
import '../app_motion.dart';
import '../app_section.dart';
import 'battery_ring.dart';
import 'info_row.dart';
import 'status_banner.dart';

/// Localised wording of a statistics-source failure, or null when the source
/// did not report one. Shared by the rows, the key fields and the summary so
/// «Недоступно» always carries its reason in the tooltip.
String? statsReasonText(
  AppLocalizations l10n,
  StatsUnavailableReason? reason,
) => switch (reason) {
  null => null,
  StatsUnavailableReason.adbNotFound => l10n.deviceReasonAdbNotFound,
  StatsUnavailableReason.notAuthorized => l10n.deviceReasonNotAuthorized,
  StatsUnavailableReason.offline => l10n.deviceReasonOffline,
  StatsUnavailableReason.timeout => l10n.deviceReasonTimeout,
  StatsUnavailableReason.commandFailed => l10n.deviceReasonCommandFailed,
  StatsUnavailableReason.notSupported => l10n.deviceReasonNotSupported,
  StatsUnavailableReason.restricted => l10n.deviceRestrictedAndroid,
  StatsUnavailableReason.shellUnavailable => l10n.deviceReasonShellUnavailable,
};

/// Human model label of a device. Never returns the raw serial/UDID: while
/// neither the identity nor the statistics snapshot carries a real model the
/// caller gets a neutral platform label or a skeleton wording instead.
String deviceDisplayName(
  DeviceIdentity device,
  DeviceStats? stats,
  AppLocalizations l10n, {
  bool loading = false,
}) {
  bool looksLikeIdentifier(String value) {
    final trimmed = value.trim();
    if (trimmed.isEmpty) return true;
    if (trimmed == device.id) return true;
    // Raw UDID / serial shapes: long hex (optionally dashed) or a long
    // alphanumeric token without spaces («00008140-001A70912E80401C»,
    // «RF8N20ABCD1234»). Marketing names always contain a space or a
    // non-hex letter and are far shorter.
    if (RegExp(r'^[0-9A-Fa-f-]{12,}$').hasMatch(trimmed)) return true;
    if (RegExp(r'^[0-9A-Za-z]{14,}$').hasMatch(trimmed)) return true;
    return false;
  }

  final fromStats = stats?.model?.trim();
  if (fromStats != null && !looksLikeIdentifier(fromStats)) return fromStats;
  final fromDevice = device.model?.trim();
  if (fromDevice != null && !looksLikeIdentifier(fromDevice)) {
    return fromDevice;
  }
  if (stats == null) {
    // Neutral placeholder until the first snapshot lands: the title never
    // shows the UDID and never flickers through a temporary «iPhone».
    return l10n.deviceNamePending;
  }
  return devicePlatformLabel(l10n, device.platform);
}

String devicePlatformLabel(AppLocalizations l10n, DetectedPlatform platform) =>
    switch (platform) {
      DetectedPlatform.android => l10n.devicePlatformAndroid,
      DetectedPlatform.ios => l10n.devicePlatformIos,
      DetectedPlatform.unknown => l10n.devicePlatformUnknown,
    };

String deviceModeLabel(AppLocalizations l10n, DeviceMode mode) =>
    switch (mode) {
      DeviceMode.normal => l10n.deviceModeNormal,
      DeviceMode.recovery => l10n.deviceModeRecovery,
      DeviceMode.dfu => l10n.deviceModeDfu,
    };

String deviceIssueText(AppLocalizations l10n, DeviceIssue issue) =>
    switch (issue) {
      DeviceIssue.androidUnauthorized => l10n.deviceIssueUnauthorized,
      DeviceIssue.androidNoPermissions => l10n.deviceIssueNoPermissions,
      DeviceIssue.androidDebuggingDisabled => l10n.deviceIssueDebuggingDisabled,
      DeviceIssue.iosTrustRequired => l10n.deviceIssueTrust,
      DeviceIssue.toolsMissing => l10n.deviceIssueToolsMissing,
    };

/// One row of a device group: a formatted value or an unavailable marker
/// with the reason that goes into the «Недоступно (N)» block.
@immutable
class DeviceRowData {
  const DeviceRowData(
    this.label,
    this.value, {
    this.field,
    this.copyable = false,
    this.estimated = false,
    this.unavailable = false,
    this.reason,
    this.tooltip,
    this.sourceText,
    this.secondaryText,
  }) : assert(
         unavailable || value != '',
         'a device row must have a value or be marked unavailable',
       );

  final String label;
  final String value;
  final String? field;
  final bool copyable;
  final bool estimated;
  final bool unavailable;

  /// Why the value is missing (shown in the tile and the tooltip).
  final String? reason;

  /// Provenance source for a present value (tooltip).
  final String? tooltip;

  /// Muted secondary/source lines shown under a value (used by GPU row).
  final String? sourceText;
  final String? secondaryText;
}

/// A titled group of [DeviceRowData].
@immutable
class DeviceRowGroup {
  const DeviceRowGroup(this.title, this.rows);

  final String title;
  final List<DeviceRowData> rows;
}

/// One device: a summary strip (title, mode, status banner, refresh) and the
/// data groups. Unavailable rows collapse into «Недоступно (N)» and render
/// as [UnavailableTile]s with what is missing and why.
class DeviceCard extends StatelessWidget {
  const DeviceCard({
    required this.device,
    required this.title,
    required this.status,
    required this.stats,
    required this.onRefresh,
    this.updatedAt,
    this.loading = false,
    this.groupsInRow = false,
    this.refreshLabel,
    super.key,
  });

  final DeviceIdentity device;

  /// Stable display name resolved once by the screen (never the raw id).
  final String title;

  final DeviceStatus status;
  final DeviceStats? stats;
  final DateTime? updatedAt;
  final VoidCallback? onRefresh;
  final bool loading;
  final bool groupsInRow;
  final String? refreshLabel;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final groups = buildDeviceGroups(device, stats, l10n);
    final visible = <DeviceRowGroup>[];
    final unavailableRows = <DeviceRowData>[];
    for (final group in groups) {
      final filled = group.rows
          .where((row) => !row.unavailable)
          .toList(growable: false);
      final missing = group.rows
          .where((row) => row.unavailable)
          .toList(growable: false);
      visible.add(DeviceRowGroup(group.title, filled));
      unavailableRows.addAll(missing);
    }
    final showSkeleton = loading && stats == null;
    final theme = Theme.of(context);

    const cardPadding = EdgeInsets.fromLTRB(
      AppTokens.space6,
      AppTokens.space5,
      AppTokens.space6,
      AppTokens.space4,
    ); // 24 / 20 / 24 / 16 — header-to-first-row gap is exactly 16 px
    const cardBodyPadding = EdgeInsets.fromLTRB(
      AppTokens.space6,
      0,
      AppTokens.space6,
      AppTokens.space5,
    ); // 24 / 0 / 24 / 20 — bottom padding 20 px
    final titleStyle = theme.textTheme.titleMedium!.copyWith(
      fontSize: 16,
      fontWeight: FontWeight.w600,
    );
    final cardSurface = theme.colorScheme.surfaceContainerLow;
    final quietSurface = theme.colorScheme.surfaceContainerLowest;
    final cardBorderColor = theme.colorScheme.onSurface.withValues(alpha: 0.10);

    Widget groupPane(int index) {
      final group = visible[index];
      return _StaggeredEntrance(
        index: index + 1,
        child: AppSection(
          id: 'device-${device.key}-group-$index',
          title: group.title,
          titleStyle: titleStyle,
          flatSurface: true,
          surfaceColor: cardSurface,
          surfaceBorderColor: cardBorderColor,
          surfaceRadius: 16,
          headerMinHeight: 40,
          padding: cardPadding,
          bodyPadding: cardBodyPadding,
          child: showSkeleton
              ? const DeviceSkeleton(rows: 4)
              : Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (group.rows.isEmpty)
                      Text(
                        l10n.deviceUnavailable,
                        key: ValueKey('group-empty-$index'),
                        style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          color: AppThemeColors.of(context).secondaryText,
                        ),
                      )
                    else
                      for (var r = 0; r < group.rows.length; r++)
                        _rowWidget(
                          context,
                          l10n,
                          group.rows[r],
                          key: ValueKey(
                            'device-row-${group.rows[r].field ?? r}-$r',
                          ),
                        ),
                  ],
                ),
        ),
      );
    }

    final Widget cardsBlock;
    if (groupsInRow) {
      final rowItems = <Widget>[];
      for (var i = 0; i < visible.length; i++) {
        if (i > 0) rowItems.add(const SizedBox(width: _deviceGridGap));
        rowItems.add(Expanded(child: groupPane(i)));
      }
      cardsBlock = Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: rowItems,
      );
    } else {
      final colItems = <Widget>[];
      for (var i = 0; i < visible.length; i++) {
        if (i > 0) colItems.add(const SizedBox(height: _deviceGridGap));
        colItems.add(groupPane(i));
      }
      cardsBlock = Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: colItems,
      );
    }

    final headerPane = AppSection(
      id: 'device-${device.key}-header',
      title: title,
      titleStyle: titleStyle,
      flatSurface: true,
      surfaceColor: cardSurface,
      surfaceBorderColor: cardBorderColor,
      surfaceRadius: 16,
      headerMinHeight: 40,
      padding: cardPadding,
      bodyPadding: cardBodyPadding,
      summary: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(deviceModeLabel(l10n, device.mode)),
          if (onRefresh != null) ...[
            const SizedBox(width: AppTokens.space2),
            IconButton(
              key: ValueKey('device-refresh-${device.key}'),
              tooltip: refreshLabel ?? l10n.deviceRefresh,
              onPressed: loading ? null : onRefresh,
              icon: const Icon(Icons.refresh, size: 18),
              constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
              padding: EdgeInsets.zero,
            ),
          ],
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          StatusBanner(
            compact: true,
            status: status.kind == DeviceStatusKind.ready && onRefresh != null
                ? status.copyWith(actionLabel: null, onAction: null)
                : status,
          ),
          const SizedBox(height: AppTokens.space3),
          _HeaderMetaLine(
            updatedAt: status.kind == DeviceStatusKind.ready ? updatedAt : null,
            stats: stats,
          ),
        ],
      ),
    );

    final columnItems = <Widget>[
      headerPane,
      const SizedBox(height: _deviceGridGap),
      cardsBlock,
    ];
    if (unavailableRows.isNotEmpty) {
      columnItems.add(const SizedBox(height: _deviceGridGap));
      columnItems.add(
        _StaggeredEntrance(
          index: visible.length + 1,
          child: AppExpandablePanel(
            key: ValueKey('unavailable-panel-${device.key}'),
            title: Text(
              l10n.deviceUnavailableGroup(unavailableRows.length),
              style: titleStyle.copyWith(
                color: AppThemeColors.of(context).secondaryText,
              ),
            ),
            flatSurface: true,
            backgroundColor: quietSurface,
            borderColor: cardBorderColor,
            headerMinHeight: 40,
            headerPadding: cardPadding,
            contentPadding: cardBodyPadding,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (final row in unavailableRows)
                  UnavailableTile(
                    label: row.label,
                    reason: row.reason ?? l10n.deviceReasonNotSupported,
                  ),
              ],
            ),
          ),
        ),
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: columnItems,
    );
  }

  Widget _rowWidget(
    BuildContext context,
    AppLocalizations l10n,
    DeviceRowData row, {
    Key? key,
  }) {
    return _DeviceValueCell(key: key, row: row, l10n: l10n, stats: stats);
  }
}

/// Calm diagnostic-presentation cell for «Общее», «Батарея», «Память и сеть».
/// Presentation only — values, sources and [buildDeviceGroups] are unchanged.
class _DeviceValueCell extends StatelessWidget {
  const _DeviceValueCell({
    required this.row,
    required this.l10n,
    required this.stats,
    super.key,
  });

  final DeviceRowData row;
  final AppLocalizations l10n;
  final DeviceStats? stats;

  static String _capitalize(String s) =>
      s.isEmpty ? s : '${s.substring(0, 1).toUpperCase()}${s.substring(1)}';

  static String? _healthText(AppLocalizations l10n, String? h) => switch (h) {
    'good' => l10n.deviceHealthGood,
    'overheat' => l10n.deviceHealthOverheat,
    'dead' => l10n.deviceHealthDead,
    'overvoltage' => l10n.deviceHealthOvervoltage,
    'failure' => l10n.deviceHealthFailure,
    'cold' => l10n.deviceHealthCold,
    _ => null,
  };

  Widget _textValue(
    BuildContext context, {
    required TextStyle baseStyle,
    required bool monospace,
  }) {
    final style = monospace
        ? baseStyle.copyWith(
            fontFamily: 'Consolas',
            fontFamilyFallback: const ['Menlo', 'monospace'],
          )
        : baseStyle;
    final match = RegExp(r'^(.*?)(\s(?:мА·ч|мА|мВ|В|ГБ|МБ|Гц|МГц|°C|GB|MB))$')
        .firstMatch(row.value);
    if (match != null && !monospace) {
      final unitColor = (style.color ?? Theme.of(context).colorScheme.onSurface)
          .withValues(alpha: 0.72);
      return Text.rich(
        TextSpan(
          children: [
            TextSpan(text: match.group(1)!, style: style),
            TextSpan(
              text: match.group(2)!,
              style: style.copyWith(color: unitColor),
            ),
          ],
        ),
        textAlign: TextAlign.end,
        maxLines: 2,
        softWrap: true,
      );
    }
    return Text(
      row.value,
      textAlign: TextAlign.end,
      maxLines: 2,
      softWrap: true,
      style: style,
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final tokens = AppThemeColors.of(context);
    final scheme = theme.colorScheme;
    final successColor = LiquidGlassTheme.success(theme.brightness);

    final labelStyle = theme.textTheme.bodyMedium!.copyWith(
      color: tokens.secondaryText,
    );
    final valueStyle = theme.textTheme.bodyMedium!.copyWith(
      color: scheme.onSurface,
      fontWeight: FontWeight.w500,
      fontFeatures: const [FontFeature.tabularFigures()],
    );
    final secondaryStyle = theme.textTheme.bodySmall!.copyWith(
      color: tokens.secondaryText,
      fontFeatures: const [FontFeature.tabularFigures()],
    );

    Widget valueChild;
    if (row.unavailable) {
      valueChild = Row(
        mainAxisSize: MainAxisSize.min,
        mainAxisAlignment: MainAxisAlignment.end,
        children: [
          Flexible(
            child: Text(
              l10n.deviceChipUnavailable,
              textAlign: TextAlign.end,
              maxLines: 2,
              style: valueStyle.copyWith(color: tokens.unavailableValue),
            ),
          ),
          const SizedBox(width: AppTokens.space1),
          Icon(Icons.info_outline, size: 14, color: tokens.unavailableValue),
        ],
      );
    } else if (row.field == 'connection' &&
        row.value == l10n.deviceConnectionUsb) {
      valueChild = Align(
        alignment: Alignment.centerRight,
        child: _MiniPill(
          label: row.value,
          color: scheme.onSurface,
          backgroundColor: tokens.bannerNeutralBackground.withValues(
            alpha: 0.85,
          ),
        ),
      );
    } else if (row.field == 'state' && row.value == 'device') {
      valueChild = Align(
        alignment: Alignment.centerRight,
        child: _MiniPill(
          label: row.value,
          color: successColor,
          backgroundColor: successColor.withValues(alpha: 0.13),
        ),
      );
    } else if (row.field == 'battery' && stats?.batteryLevel != null) {
      final health = _healthText(l10n, stats!.batteryHealth);
      valueChild = Wrap(
        alignment: WrapAlignment.end,
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: AppTokens.space2,
        runSpacing: AppTokens.space1,
        children: [
          Text(
            '${stats!.batteryLevel}%',
            textAlign: TextAlign.end,
            style: theme.textTheme.titleLarge?.copyWith(
              color: scheme.onSurface,
              fontWeight: FontWeight.w700,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
          if (health != null)
            _MiniPill(
              label: _capitalize(health),
              color: successColor,
              backgroundColor: successColor.withValues(alpha: 0.13),
            ),
        ],
      );
    } else if (row.field == 'gpu') {
      final tinySource = theme.textTheme.labelSmall?.copyWith(
        color: tokens.secondaryText.withValues(alpha: 0.85),
      );
      valueChild = Align(
        alignment: Alignment.centerRight,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            Text(
              row.value,
              textAlign: TextAlign.end,
              maxLines: 2,
              style: valueStyle,
            ),
            if (row.secondaryText != null && row.secondaryText!.isNotEmpty) ...[
              const SizedBox(height: 2),
              Text(
                row.secondaryText!,
                textAlign: TextAlign.end,
                style: secondaryStyle,
              ),
            ],
            if (row.sourceText != null && row.sourceText!.isNotEmpty) ...[
              const SizedBox(height: 2),
              Text(
                row.sourceText!,
                textAlign: TextAlign.end,
                maxLines: 2,
                style: tinySource,
              ),
            ],
          ],
        ),
      );
    } else if ((row.field == 'ram' || row.field == 'storage') &&
        stats != null) {
      final String? primary;
      String? secondary;
      if (row.field == 'ram' && stats!.ramTotalKb != null) {
        primary = _formatDeviceBytes(stats!.ramTotalKb! * 1024, l10n);
        if (stats!.ramAvailableKb != null) {
          secondary =
              '${l10n.deviceFreePrefix} ${_formatDeviceBytes(stats!.ramAvailableKb! * 1024, l10n)}';
        }
      } else if (row.field == 'storage' && stats!.storageTotalBytes != null) {
        primary = _formatDeviceBytes(stats!.storageTotalBytes!, l10n);
        if (stats!.storageFreeBytes != null) {
          secondary =
              '${l10n.deviceFreePrefix} ${_formatDeviceBytes(stats!.storageFreeBytes!, l10n)}';
        }
      } else {
        primary = null;
      }
      valueChild = primary == null
          ? Align(
              alignment: Alignment.centerRight,
              child: _textValue(
                context,
                baseStyle: valueStyle,
                monospace: false,
              ),
            )
          : Wrap(
              alignment: WrapAlignment.end,
              crossAxisAlignment: WrapCrossAlignment.end,
              spacing: AppTokens.space2,
              runSpacing: 2,
              children: [
                Text.rich(
                  TextSpan(
                    children: [
                      TextSpan(
                        text: primary.substring(0, primary.indexOf(' ')),
                      ),
                      TextSpan(
                        text: primary.substring(primary.indexOf(' ')),
                        style: valueStyle.copyWith(
                          fontWeight: FontWeight.w400,
                          color: tokens.secondaryText,
                        ),
                      ),
                    ],
                  ),
                  textAlign: TextAlign.end,
                  style: valueStyle.copyWith(fontWeight: FontWeight.w600),
                ),
                if (secondary != null)
                  Text(
                    secondary,
                    textAlign: TextAlign.end,
                    style: secondaryStyle,
                  ),
              ],
            );
    } else if (row.field == 'wifi' &&
        stats?.wifiEnabled != false &&
        (stats?.wifiSsid != null || stats?.wifiIp != null)) {
      final ssid = stats?.wifiSsid;
      final ip = stats?.wifiIp;
      valueChild = Wrap(
        alignment: WrapAlignment.end,
        crossAxisAlignment: WrapCrossAlignment.end,
        spacing: AppTokens.space2,
        runSpacing: 2,
        children: [
          if (ssid != null)
            Text(
              '"$ssid"',
              textAlign: TextAlign.end,
              maxLines: 2,
              style: valueStyle.copyWith(fontWeight: FontWeight.w600),
            ),
          if (ip != null)
            Text(ip, textAlign: TextAlign.end, style: secondaryStyle),
        ],
      );
    } else {
      valueChild = Align(
        alignment: Alignment.centerRight,
        child: _textValue(
          context,
          baseStyle: valueStyle,
          monospace: row.field == 'serial',
        ),
      );
    }

    if (!row.unavailable) {
      valueChild = Tooltip(
        message: row.tooltip ?? row.value,
        child: valueChild,
      );
    } else if (row.reason != null) {
      valueChild = Tooltip(message: row.reason!, child: valueChild);
    }

    return ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 40),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: AppTokens.space1),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            Expanded(
              flex: row.field == 'gpu' ? 4 : 5,
              child: Text(row.label, style: labelStyle),
            ),
            const SizedBox(width: AppTokens.space3),
            Expanded(flex: row.field == 'gpu' ? 8 : 7, child: valueChild),
            Padding(
              padding: const EdgeInsets.only(left: AppTokens.space1),
              child: SizedBox(
                width: 32,
                height: 32,
                child: row.copyable && !row.unavailable
                    ? Center(
                        child: _DeviceCopyIconButton(
                          value: row.value,
                          tooltip: l10n.deviceCopy,
                        ),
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

/// Compact status/type capsule: light translucent fill, no glow.
class _MiniPill extends StatelessWidget {
  const _MiniPill({
    required this.label,
    required this.color,
    required this.backgroundColor,
  });

  final String label;
  final Color color;
  final Color backgroundColor;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
    decoration: BoxDecoration(
      color: backgroundColor,
      borderRadius: BorderRadius.circular(AppTokens.radiusCapsule),
    ),
    child: Text(
      label,
      maxLines: 1,
      softWrap: false,
      style: themeLabelStyle(context, color),
    ),
  );

  static TextStyle? themeLabelStyle(BuildContext context, Color color) =>
      Theme.of(context).textTheme.labelSmall
          ?.copyWith(color: color, fontWeight: FontWeight.w600);
}

/// Simple copy button for the identifier row (vertically centered slot).
class _DeviceCopyIconButton extends StatefulWidget {
  const _DeviceCopyIconButton({required this.value, required this.tooltip});

  final String value;
  final String tooltip;

  @override
  State<_DeviceCopyIconButton> createState() => _DeviceCopyIconButtonState();
}

class _DeviceCopyIconButtonState extends State<_DeviceCopyIconButton> {
  bool _copied = false;

  @override
  Widget build(BuildContext context) {
    final color = AppThemeColors.of(context).infoIcon;
    return IconButton(
      tooltip: _copied ? 'OK' : widget.tooltip,
      visualDensity: VisualDensity.compact,
      padding: EdgeInsets.zero,
      constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
      iconSize: 16,
      icon: Icon(_copied ? Icons.check : Icons.copy, size: 16, color: color),
      onPressed: () async {
        await Clipboard.setData(ClipboardData(text: widget.value));
        if (!mounted) return;
        setState(() => _copied = true);
        await Future<void>.delayed(const Duration(seconds: 2));
        if (mounted) setState(() => _copied = false);
      },
    );
  }
}

/// Single grid gap (24 px: inside 24–28 range, multiple of 4 and 8) used by
/// spacing between blocks — never as individual card margins.
const double _deviceGridGap = AppTokens.space6;

/// One combined muted secondary line: «обновлено … · Производитель … · Версия ОС …».
/// Ticks locally once per second so time labels stay fresh.
class _HeaderMetaLine extends StatefulWidget {
  const _HeaderMetaLine({required this.updatedAt, required this.stats});

  final DateTime? updatedAt;
  final DeviceStats? stats;

  @override
  State<_HeaderMetaLine> createState() => _HeaderMetaLineState();
}

class _HeaderMetaLineState extends State<_HeaderMetaLine> {
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    if (widget.updatedAt != null) {
      _timer = Timer.periodic(const Duration(seconds: 1), (_) {
        if (mounted) setState(() {});
      });
    }
  }

  @override
  void didUpdateWidget(_HeaderMetaLine oldWidget) {
    super.didUpdateWidget(oldWidget);
    final hadTimer = _timer != null;
    final needsTimer = widget.updatedAt != null;
    if (needsTimer && !hadTimer) {
      _timer = Timer.periodic(const Duration(seconds: 1), (_) {
        if (mounted) setState(() {});
      });
    } else if (!needsTimer && hadTimer) {
      _timer?.cancel();
      _timer = null;
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final tokens = AppThemeColors.of(context);
    final s = widget.stats;
    final osParts = <String>[
      if (s?.osVersion != null) s!.osVersion!,
      if (s?.osSdk != null) 'API ${s!.osSdk!}',
    ];
    final spans = <InlineSpan>[];
    if (widget.updatedAt != null) {
      final age = DateTime.now().difference(widget.updatedAt!);
      final seconds = age.inSeconds < 0 ? 0 : age.inSeconds;
      final stale = age >= const Duration(seconds: 30);
      var ago = seconds < 1
          ? l10n.deviceUpdatedJustNow
          : l10n.deviceUpdatedAgo(seconds);
      if (stale) ago = '$ago · ${l10n.deviceStatusStale}';
      spans.add(TextSpan(text: ago));
      if (s?.manufacturer != null || osParts.isNotEmpty) {
        spans.add(const TextSpan(text: ' · '));
      }
    }
    if (s?.manufacturer != null) {
      spans.add(
        TextSpan(text: '${l10n.deviceRowManufacturer} ${s!.manufacturer}'),
      );
      if (osParts.isNotEmpty) spans.add(const TextSpan(text: ' · '));
    }
    if (osParts.isNotEmpty) {
      spans.add(TextSpan(text: '${l10n.deviceRowOs} ${osParts.join(' · ')}'));
    }
    final text = Text.rich(
      key: const ValueKey('updated-ago'),
      TextSpan(text: '', children: spans),
      style: theme.textTheme.bodySmall?.copyWith(color: tokens.secondaryText),
      maxLines: 2,
      overflow: TextOverflow.clip,
      softWrap: true,
    );
    return Align(
      alignment: Alignment.centerLeft,
      child: KeyedSubtree(
        key: const ValueKey('device-key-fields'),
        child: text,
      ),
    );
  }
}

String _formatDeviceBytes(int bytes, AppLocalizations l10n) {
  if (bytes >= 1024 * 1024 * 1024) {
    return '${(bytes / (1024 * 1024 * 1024)).toStringAsFixed(1)} ${l10n.deviceUnitGb}';
  }
  return '${(bytes / (1024 * 1024)).round()} ${l10n.deviceUnitMb}';
}

/// Builds the three data groups of one device from the merged snapshot.
/// Exposed for tests: a row is either filled or `unavailable` with a reason,
/// never an empty string.
List<DeviceRowGroup> buildDeviceGroups(
  DeviceIdentity device,
  DeviceStats? stats,
  AppLocalizations l10n,
) {
  final helper = _GroupBuilder(device, stats, l10n);
  return helper.build();
}

class _GroupBuilder {
  _GroupBuilder(this.device, this.stats, this.l10n);

  final DeviceIdentity device;
  final DeviceStats? stats;
  final AppLocalizations l10n;

  List<DeviceRowGroup> build() {
    final maxPercent = stats?.batteryWearPercent == null
        ? null
        : stats!.batteryWearPercent!.toStringAsFixed(0);
    final wear = stats?.batteryWearPercent == null
        ? null
        : (100 - stats!.batteryWearPercent!).round();
    final wearEstimated =
        stats?.provenance['batteryWearPercent']?.source.contains('analytics') ==
        true;
    return [
      DeviceRowGroup(l10n.deviceGroupGeneral, [
        DeviceRowData(
          l10n.deviceRowId,
          device.id,
          field: 'serial',
          copyable: true,
          tooltip: device.id,
        ),
        DeviceRowData(
          l10n.deviceRowConnection,
          device.connection == DeviceConnection.usb
              ? l10n.deviceConnectionUsb
              : l10n.deviceConnectionWifi,
          field: 'connection',
        ),
        if (device.state != null)
          DeviceRowData(l10n.deviceStateRow, device.state!, field: 'state'),
        _identified(l10n.deviceRowImei, stats?.imei, 'imei'),
        _identified(l10n.deviceRowMeid, stats?.meid, 'meid'),
        _identified(l10n.deviceRowWifiMac, stats?.wifiMac, 'wifiMac'),
        _identified(l10n.deviceRowBtMac, stats?.bluetoothMac, 'bluetoothMac'),
      ]),
      DeviceRowGroup(l10n.deviceGroupBattery, [
        _row(
          l10n.deviceRowBattery,
          _batteryValue(),
          'battery',
          sources: const ['battery'],
        ),
        _row(
          l10n.deviceRowCharging,
          _chargingValue(),
          'charging',
          sources: const ['battery'],
        ),
        _row(
          l10n.deviceRowBatteryHealthCapacity,
          maxPercent == null ? null : '$maxPercent%',
          'batteryWearPercent',
          sources: const ['ios-analytics', 'battery'],
          estimated: wearEstimated,
          tooltip: stats?.provenance['batteryWearPercent']?.source,
        ),
        _row(
          l10n.deviceRowWear,
          wear == null ? null : '$wear%',
          'batteryWearWear',
          sources: const ['ios-analytics', 'battery'],
        ),
        _row(
          l10n.deviceRowCycles,
          stats?.batteryCycles?.toString(),
          'batteryCycles',
          sources: const ['battery', 'healthd', 'ios-analytics'],
        ),
        _row(
          l10n.deviceRowCapacity,
          stats?.batteryCapacityMah == null
              ? null
              : '${stats!.batteryCapacityMah} ${l10n.deviceUnitMah}',
          'batteryCapacityMah',
          sources: const ['battery', 'ios-mah'],
        ),
        _row(
          l10n.deviceRowDesignCapacity,
          stats?.batteryDesignCapacityMah == null
              ? null
              : '${stats!.batteryDesignCapacityMah} ${l10n.deviceUnitMah}',
          'batteryDesignCapacityMah',
          sources: const ['ios-mah', 'battery', 'sysfs'],
          estimated:
              stats?.provenance['batteryDesignCapacityMah']?.reference == true,
          tooltip:
              stats?.provenance['batteryDesignCapacityMah']?.reference == true
              ? l10n.deviceReferenceValue
              : stats?.provenance['batteryDesignCapacityMah']?.source,
        ),
        _row(
          l10n.deviceRowVoltage,
          stats?.batteryVoltageMv == null
              ? null
              : '${(stats!.batteryVoltageMv! / 1000).toStringAsFixed(2)} В',
          'batteryVoltageMv',
          sources: const ['sysfs', 'ios-battery', 'battery'],
          tooltip: stats?.provenance['batteryVoltageMv']?.source,
        ),
        _row(
          l10n.deviceRowCurrent,
          stats?.batteryCurrentMa == null
              ? null
              : '${stats!.batteryCurrentMa} мА',
          'batteryCurrentMa',
          sources: const ['sysfs', 'ios-battery', 'battery'],
          tooltip: stats?.provenance['batteryCurrentMa']?.source,
        ),
        _row(
          l10n.deviceRowTemperature,
          stats?.batteryTemperatureC == null
              ? null
              : '${stats!.batteryTemperatureC!.toStringAsFixed(1)} °C',
          'batteryTemperatureC',
          sources: const ['battery', 'sysfs', 'ios-battery'],
          tooltip: stats?.provenance['batteryTemperatureC']?.source,
        ),
      ]),
      DeviceRowGroup(l10n.deviceGroupMemory, [
        _row(l10n.deviceRowRam, _ramValue(), 'ram', sources: const ['meminfo']),
        _row(
          l10n.deviceRowStorage,
          _storageValue(),
          'storage',
          sources: const ['storage'],
        ),
        _row(l10n.deviceRowWifi, _wifiValue(), 'wifi', sources: const ['wifi']),
        if (_gpuRow() case final DeviceRowData gpu) gpu,
        _row(
          l10n.deviceRowUptime,
          _uptimeValue(),
          'uptime',
          sources: const ['uptime'],
        ),
      ]),
    ];
  }

  DeviceRowData? _gpuRow() {
    final g = stats?.gpuReading;
    if (g == null) return null;
    if (g.kind == GpuLoadKind.unavailable) {
      return DeviceRowData(
        'GPU',
        '',
        field: 'gpu',
        unavailable: true,
        reason: g.reason ?? l10n.deviceReasonNotSupported,
      );
    }
    switch (g.kind) {
      case GpuLoadKind.utilization:
        final pct = (g.value ?? 0).round();
        return DeviceRowData(
          'GPU',
          'Загрузка GPU: $pct%',
          field: 'gpu',
          sourceText: g.source,
          tooltip: g.source,
        );
      case GpuLoadKind.frequency:
        final mhz = (g.value ?? 0).round();
        return DeviceRowData(
          'GPU',
          'Частота GPU: $mhz МГц',
          field: 'gpu',
          secondaryText: g.reason ?? 'нагрузка недоступна',
          sourceText: g.source,
          tooltip: g.source,
        );
      case GpuLoadKind.frameStats:
        final val = (g.value ?? 0).toStringAsFixed(1);
        final p50 = g.extra['p50Ms'];
        final p50Text = p50 != null
            ? ' · P50 ${p50 is double ? p50.toStringAsFixed(0) : p50} мс'
            : '';
        return DeviceRowData(
          'GPU',
          'Медленные: $val%',
          field: 'gpu',
          secondaryText: 'не общая загрузка GPU$p50Text',
          sourceText: g.source,
          tooltip: g.reason ?? g.source,
        );
      case GpuLoadKind.unavailable:
        return null;
    }
  }

  String _reason(List<String> sources) {
    for (final source in sources) {
      final reason = stats?.unavailable[source];
      if (reason != null) {
        return statsReasonText(l10n, reason) ?? l10n.deviceReasonNotSupported;
      }
    }
    return l10n.deviceReasonNotSupported;
  }

  DeviceRowData _row(
    String label,
    String? value,
    String field, {
    required List<String> sources,
    bool estimated = false,
    String? tooltip,
  }) {
    final available = value != null && value.isNotEmpty;
    return DeviceRowData(
      label,
      available ? value : '',
      field: field,
      estimated: estimated,
      unavailable: !available,
      reason: available ? null : _reason(sources),
      tooltip: available ? tooltip : null,
    );
  }

  DeviceRowData _identified(String label, String? value, String field) {
    if (value != null && value.trim().isNotEmpty) {
      return DeviceRowData(label, value, field: field, copyable: true);
    }
    final restricted =
        device.platform == DetectedPlatform.android &&
        (int.tryParse(stats?.osSdk ?? '') ?? 0) >= 29;
    return DeviceRowData(
      label,
      '',
      field: field,
      unavailable: true,
      reason: restricted ? l10n.deviceRestrictedAndroid : _reason([field]),
    );
  }

  String? _batteryValue() {
    final s = stats;
    if (s == null) return null;
    final parts = <String>[
      if (s.batteryLevel != null) '${s.batteryLevel}%',
      if (s.batteryHealth != null) _healthLabel(s.batteryHealth!),
    ];
    return parts.isEmpty ? null : parts.join(' · ');
  }

  String? _chargingValue() {
    final s = stats;
    if (s == null) return null;
    if (s.charging == null && s.chargeStatus == null) return null;
    if (s.charging == true) return l10n.deviceChargingViaPower;
    if (s.charging == false && s.chargeStatus == null) {
      return l10n.deviceChargeNotCharging;
    }
    return switch (s.chargeStatus) {
      'charging' => l10n.deviceChargeCharging,
      'discharging' => l10n.deviceChargeDischarging,
      'full' => l10n.deviceChargeFull,
      'not charging' => l10n.deviceChargeNotCharging,
      _ => l10n.deviceChargeUnknown,
    };
  }

  String? _ramValue() {
    final total = stats?.ramTotalKb;
    if (total == null) return null;
    final available = stats?.ramAvailableKb;
    final free = available == null
        ? null
        : _formatBytes(available * 1024, l10n);
    return '${_formatBytes(total * 1024, l10n)}'
        '${free == null ? '' : ' · ${l10n.deviceFreePrefix} $free'}';
  }

  String? _storageValue() {
    final total = stats?.storageTotalBytes;
    if (total == null) return null;
    final freeText = stats?.storageFreeBytes == null
        ? null
        : _formatBytes(stats!.storageFreeBytes!, l10n);
    return '${_formatBytes(total, l10n)}'
        '${freeText == null ? '' : ' · ${l10n.deviceFreePrefix} $freeText'}';
  }

  String? _wifiValue() {
    final s = stats;
    if (s == null) return null;
    if (s.wifiEnabled == false) return l10n.deviceWifiOff;
    final parts = <String>[
      if (s.wifiSsid != null) '"${s.wifiSsid!}"',
      if (s.wifiIp != null) s.wifiIp!,
    ];
    return parts.isEmpty ? null : parts.join(' · ');
  }

  String? _uptimeValue() {
    final seconds = stats?.uptimeSeconds;
    if (seconds == null) return null;
    return l10n.deviceUptimeFormat(seconds ~/ 3600, (seconds % 3600) ~/ 60);
  }

  String _healthLabel(String health) => switch (health) {
    'good' => l10n.deviceHealthGood,
    'overheat' => l10n.deviceHealthOverheat,
    'dead' => l10n.deviceHealthDead,
    'overvoltage' => l10n.deviceHealthOvervoltage,
    'failure' => l10n.deviceHealthFailure,
    'cold' => l10n.deviceHealthCold,
    _ => l10n.deviceHealthUnknown,
  };

  static String _formatBytes(int bytes, AppLocalizations l10n) {
    if (bytes >= 1024 * 1024 * 1024) {
      return '${(bytes / (1024 * 1024 * 1024)).toStringAsFixed(1)} '
          '${l10n.deviceUnitGb}';
    }
    return '${(bytes / (1024 * 1024)).round()} ${l10n.deviceUnitMb}';
  }
}

/// Compact key-fields line in the device header: manufacturer and OS
/// version right under the model. While the first snapshot is in flight the
/// values are quiet skeleton bars instead of a row of «—».
class DeviceKeyFields extends StatelessWidget {
  const DeviceKeyFields({
    required this.device,
    required this.stats,
    this.loading = false,
    super.key,
  });

  final DeviceIdentity device;
  final DeviceStats? stats;
  final bool loading;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final tokens = AppThemeColors.of(context);
    if (loading && stats == null) {
      return const Wrap(
        key: ValueKey('device-key-fields-skeleton'),
        spacing: AppTokens.space5,
        runSpacing: AppTokens.space1,
        children: [_KeySkeleton(width: 110), _KeySkeleton(width: 140)],
      );
    }
    final osParts = <String>[
      if (stats?.osVersion != null) stats!.osVersion!,
      if (stats?.osSdk != null) 'API ${stats!.osSdk!}',
    ];
    final fields = <({String label, String value, String? tooltip})>[
      (
        label: l10n.deviceRowManufacturer,
        value: stats?.manufacturer ?? '—',
        tooltip:
            stats?.provenance['model']?.source ??
            statsReasonText(l10n, stats?.unavailable['model']) ??
            l10n.deviceReasonNotSupported,
      ),
      (
        label: l10n.deviceRowOs,
        value: osParts.isEmpty ? '—' : osParts.join(' · '),
        tooltip:
            stats?.provenance['os']?.source ??
            statsReasonText(l10n, stats?.unavailable['os']) ??
            l10n.deviceReasonNotSupported,
      ),
    ];
    return Wrap(
      key: const ValueKey('device-key-fields'),
      spacing: AppTokens.space5,
      runSpacing: AppTokens.space1,
      children: [
        for (final field in fields)
          Row(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Text(
                field.label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: tokens.secondaryText,
                ),
              ),
              const SizedBox(width: AppTokens.space2),
              Tooltip(
                message: field.tooltip,
                child: Text(
                  field.value,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: field.value == '—'
                        ? tokens.unavailableValue
                        : theme.colorScheme.onSurface,
                    fontWeight: FontWeight.w500,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
              ),
            ],
          ),
      ],
    );
  }
}

class _KeySkeleton extends StatelessWidget {
  const _KeySkeleton({required this.width});

  final double width;

  @override
  Widget build(BuildContext context) {
    final tokens = AppThemeColors.of(context);
    return Container(
      width: width,
      height: 14,
      decoration: BoxDecoration(
        color: tokens.ringTrack.withValues(alpha: 0.35),
        borderRadius: BorderRadius.circular(AppTokens.space2),
      ),
    );
  }
}

/// Skeleton placeholder rows with a shimmer sweep while the first snapshot
/// is in flight (reduce motion → static bars). The height matches the real
/// rows so the card does not jump when the data lands.
class DeviceSkeleton extends StatefulWidget {
  const DeviceSkeleton({required this.rows, super.key});

  final int rows;

  @override
  State<DeviceSkeleton> createState() => _DeviceSkeletonState();
}

class _DeviceSkeletonState extends State<DeviceSkeleton>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1200),
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!MediaQuery.disableAnimationsOf(context) && !_controller.isAnimating) {
      _controller.repeat();
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final tokens = AppThemeColors.of(context);
    final base = tokens.ringTrack.withValues(alpha: 0.28);
    final highlight = theme.colorScheme.onSurfaceVariant.withValues(
      alpha: 0.24,
    );
    Widget bar(double width) => ClipRRect(
      borderRadius: BorderRadius.circular(AppTokens.space2),
      child: SizedBox(
        height: 12,
        width: width,
        child: AnimatedBuilder(
          animation: _controller,
          builder: (context, _) => DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment(-1 - 2 * _controller.value + 1, 0),
                end: Alignment(1 - 2 * _controller.value + 1, 0),
                colors: [base, highlight, base],
              ),
            ),
          ),
        ),
      ),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (var i = 0; i < widget.rows; i++)
          ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 44),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: AppTokens.space2),
              child: Row(
                children: [bar(120), const Spacer(), bar(96 + i * 12)],
              ),
            ),
          ),
      ],
    );
  }
}

/// Cascading entrance: fade + slide by the stagger token (reduce motion →
/// instant).
class _StaggeredEntrance extends StatelessWidget {
  const _StaggeredEntrance({required this.index, required this.child});

  final int index;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final reduced = MediaQuery.disableAnimationsOf(context);
    if (reduced) return child;
    final delay = MotionDurations.staggerDelay(index);
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: MotionDurations.slow + delay,
      curve: Interval(
        delay.inMilliseconds /
            (MotionDurations.slow.inMilliseconds + delay.inMilliseconds),
        1,
        curve: MotionCurves.enter,
      ),
      builder: (context, value, child) => Opacity(
        opacity: value.clamp(0, 1),
        child: Transform.translate(
          offset: Offset(0, (1 - value) * 12),
          child: child,
        ),
      ),
      child: child,
    );
  }
}

/// Ring + tile summary of one device: «Циклы / Температура / Напряжение».
/// Kept in this file so the device screen and tests share one geometry.
class DeviceSummaryCard extends StatelessWidget {
  const DeviceSummaryCard({
    required this.device,
    required this.title,
    required this.stats,
    required this.loading,
    required this.onRetry,
    this.compact = false,
    this.updatedAt,
    super.key,
  });

  final DeviceIdentity device;
  final String title;
  final DeviceStats? stats;
  final bool loading;
  final VoidCallback onRetry;
  final bool compact;
  final DateTime? updatedAt;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final tokens = AppThemeColors.of(context);
    final wear = stats?.batteryWearPercent;
    final level = stats?.batteryLevel;
    final ringPercent = wear ?? level?.toDouble();
    final ringShowsCharge = wear == null && level != null;
    final batteryCovered =
        stats != null &&
        (stats!.batteryCycles != null ||
            stats!.batteryTemperatureC != null ||
            stats!.batteryVoltageMv != null);
    final hasError =
        stats != null &&
        !batteryCovered &&
        stats!.unavailable.values.any(
          (reason) => reason == StatsUnavailableReason.commandFailed,
        );
    final unavailable = stats?.unavailable;
    final ringSize = compact
        ? AppDimens.deviceBatteryRingCompactSize
        : AppDimens.deviceBatteryRingSize;
    return AppSection(
      id: 'device-summary-${device.key}',
      title: title,
      summary: Text(l10n.deviceGroupBattery),
      child: loading && stats == null
          ? const DeviceSkeleton(rows: 3)
          : Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    Column(
                      children: [
                        BatteryRing(
                          percent: ringPercent,
                          size: ringSize,
                          mode: ringShowsCharge
                              ? BatteryRingMode.charge
                              : BatteryRingMode.health,
                          unknownTooltip: l10n.deviceReasonNotSupported,
                        ),
                        if (ringShowsCharge) ...[
                          const SizedBox(height: AppTokens.space1),
                          SizedBox(
                            width: ringSize,
                            child: Text(
                              l10n.deviceRingCharge,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: tokens.secondaryText,
                              ),
                              textAlign: TextAlign.center,
                            ),
                          ),
                        ],
                      ],
                    ),
                    const SizedBox(width: AppTokens.space4),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          _SummaryTile(
                            label: l10n.deviceRowCycles,
                            value: stats?.batteryCycles?.toString(),
                            tooltip: statsReasonText(
                              l10n,
                              unavailable?['battery'],
                            ),
                          ),
                          _SummaryTile(
                            label: l10n.deviceRowTemperature,
                            value: stats?.batteryTemperatureC == null
                                ? null
                                : '${stats!.batteryTemperatureC!.toStringAsFixed(1)} °C',
                            tooltip: statsReasonText(
                              l10n,
                              unavailable?['battery'] ?? unavailable?['sysfs'],
                            ),
                          ),
                          _SummaryTile(
                            label: l10n.deviceRowVoltage,
                            value: stats?.batteryVoltageMv == null
                                ? null
                                : '${(stats!.batteryVoltageMv! / 1000).toStringAsFixed(2)} В',
                            tooltip: statsReasonText(
                              l10n,
                              unavailable?['sysfs'],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                if (hasError) ...[
                  const SizedBox(height: AppTokens.space2),
                  Row(
                    children: [
                      _StatusChip(
                        label: l10n.deviceChipError,
                        color: theme.colorScheme.error,
                      ),
                      const Spacer(),
                      TextButton(
                        onPressed: onRetry,
                        child: Text(l10n.deviceRetry),
                      ),
                    ],
                  ),
                ],
              ],
            ),
    );
  }
}

/// One summary tile: the label over the animated value. A missing value is
/// the muted «—» marker with a tooltip carrying the reason.
class _SummaryTile extends StatelessWidget {
  const _SummaryTile({required this.label, this.value, this.tooltip});

  final String label;
  final String? value;
  final String? tooltip;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final tokens = AppThemeColors.of(context);
    final valueText = Text(
      value ?? '—',
      key: ValueKey('summary-value-$label-${value ?? '—'}'),
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      textAlign: TextAlign.end,
      style: theme.textTheme.bodyMedium?.copyWith(
        color: value == null
            ? tokens.unavailableValue
            : theme.colorScheme.onSurface,
        fontFeatures: const [FontFeature.tabularFigures()],
      ),
    );
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: AppTokens.space1),
      child: Row(
        children: [
          Flexible(
            flex: 5,
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.bodySmall?.copyWith(
                color: tokens.secondaryText,
              ),
            ),
          ),
          const SizedBox(width: AppTokens.space2),
          Flexible(
            flex: 4,
            child: Align(
              alignment: Alignment.centerRight,
              child: AnimatedSwitcher(
                duration: MotionDurations.fast,
                child: tooltip == null
                    ? valueText
                    : Tooltip(message: tooltip!, child: valueText),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// The gray/estimated/error chip (status chips of the device screen).
class _StatusChip extends StatelessWidget {
  const _StatusChip({required this.label, required this.color});

  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: AppTokens.space2,
        vertical: 2,
      ),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(AppTokens.radiusCapsule),
      ),
      child: Text(
        label,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: Theme.of(context).textTheme.labelSmall
            ?.copyWith(color: color, fontWeight: AppTokens.weightSemibold),
      ),
    );
  }
}

/// Keeps the glass warning/success tokens referenced from one place for the
/// device widgets that need them (status banner uses the same helpers).
Color deviceStatusColor(Brightness brightness, DeviceStatusKind kind) =>
    switch (kind) {
      DeviceStatusKind.loading => LiquidGlassTheme.mutedForeground(brightness),
      DeviceStatusKind.ready => LiquidGlassTheme.success(brightness),
      DeviceStatusKind.probeMissing => LiquidGlassTheme.warning(brightness),
      DeviceStatusKind.disconnected ||
      DeviceStatusKind.error => LiquidGlassTheme.warning(brightness),
    };
