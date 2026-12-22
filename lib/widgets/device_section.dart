import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../l10n/app_localizations.dart';
import '../models/device.dart';
import '../services/device/adb_binary.dart';
import '../services/device/android_provider.dart';
import '../services/device/battery_probe.dart';
import '../services/device/battery_probe_service.dart';
import '../services/device/device_detector.dart';
import '../services/device/device_log.dart';
import '../services/device/diagnostics_report.dart';
import '../services/device/device_provider.dart';
import '../services/device/ios_provider.dart';
import '../services/device/restore/restore_controller.dart';
import '../services/updater/update_bootstrap.dart';
import '../theme/app_dimens.dart';
import '../theme/design_tokens.dart';
import '../theme/liquid_glass_theme.dart';
import '../ui/motion/motion.dart';
import 'app_notice.dart';
import 'app_section.dart';
import 'app_motion.dart';
import 'glass_surface.dart' show GlassModeScope, GlassSurfaceButton;
import 'restore_pane.dart';

/// Starts the [DeviceDetector] while the «Устройство» section is on screen
/// and stops it when the section unloads — the spec's event-driven model:
/// streams run only while they can be seen, the 4 s fallback poll never
/// runs in the background.
class DeviceSectionScope extends StatefulWidget {
  const DeviceSectionScope({
    required this.detector,
    required this.child,
    super.key,
  });

  final DeviceDetector detector;
  final Widget child;

  @override
  State<DeviceSectionScope> createState() => _DeviceSectionScopeState();
}

class _DeviceSectionScopeState extends State<DeviceSectionScope> {
  @override
  void initState() {
    super.initState();
    unawaited(widget.detector.start());
  }

  @override
  void didUpdateWidget(DeviceSectionScope oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.detector != widget.detector) {
      unawaited(oldWidget.detector.stop());
      unawaited(widget.detector.start());
    }
  }

  @override
  void dispose() {
    unawaited(widget.detector.stop());
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

/// DeviceProvider for a device, chosen by the unified identity.
DeviceProvider providerFor(DeviceIdentity device, DeviceProvider? override) =>
    switch (device.platform) {
      DetectedPlatform.android => override ?? AndroidDeviceProvider(),
      DetectedPlatform.ios => override ?? IosDeviceProvider(),
      DetectedPlatform.unknown => override ?? AndroidDeviceProvider(),
    };

/// Localized wording of a statistics-source failure, null when the source
/// did not report an error. Shared by the value rows, the header key fields
/// and the summary tiles so «—» never hides its reason.
String? _statsReasonText(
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

/// Whether the «Устройство» screen uses the very-wide rail layout: the
/// «Информация» pane takes the full width and the summary plus «Прошивка»
/// share a right-hand rail. A Recovery/DFU iPhone keeps the classic 50/50
/// split so the restore flow keeps its width.
bool deviceUsesRailLayout(double width, Iterable<DeviceIdentity> devices) {
  if (width < AppDimens.deviceRailBreakpoint) return false;
  return !devices.any(
    (device) =>
        device.platform == DetectedPlatform.ios &&
        (device.mode == DeviceMode.recovery || device.mode == DeviceMode.dfu),
  );
}

/// «Информация об устройствах»: the pane heading plus glass cards per
/// connected device. The stats snapshot lives HERE (one fetch per device),
/// the cards and the right-side summary panel are views over it — a fetch
/// is never duplicated for the summary.
class DeviceInfoCards extends StatefulWidget {
  const DeviceInfoCards({
    required this.detector,
    this.statsProvider,
    this.exportSave,
    this.probeService,
    this.firmwareAside,
    super.key,
  });

  final DeviceDetector detector;

  /// Overrides the platform provider (tests inject a stub; production uses
  /// [AndroidDeviceProvider] per card).
  final DeviceProvider? statsProvider;

  /// Overrides the diagnostics save flow (tests inject a stub so no system
  /// dialog opens; production uses [FilePicker.saveFile]).
  final Future<Object?> Function(String fileName, String content)? exportSave;

  /// Battery probe lifecycle (install/run/read/uninstall). Null disables
  /// the probe entirely — widget tests stay adb-free by default; production
  /// passes [BatteryProbeService.production] from app.dart.
  final BatteryProbeService? probeService;

  /// «Прошивка» pane shown inside the right-hand rail under the summary on
  /// very wide windows (≥ [AppDimens.deviceRailBreakpoint]). Null keeps the
  /// two-pane split owned by the screen (app.dart). The pane widget stays
  /// owned by the screen; only its placement moves into the rail.
  final Widget? firmwareAside;

  @override
  State<DeviceInfoCards> createState() => _DeviceInfoCardsState();
}

class _DeviceInfoCardsState extends State<DeviceInfoCards> {
  /// One snapshot per device key; null while the first round is in flight.
  final Map<String, DeviceStats?> _stats = {};

  /// Devices with a collection round in flight («Обновить», «Повторить»).
  final Set<String> _loading = {};

  /// Serials already covered by the startup residue sweep («приложение
  /// завершилось аварийно → проверить пакет зонда при следующем запуске»).
  final Set<String> _sweptSerials = {};

  /// Bumped after every stats round so the probe status rows re-query the
  /// device (the auto cycle installs and removes the probe silently).
  int _probeRevision = 0;

  BatteryProbeService? get _probeService => widget.probeService;

  @override
  void initState() {
    super.initState();
    _refreshAll();
  }

  @override
  void didUpdateWidget(DeviceInfoCards oldWidget) {
    super.didUpdateWidget(oldWidget);
    _refreshAll();
  }

  void _refreshAll() {
    final probe = _probeService;
    if (probe != null) {
      // Startup / reconnect sweep: check the probe package on every newly
      // seen Android serial and remove it (crash leftover guarantee).
      final unswept = widget.detector.devices
          .where(
            (device) =>
                device.platform == DetectedPlatform.android &&
                !_sweptSerials.contains(device.id),
          )
          .map((device) => device.id)
          .toList();
      if (unswept.isNotEmpty) {
        _sweptSerials.addAll(unswept);
        unawaited(probe.cleanupDevices(unswept));
      }
    }
    for (final device in widget.detector.devices) {
      unawaited(_refresh(device));
    }
  }

  Future<void> _refresh(DeviceIdentity device) async {
    if (device.mode != DeviceMode.normal) return;
    setState(() => _loading.add(device.key));
    var stats = await providerFor(device, widget.statsProvider).stats(device);
    // The probe runs once per device per session; its measured battery
    // values take priority over dumpsys/sysfs (provenance names the probe).
    if (_probeService != null) {
      final report = await _probeService!.collectOnce(device);
      if (report != null) stats = mergeProbeStats(stats, report);
    }
    if (!mounted) return;
    setState(() {
      _stats[device.key] = stats;
      _loading.remove(device.key);
      _probeRevision++;
    });
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return ListenableBuilder(
      listenable: widget.detector,
      builder: (context, _) {
        final devices = widget.detector.devices;
        if (devices.isEmpty && widget.firmwareAside == null) {
          return AppSection(
            id: 'device-info',
            title: l10n.deviceSectionTitle,
            child: DeviceEmptyState(
              icon: Icons.usb,
              title: l10n.deviceEmptyTitle,
              body: l10n.deviceEmptyBody,
            ),
          );
        }
        final theme = Theme.of(context);
        // Heading: the pane title with the export actions as glass buttons
        // on the same line, right-aligned (plan item 4). Wrap keeps the
        // single line on wide windows and drops the buttons below the title
        // instead of overflowing on a narrow phone.
        final heading = Wrap(
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          runSpacing: AppTokens.space2,
          children: [
            Text(l10n.deviceSectionTitle, style: theme.textTheme.titleLarge),
            DiagnosticsExportButton(
              detector: widget.detector,
              saveReport: widget.exportSave,
            ),
          ],
        );
        // Cards depend on the window width (groups in a row on very wide
        // windows), so they build inside the [LayoutBuilder].
        Widget cardsColumnFor(bool groupsInRow) => devices.isEmpty
            ? AppSection(
                id: 'device-info',
                title: null,
                child: DeviceEmptyState(
                  icon: Icons.usb,
                  title: l10n.deviceEmptyTitle,
                  body: l10n.deviceEmptyBody,
                ),
              )
            : Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (final device in devices)
                    _DeviceCard(
                      device: device,
                      stats: _stats[device.key],
                      loading: _loading.contains(device.key),
                      onRefresh: () => unawaited(_refresh(device)),
                      groupsInRow: groupsInRow,
                      probeControl:
                          _probeService == null ||
                              device.platform == DetectedPlatform.ios
                          ? null
                          : _ProbeControl(
                              key: ValueKey('probe-${device.key}'),
                              device: device,
                              service: _probeService!,
                              revision: _probeRevision,
                            ),
                    ),
                ],
              );
        // The summary panel rides on the right on wide windows; on narrow
        // ones it becomes a strip under the cards. On very wide windows
        // (≥ deviceRailBreakpoint) the whole «Информация» pane takes the
        // screen width and the summary plus «Прошивка» share a right-hand
        // rail, so the cards stop losing half the window to an almost-empty
        // firmware pane.
        return LayoutBuilder(
          builder: (context, constraints) {
            final width = constraints.maxWidth;
            final wide = width >= AppDimens.deviceSummaryBreakpoint;
            final groupsInRow = width >= AppDimens.deviceGroupsRowBreakpoint;
            final cardsColumn = cardsColumnFor(groupsInRow);
            final summary = _SummaryPanel(
              devices: devices,
              statsOf: (device) => _stats[device.key],
              loading: (device) => _loading.contains(device.key),
              onRetry: (device) => unawaited(_refresh(device)),
              statsProvider: widget.statsProvider,
              compact: !wide,
            );
            if (wide) {
              final rail = widget.firmwareAside != null
                  ? SizedBox(
                      width: AppDimens.deviceRailWidth,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          summary,
                          const SizedBox(height: AppTokens.space4),
                          widget.firmwareAside!,
                        ],
                      ),
                    )
                  : SizedBox(
                      width: AppDimens.deviceSummaryPanelWidth,
                      child: summary,
                    );
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  heading,
                  const SizedBox(height: AppTokens.space4),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(child: cardsColumn),
                      const SizedBox(width: AppTokens.space4),
                      rail,
                    ],
                  ),
                ],
              );
            }
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                heading,
                const SizedBox(height: AppTokens.space4),
                summary,
                const SizedBox(height: AppTokens.space4),
                cardsColumn,
              ],
            );
          },
        );
      },
    );
  }
}

/// «Прошивка»: reachable only for an iPhone. Recovery/DFU devices get the
/// full idevicerestore flow; a normal-mode iPhone gets the Recovery entry
/// instructions (collapsed into an expandable block); anything else keeps
/// the explanatory empty state.
class DeviceFirmwarePane extends StatelessWidget {
  const DeviceFirmwarePane({
    required this.detector,
    required this.controllerFor,
    super.key,
  });

  final DeviceDetector detector;

  /// App-owned controllers: switching tabs never kills a restore in flight.
  final RestoreController Function(DeviceIdentity device) controllerFor;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return ListenableBuilder(
      listenable: detector,
      builder: (context, _) {
        final firmwareTargets = detector.devices
            .where(
              (device) =>
                  device.platform == DetectedPlatform.ios &&
                  (device.mode == DeviceMode.recovery ||
                      device.mode == DeviceMode.dfu),
            )
            .toList();
        if (firmwareTargets.isNotEmpty) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (final device in firmwareTargets)
                Padding(
                  padding: const EdgeInsets.only(bottom: AppTokens.space4),
                  child: RestorePane(controller: controllerFor(device)),
                ),
            ],
          );
        }
        final normalIphones = detector.devices
            .where(
              (device) =>
                  device.platform == DetectedPlatform.ios &&
                  device.mode == DeviceMode.normal,
            )
            .toList();
        if (normalIphones.isNotEmpty) {
          return AppExpandablePanel(
            title: Text(l10n.deviceRecoveryHint),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(l10n.restoreNormalModeIntro),
                const SizedBox(height: AppTokens.space2),
                Text(l10n.restoreNormalModeSteps),
              ],
            ),
          );
        }
        return DeviceEmptyState(
          icon: Icons.system_update_outlined,
          title: l10n.deviceFirmwareEmptyTitle,
          body: l10n.deviceFirmwareEmptyBody,
        );
      },
    );
  }
}

/// The quiet icon-title-body empty state; the same pattern as the journal's
/// empty state, extracted so both «Устройство» panes share one look.
class DeviceEmptyState extends StatelessWidget {
  const DeviceEmptyState({
    required this.icon,
    required this.title,
    required this.body,
    super.key,
  });

  final IconData icon;
  final String title;
  final String body;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: AppTokens.space6),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Icon(
            icon,
            size: AppTokens.space10,
            color: theme.colorScheme.onSurfaceVariant,
          ),
          const SizedBox(height: AppTokens.space3),
          Text(
            title,
            style: theme.textTheme.titleMedium,
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: AppTokens.space1),
          Text(
            body,
            style: theme.textTheme.bodyMedium,
            textAlign: TextAlign.center,
          ),
        ],
      ),
    );
  }
}

/// «Экспорт диагностики»: collects the [DiagnosticsReport] text and saves
/// it through the same `FilePicker.saveFile` flow the journal/JSON export
/// uses ([saveReport] injection keeps widget tests off the system dialog).
/// The same plain TextButton look the device pane already uses for actions.
class DiagnosticsExportButton extends StatelessWidget {
  const DiagnosticsExportButton({
    required this.detector,
    this.saveReport,
    this.saveJson,
    this.appVersion,
    super.key,
  });

  final DeviceDetector detector;

  /// Overrides the save flow (tests); production uses [FilePicker.saveFile]
  /// (returns the picked [Uri], null on cancel — same as the journal export).
  final Future<Object?> Function(String fileName, String content)? saveReport;

  /// Overrides the baked app version (tests); defaults to the same
  /// [UpdateBootstrap.versionString] the About pane shows.
  final String? appVersion;

  /// Overrides the JSON save flow (tests); production uses
  /// [FilePicker.saveFile] with the .json extension.
  final Future<Object?> Function(String fileName, String content)? saveJson;

  Future<void> _export(BuildContext context) async {
    final adb = AdbBinaryResolver();
    await adb.resolve();
    final stats = <String, DeviceStats>{};
    for (final device in detector.devices) {
      if (device.mode != DeviceMode.normal) continue;
      stats[device.key] =
          (await providerFor(device, null).stats(device)) ??
          const DeviceStats();
    }
    final content = DiagnosticsReport.build(
      appVersion: appVersion ?? UpdateBootstrap.versionString,
      platform: Platform.operatingSystem,
      adbPath: adb.lastPath,
      adbSource: adb.resolvedFrom,
      devices: detector.devices,
      statsOf: (device) => stats[device.key],
      log: DeviceLog.instance,
    );
    final now = DateTime.now();
    String two(int v) => v.toString().padLeft(2, '0');
    final fileName =
        'diagnostics-report-${now.year}-${two(now.month)}-${two(now.day)}'
        '-${two(now.hour)}${two(now.minute)}.txt';
    try {
      final Future<Object?> Function(String, String) save =
          saveReport ??
          ((fileName, content) =>
              _saveThroughFilePicker(context, fileName, content));
      await save(fileName, content);
    } on Object {
      // Saving is best-effort: a cancelled/failed dialog stays silent here,
      // the same way the journal export degrades without crashing.
    }
  }

  /// Collects the same snapshot as the text report, but as the iMazing-style
  /// JSON payload (full values, provenance, reasons).
  Future<void> _exportJson(BuildContext context) async {
    final adb = AdbBinaryResolver();
    await adb.resolve();
    final stats = <String, DeviceStats>{};
    for (final device in detector.devices) {
      if (device.mode != DeviceMode.normal) continue;
      stats[device.key] =
          (await providerFor(device, null).stats(device)) ??
          const DeviceStats();
    }
    final now = DateTime.now();
    String two(int v) => v.toString().padLeft(2, '0');
    final fileName =
        'diagnostics-${now.year}-${two(now.month)}-${two(now.day)}'
        '-${two(now.hour)}${two(now.minute)}.json';
    try {
      final Future<Object?> Function(String, String) save =
          saveJson ??
          ((fileName, content) =>
              _saveThroughFilePicker(context, fileName, content, json: true));
      await save(
        fileName,
        DiagnosticsReport.buildJson(
          appVersion: appVersion ?? UpdateBootstrap.versionString,
          platform: Platform.operatingSystem,
          devices: detector.devices,
          statsOf: (device) => stats[device.key],
        ),
      );
    } on Object {
      // Saving is best-effort: a cancelled/failed dialog stays silent here.
    }
  }

  Future<Object?> _saveThroughFilePicker(
    BuildContext context,
    String fileName,
    String content, {
    bool json = false,
  }) {
    final l10n = AppLocalizations.of(context);
    return FilePicker.saveFile(
      dialogTitle: l10n.deviceExportDiagnostics,
      fileName: fileName,
      bytes: Uint8List.fromList(utf8.encode(content)),
      mimeType: json ? 'application/json' : 'text/plain',
      darwinOptions: DarwinOptions(saveExtensions: [json ? 'json' : 'txt']),
      windowsOptions: WindowsOptions(saveExtensions: [json ? 'json' : 'txt']),
      linuxOptions: LinuxOptions(saveExtensions: [json ? 'json' : 'txt']),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final mode = GlassModeScope.of(context);
    // Wrap, not Row: on a phone-width window the two glass buttons do not
    // fit on one line and drop to the next line instead of overflowing.
    // Secondary style: label only (no leading icon), so both buttons plus
    // the RU heading still fit one line at 1100 px.
    return Wrap(
      spacing: AppTokens.space2,
      runSpacing: AppTokens.space2,
      children: [
        GlassSurfaceButton(
          mode: mode,
          quality: LiquidGlassTheme.scrollingContentQuality,
          height: AppDimens.controlHeight,
          padding: const EdgeInsets.symmetric(horizontal: AppTokens.space4),
          semanticLabel: l10n.deviceExportDiagnostics,
          onPressed: () => unawaited(_export(context)),
          child: Text(l10n.deviceExportDiagnostics),
        ),
        GlassSurfaceButton(
          mode: mode,
          quality: LiquidGlassTheme.scrollingContentQuality,
          height: AppDimens.controlHeight,
          padding: const EdgeInsets.symmetric(horizontal: AppTokens.space4),
          semanticLabel: l10n.deviceExportJson,
          onPressed: () => unawaited(_exportJson(context)),
          child: Text(l10n.deviceExportJson),
        ),
      ],
    );
  }
}

/// One device: a summary strip (model, mode, refresh) and three group
/// cards — «Общее», «Батарея», «Память и сеть» — each with cascading
/// entrance, monospace values with copy, source tooltips and status chips.
/// Rows that carry no value collapse into «Недоступно (N)».
class _DeviceCard extends StatelessWidget {
  const _DeviceCard({
    required this.device,
    required this.stats,
    required this.loading,
    required this.onRefresh,
    this.groupsInRow = false,
    this.probeControl,
  });

  final DeviceIdentity device;
  final DeviceStats? stats;
  final bool loading;
  final VoidCallback onRefresh;

  /// Very wide window: the three groups («Общее / Батарея / Память и сеть»)
  /// share one row instead of stacking, so the extra card width turns into
  /// visible data instead of blank space.
  final bool groupsInRow;

  /// Battery probe status/removal control (Android only, null when the
  /// probe is disabled).
  final Widget? probeControl;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);

    // Full row sets per group; the unavailable ones move to the collapsed
    // «Недоступно (N)» block (the plan: empty rows never bury live data).
    final groups = _groups(l10n);
    final visible = <_RowGroup>[];
    final unavailableRows = <_DeviceRow>[];
    for (final group in groups) {
      final filled = group.rows.where((row) => !row.unavailable).toList();
      final missing = group.rows.where((row) => row.unavailable).toList();
      visible.add(_RowGroup(group.title, filled));
      unavailableRows.addAll(missing);
    }

    final issue = device.issue;
    Widget groupPane(int index) => _StaggeredEntrance(
      index: index + 1,
      child: Padding(
        padding: const EdgeInsets.only(bottom: AppTokens.space4),
        child: AppSection(
          id: 'device-${device.key}-group-$index',
          title: visible[index].title,
          child: loading && stats == null
              ? const _ShimmerGroup(rows: 4)
              : Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    for (var r = 0; r < visible[index].rows.length; r++)
                      _DeviceValueRow(
                        key: ValueKey(
                          'device-row-${visible[index].rows[r].field ?? r}-$r',
                        ),
                        row: visible[index].rows[r],
                        stats: stats,
                      ),
                  ],
                ),
        ),
      ),
    );
    return Padding(
      padding: const EdgeInsets.only(bottom: AppTokens.space4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Header strip: model + mode + refresh + the compact key-fields
          // line (manufacturer, OS) so the «Общее» values stay visible
          // before the groups scroll into view.
          AppSection(
            id: 'device-${device.key}-header',
            title:
                device.model ??
                stats?.model ??
                _platformLabel(l10n, device.platform),
            summary: Text(_modeLabel(l10n, device.mode)),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    if (loading)
                      const SizedBox(
                        width: 14,
                        height: 14,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    else
                      const Icon(Icons.devices_other, size: 18),
                    const Spacer(),
                    if (probeControl != null)
                      Padding(
                        padding: const EdgeInsets.only(right: AppTokens.space2),
                        child: probeControl,
                      ),
                    TextButton.icon(
                      onPressed: loading ? null : onRefresh,
                      icon: const Icon(Icons.refresh),
                      label: Text(l10n.deviceRefresh),
                    ),
                  ],
                ),
                const SizedBox(height: AppTokens.space2),
                _DeviceKeyFields(device: device, stats: stats),
              ],
            ),
          ),
          // The critical issue notice sits right under the device header —
          // a probe that dropped mid-run must never hide under the battery
          // groups — and carries the refresh action next to its icon.
          if (issue != null)
            _StaggeredEntrance(
              index: 1,
              child: Padding(
                padding: const EdgeInsets.only(bottom: AppTokens.space4),
                child: AppNotice(
                  color: LiquidGlassTheme.warning(theme.brightness),
                  text: _issueText(l10n, issue),
                  actionLabel: l10n.deviceRefresh,
                  onAction: loading ? null : onRefresh,
                ),
              ),
            ),
          if (groupsInRow)
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                for (var i = 0; i < visible.length; i++)
                  Expanded(child: groupPane(i)),
              ],
            )
          else
            for (var i = 0; i < visible.length; i++) groupPane(i),
          if (unavailableRows.isNotEmpty)
            _StaggeredEntrance(
              index: visible.length + 1,
              child: AppExpandablePanel(
                title: Text(
                  l10n.deviceUnavailableGroup(unavailableRows.length),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    for (final row in unavailableRows)
                      _DeviceValueRow(row: row, stats: stats, muted: true),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }

  /// The three groups with data-side semantics applied: «Состояние батареи»
  /// is the maximum-capacity percent, «Износ» derives as 100 − value;
  /// «Текущий заряд» is the charge counter. Unavailable rows keep their
  /// field key so the collapsed block can offer «Повторить».
  List<_RowGroup> _groups(AppLocalizations l10n) {
    final stats = this.stats;
    String? maxPercent = stats?.batteryWearPercent == null
        ? null
        : stats!.batteryWearPercent!.toStringAsFixed(0);
    final wear = stats?.batteryWearPercent == null
        ? null
        : (100 - stats!.batteryWearPercent!).round();
    return [
      // Manufacturer and OS live in the header's compact key-fields line;
      // «Общее» keeps the identity and connectivity rows.
      _RowGroup(l10n.deviceGroupGeneral, [
        _DeviceRow(
          l10n.deviceRowId,
          device.id,
          field: 'serial',
          copyable: true,
        ),
        _DeviceRow(
          l10n.deviceRowConnection,
          device.connection == DeviceConnection.usb
              ? l10n.deviceConnectionUsb
              : l10n.deviceConnectionWifi,
          field: 'connection',
        ),
        if (device.state != null)
          _DeviceRow(l10n.deviceStateRow, device.state!, field: 'state'),
        _identifiedRow(l10n, l10n.deviceRowImei, stats?.imei, 'imei'),
        _identifiedRow(l10n, l10n.deviceRowMeid, stats?.meid, 'meid'),
        _identifiedRow(l10n, l10n.deviceRowWifiMac, stats?.wifiMac, 'wifiMac'),
        _identifiedRow(
          l10n,
          l10n.deviceRowBtMac,
          stats?.bluetoothMac,
          'bluetoothMac',
        ),
      ]),
      _RowGroup(l10n.deviceGroupBattery, [
        _DeviceRow(
          l10n.deviceRowBattery,
          _batteryValue(stats, l10n),
          field: 'battery',
        ),
        _DeviceRow(
          l10n.deviceRowCharging,
          _chargingValue(stats, l10n),
          field: 'charging',
        ),
        _DeviceRow(
          l10n.deviceRowBatteryHealthCapacity,
          maxPercent == null ? '' : '$maxPercent%',
          field: 'batteryWearPercent',
          unavailable: maxPercent == null,
          estimated:
              stats?.provenance['batteryWearPercent']?.source.contains(
                'analytics',
              ) ==
              true,
        ),
        _DeviceRow(
          l10n.deviceRowWear,
          wear == null ? '' : '$wear%',
          field: 'batteryWearWear',
          unavailable: wear == null,
        ),
        _DeviceRow(
          l10n.deviceRowCycles,
          _cyclesValue(stats, l10n),
          field: 'batteryCycles',
        ),
        _DeviceRow(
          l10n.deviceRowCapacity,
          _capacityValue(stats, l10n),
          field: 'batteryCapacityMah',
        ),
        _DeviceRow(
          l10n.deviceRowDesignCapacity,
          _designCapacityValue(stats, l10n),
          field: 'batteryDesignCapacityMah',
          estimated:
              stats?.provenance['batteryDesignCapacityMah']?.reference == true,
        ),
        _DeviceRow(
          l10n.deviceRowVoltage,
          _voltageValue(stats, l10n),
          field: 'batteryVoltageMv',
        ),
        _DeviceRow(
          l10n.deviceRowCurrent,
          _currentValue(stats, l10n),
          field: 'batteryCurrentMa',
        ),
        _DeviceRow(
          l10n.deviceRowTemperature,
          _temperatureValue(stats, l10n),
          field: 'batteryTemperatureC',
        ),
      ]),
      _RowGroup(l10n.deviceGroupMemory, [
        _DeviceRow(l10n.deviceRowRam, _ramValue(stats, l10n), field: 'ram'),
        _DeviceRow(
          l10n.deviceRowStorage,
          _storageValue(stats, l10n),
          field: 'storage',
        ),
        _DeviceRow(l10n.deviceRowWifi, _wifiValue(stats, l10n), field: 'wifi'),
        _DeviceRow(
          l10n.deviceRowUptime,
          _uptimeValue(stats, l10n),
          field: 'uptime',
        ),
      ]),
    ];
  }

  String _batteryValue(DeviceStats? stats, AppLocalizations l10n) {
    if (stats == null) return _notAvailable(l10n, stats, 'battery');
    final parts = <String>[
      if (stats.batteryLevel != null) '${stats.batteryLevel}%',
      if (stats.batteryHealth != null) _healthLabel(l10n, stats.batteryHealth!),
    ];
    return parts.isEmpty
        ? _notAvailable(l10n, stats, 'battery')
        : parts.join(' · ');
  }

  String _chargingValue(DeviceStats? stats, AppLocalizations l10n) {
    if (stats == null) return _notAvailable(l10n, stats, 'battery');
    if (stats.charging == null && stats.chargeStatus == null) {
      return _notAvailable(l10n, stats, 'battery');
    }
    if (stats.charging == true) return l10n.deviceChargingViaPower;
    if (stats.charging == false && stats.chargeStatus == null) {
      return l10n.deviceChargeNotCharging;
    }
    return switch (stats.chargeStatus) {
      'charging' => l10n.deviceChargeCharging,
      'discharging' => l10n.deviceChargeDischarging,
      'full' => l10n.deviceChargeFull,
      'not charging' => l10n.deviceChargeNotCharging,
      _ => l10n.deviceChargeUnknown,
    };
  }

  String _cyclesValue(DeviceStats? stats, AppLocalizations l10n) =>
      stats?.batteryCycles?.toString() ?? _notAvailable(l10n, stats, 'battery');

  String _capacityValue(DeviceStats? stats, AppLocalizations l10n) =>
      stats?.batteryCapacityMah == null
      ? _notAvailable(l10n, stats, 'battery')
      : '${stats!.batteryCapacityMah} ${l10n.deviceUnitMah}';

  String _designCapacityValue(DeviceStats? stats, AppLocalizations l10n) {
    final design = stats?.batteryDesignCapacityMah;
    if (design == null) return _notAvailable(l10n, stats, 'ios-mah');
    return '$design ${l10n.deviceUnitMah}';
  }

  String _voltageValue(DeviceStats? stats, AppLocalizations l10n) {
    final mv = stats?.batteryVoltageMv;
    if (mv == null) return _notAvailable(l10n, stats, 'sysfs');
    return '${(mv / 1000).toStringAsFixed(2)} В';
  }

  String _currentValue(DeviceStats? stats, AppLocalizations l10n) {
    final ma = stats?.batteryCurrentMa;
    if (ma == null) return _notAvailable(l10n, stats, 'sysfs');
    return '$ma мА';
  }

  String _temperatureValue(DeviceStats? stats, AppLocalizations l10n) {
    final temp = stats?.batteryTemperatureC;
    if (temp == null) {
      return _notAvailableAny(l10n, stats, const ['battery', 'sysfs']);
    }
    return '${temp.toStringAsFixed(1)} °C';
  }

  /// «недоступно» с причиной первого сработавшего источника из списка
  /// (текст ошибки живёт в журнале и тултипе, не в таблице).
  String _notAvailableAny(
    AppLocalizations l10n,
    DeviceStats? stats,
    List<String> sources,
  ) {
    for (final source in sources) {
      final reason = stats?.unavailable[source];
      if (reason != null) {
        return '${l10n.deviceUnavailable} · ${_statsReasonText(l10n, reason)}';
      }
    }
    return l10n.deviceUnavailable;
  }

  String _notAvailable(
    AppLocalizations l10n,
    DeviceStats? stats,
    String source,
  ) {
    final reason =
        stats?.unavailable[source] ??
        (stats == null ? null : StatsUnavailableReason.notSupported);
    if (reason == null) return l10n.deviceUnavailable;
    return '${l10n.deviceUnavailable} · ${_statsReasonText(l10n, reason)}';
  }

  String _ramValue(DeviceStats? stats, AppLocalizations l10n) {
    final total = stats?.ramTotalKb;
    if (total == null) return _notAvailable(l10n, stats, 'meminfo');
    final available = stats?.ramAvailableKb;
    final free = available == null
        ? null
        : _formatBytes(available * 1024, l10n);
    return '${_formatBytes(total * 1024, l10n)}'
        '${free == null ? '' : ' · ${l10n.deviceFreePrefix} $free'}';
  }

  String _storageValue(DeviceStats? stats, AppLocalizations l10n) {
    final total = stats?.storageTotalBytes;
    if (total == null) return _notAvailable(l10n, stats, 'storage');
    final freeText = stats?.storageFreeBytes == null
        ? null
        : _formatBytes(stats!.storageFreeBytes!, l10n);
    return '${_formatBytes(total, l10n)}'
        '${freeText == null ? '' : ' · ${l10n.deviceFreePrefix} $freeText'}';
  }

  String _wifiValue(DeviceStats? stats, AppLocalizations l10n) {
    if (stats == null) return _notAvailable(l10n, stats, 'wifi');
    if (stats.wifiEnabled == false) return l10n.deviceWifiOff;
    final parts = <String>[
      if (stats.wifiSsid != null) '"${stats.wifiSsid!}"',
      if (stats.wifiIp != null) stats.wifiIp!,
    ];
    return parts.isEmpty
        ? _notAvailable(l10n, stats, 'wifi')
        : parts.join(' · ');
  }

  String _uptimeValue(DeviceStats? stats, AppLocalizations l10n) {
    final seconds = stats?.uptimeSeconds;
    if (seconds == null) return _notAvailable(l10n, stats, 'uptime');
    return l10n.deviceUptimeFormat(seconds ~/ 3600, (seconds % 3600) ~/ 60);
  }

  String _healthLabel(AppLocalizations l10n, String health) => switch (health) {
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

  static String _platformLabel(
    AppLocalizations l10n,
    DetectedPlatform platform,
  ) => switch (platform) {
    DetectedPlatform.android => l10n.devicePlatformAndroid,
    DetectedPlatform.ios => l10n.devicePlatformIos,
    DetectedPlatform.unknown => l10n.devicePlatformUnknown,
  };

  static String _modeLabel(AppLocalizations l10n, DeviceMode mode) =>
      switch (mode) {
        DeviceMode.normal => l10n.deviceModeNormal,
        DeviceMode.recovery => l10n.deviceModeRecovery,
        DeviceMode.dfu => l10n.deviceModeDfu,
      };

  static String _issueText(AppLocalizations l10n, DeviceIssue issue) =>
      switch (issue) {
        DeviceIssue.androidUnauthorized => l10n.deviceIssueUnauthorized,
        DeviceIssue.androidNoPermissions => l10n.deviceIssueNoPermissions,
        DeviceIssue.androidDebuggingDisabled =>
          l10n.deviceIssueDebuggingDisabled,
        DeviceIssue.iosTrustRequired => l10n.deviceIssueTrust,
        DeviceIssue.toolsMissing => l10n.deviceIssueToolsMissing,
      };

  /// Android 10+ privacy: a missing wireless identifier is the system's
  /// restriction, shown as its own marker instead of «—».
  _DeviceRow _identifiedRow(
    AppLocalizations l10n,
    String label,
    String? value,
    String field,
  ) {
    if (value != null) {
      return _DeviceRow(label, value, field: field, copyable: true);
    }
    if (device.platform == DetectedPlatform.android &&
        (int.tryParse(stats?.osSdk ?? '') ?? 0) >= 29) {
      return _DeviceRow(
        label,
        l10n.deviceRestrictedAndroid,
        field: field,
        unavailable: true,
      );
    }
    return _DeviceRow(label, '—', field: field);
  }
}

/// Compact key-fields line in the device header: the manufacturer and the
/// OS version sit right under the model, so the «Общее» group no longer has
/// to be scrolled into view for the basics. Unavailable values show «—»
/// with a tooltip carrying the failure reason.
class _DeviceKeyFields extends StatelessWidget {
  const _DeviceKeyFields({required this.device, required this.stats});

  final DeviceIdentity device;
  final DeviceStats? stats;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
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
            _statsReasonText(l10n, stats?.unavailable['model']),
      ),
      (
        label: l10n.deviceRowOs,
        value: osParts.isEmpty ? '—' : osParts.join(' · '),
        tooltip:
            stats?.provenance['os']?.source ??
            _statsReasonText(l10n, stats?.unavailable['os']),
      ),
    ];
    return Wrap(
      spacing: AppTokens.space5,
      runSpacing: AppTokens.space1,
      children: [
        for (final field in fields)
          _DeviceKeyField(
            label: field.label,
            value: field.value,
            tooltip: field.tooltip,
          ),
      ],
    );
  }
}

/// One key field: a muted label over the plain value; the tooltip explains
/// where the value comes from (or why it is missing).
class _DeviceKeyField extends StatelessWidget {
  const _DeviceKeyField({
    required this.label,
    required this.value,
    this.tooltip,
  });

  final String label;
  final String value;
  final String? tooltip;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final valueText = Text(
      value,
      style: theme.textTheme.bodyMedium?.copyWith(
        fontWeight: FontWeight.w500,
        fontFeatures: const [FontFeature.tabularFigures()],
      ),
    );
    return Row(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        Text(
          label,
          style: theme.textTheme.bodySmall?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
        const SizedBox(width: AppTokens.space2),
        if (tooltip == null)
          valueText
        else
          Tooltip(message: tooltip, child: valueText),
      ],
    );
  }
}

/// One group: title + rows.
class _RowGroup {
  const _RowGroup(this.title, this.rows);

  final String title;
  final List<_DeviceRow> rows;
}

/// One data row: the label and either a formatted value or an
/// «unavailable» marker that collapses into «Недоступно (N)».
class _DeviceRow {
  const _DeviceRow(
    this.label,
    this.value, {
    this.field,
    this.copyable = false,
    this.estimated = false,
    this.unavailable = false,
  });

  final String label;
  final String value;
  final String? field;
  final bool copyable;
  final bool estimated;
  final bool unavailable;
}

/// Cascading entrance: fade + slide by the stagger token (reduce motion →
/// instant, per the accessibility spec).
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

/// The right-side summary panel: one glass card per device with the battery
/// health ring (TweenAnimationBuilder fill), cycles, temperature and voltage
/// tiles, plus the error chip with «Повторить».
class _SummaryPanel extends StatelessWidget {
  const _SummaryPanel({
    required this.devices,
    required this.statsOf,
    required this.loading,
    required this.onRetry,
    this.statsProvider,
    this.compact = false,
  });

  /// Narrow-window mode: devices share one row and the ring shrinks.
  final bool compact;

  final List<DeviceIdentity> devices;
  final DeviceStats? Function(DeviceIdentity) statsOf;
  final bool Function(DeviceIdentity) loading;
  final void Function(DeviceIdentity) onRetry;
  final DeviceProvider? statsProvider;

  @override
  Widget build(BuildContext context) {
    final normal = devices
        .where((device) => device.mode == DeviceMode.normal)
        .toList();
    if (normal.isEmpty) {
      return AppSection(
        id: 'device-summary',
        title: AppLocalizations.of(context).deviceSectionTitle,
        child: const SizedBox(height: AppTokens.space6),
      );
    }
    final cards = [
      for (final device in normal)
        _SummaryCard(
          device: device,
          stats: statsOf(device),
          loading: loading(device),
          onRetry: () => onRetry(device),
          compact: compact,
        ),
    ];
    if (compact) {
      return Wrap(
        spacing: AppTokens.space3,
        runSpacing: AppTokens.space3,
        children: [
          for (final card in cards)
            SizedBox(
              width: (compact && normal.length == 1) ? 460 : 400,
              child: card,
            ),
        ],
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final card in cards)
          Padding(
            padding: const EdgeInsets.only(bottom: AppTokens.space4),
            child: card,
          ),
      ],
    );
  }
}

/// One summary card: the ring + three tiles + the error chip.
class _SummaryCard extends StatelessWidget {
  const _SummaryCard({
    required this.device,
    required this.stats,
    required this.loading,
    required this.onRetry,
    this.compact = false,
  });

  final bool compact;

  final DeviceIdentity device;
  final DeviceStats? stats;
  final bool loading;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    // The ring prefers the MEASURED wear; when the device does not give it
    // (and it cannot be computed from two measured capacities), the ring
    // falls back to the CURRENT charge — explicitly labelled as such, so a
    // fallback figure is never mistaken for battery health.
    final wear = stats?.batteryWearPercent;
    final level = stats?.batteryLevel;
    final ringPercent = wear ?? level?.toDouble();
    final ringShowsCharge = wear == null && level != null;
    // The battery tiles are the summary's subject: when the probe supplied
    // them (adb sources refused), the sysfs «ошибка чтения» chip would only
    // contradict the numbers on screen — it stays for genuinely empty data.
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
    // One geometry for every device: the ring column (with its charge
    // caption) on the left, the «Циклы / Температура / Напряжение» tiles on
    // the right — positions and spacings come from the shared tokens, so
    // two cards never drift apart.
    final ringSize = compact
        ? AppDimens.deviceBatteryRingCompactSize
        : AppDimens.deviceBatteryRingSize;
    final unavailable = stats?.unavailable;
    return AppSection(
      id: 'device-summary-${device.key}',
      title: device.model ?? stats?.model ?? device.id,
      summary: Text(l10n.deviceGroupBattery),
      child: loading && stats == null
          ? const _ShimmerGroup(rows: 3)
          : Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    Column(
                      children: [
                        _BatteryHealthRing(
                          percent: ringPercent,
                          size: ringSize,
                          chargeMode: ringShowsCharge,
                        ),
                        if (ringShowsCharge) ...[
                          const SizedBox(height: AppTokens.space1),
                          SizedBox(
                            width: ringSize,
                            child: Text(
                              l10n.deviceRingCharge,
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: theme.colorScheme.onSurfaceVariant,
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
                            tooltip: _statsReasonText(
                              l10n,
                              unavailable?['battery'],
                            ),
                          ),
                          _SummaryTile(
                            label: l10n.deviceRowTemperature,
                            value: stats?.batteryTemperatureC == null
                                ? null
                                : '${stats!.batteryTemperatureC!.toStringAsFixed(1)} °C',
                            tooltip: _statsReasonText(
                              l10n,
                              unavailable?['battery'] ?? unavailable?['sysfs'],
                            ),
                          ),
                          _SummaryTile(
                            label: l10n.deviceRowVoltage,
                            value: stats?.batteryVoltageMv == null
                                ? null
                                : '${(stats!.batteryVoltageMv! / 1000).toStringAsFixed(2)} В',
                            tooltip: _statsReasonText(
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

/// The battery-health ring: maximum-capacity percent with an animated fill.
class _BatteryHealthRing extends StatelessWidget {
  const _BatteryHealthRing({
    this.percent,
    this.size = 96,
    this.chargeMode = false,
  });

  final double? percent;
  final double size;

  /// True when the ring shows the CURRENT CHARGE fallback instead of the
  /// measured wear — drawn in the tertiary color to be distinguishable.
  final bool chargeMode;
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final value = (percent ?? 0).clamp(0, 100).toDouble();
    final reduced = MediaQuery.disableAnimationsOf(context);
    return SizedBox(
      width: size,
      height: size,
      child: TweenAnimationBuilder<double>(
        tween: Tween(begin: 0, end: value),
        duration: reduced ? MotionDurations.reduced : MotionDurations.slow,
        curve: MotionCurves.enter,
        builder: (context, animated, child) => CustomPaint(
          painter: _RingPainter(
            percent: animated,
            color: chargeMode
                ? theme.colorScheme.tertiary
                : theme.colorScheme.primary,
            track: theme.colorScheme.onSurfaceVariant.withValues(alpha: 0.2),
          ),
          child: Center(
            child: Text(
              percent == null ? '—' : '${animated.toStringAsFixed(0)}%',
              style: theme.textTheme.titleMedium,
            ),
          ),
        ),
      ),
    );
  }
}

/// The ring painter: a full track circle plus the progress arc.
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
    canvas.drawArc(inset, 0, 2 * 3.141592653589793, false, trackPaint);
    final progressPaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke
      ..strokeCap = StrokeCap.round
      ..color = color;
    canvas.drawArc(
      inset,
      -3.141592653589793 / 2,
      2 * 3.141592653589793 * (percent.clamp(0, 100) / 100),
      false,
      progressPaint,
    );
  }

  @override
  bool shouldRepaint(_RingPainter oldDelegate) =>
      oldDelegate.percent != percent || oldDelegate.color != color;
}

/// One summary tile: the label over the animated value. A value the device
/// does not report shows the shared «—» marker with a tooltip carrying the
/// failure reason, so every summary card reads the same way.
class _SummaryTile extends StatelessWidget {
  const _SummaryTile({required this.label, this.value, this.tooltip});

  final String label;
  final String? value;

  /// Failure reason shown as the tooltip over the «—» marker; null when the
  /// value is present or the source stayed silent.
  final String? tooltip;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final valueText = Text(
      value ?? '—',
      key: ValueKey(value),
      style: theme.textTheme.bodyMedium?.copyWith(
        color: value == null ? theme.colorScheme.onSurfaceVariant : null,
      ),
    );
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: AppTokens.space1),
      child: Row(
        children: [
          Expanded(
            child: Text(
              label,
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ),
          AnimatedSwitcher(
            duration: MotionDurations.fast,
            child: tooltip == null
                ? valueText
                : Tooltip(message: tooltip, child: valueText),
          ),
        ],
      ),
    );
  }
}

/// The gray/estimated chip (the plan's status chips).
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
        borderRadius: BorderRadius.circular(AppTokens.space3),
      ),
      child: Text(
        label,
        style: Theme.of(context).textTheme.labelSmall?.copyWith(color: color),
      ),
    );
  }
}

/// Skeleton placeholder rows with a shimmer sweep while the first snapshot
/// is in flight (reduce motion → static gray bars).
class _ShimmerGroup extends StatefulWidget {
  const _ShimmerGroup({required this.rows});

  final int rows;

  @override
  State<_ShimmerGroup> createState() => _ShimmerGroupState();
}

class _ShimmerGroupState extends State<_ShimmerGroup>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1200),
  );

  @override
  void initState() {
    super.initState();
  }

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
    final base = theme.colorScheme.onSurfaceVariant.withValues(alpha: 0.12);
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
          Padding(
            padding: const EdgeInsets.symmetric(vertical: AppTokens.space2),
            child: Row(children: [bar(120), const Spacer(), bar(96 + i * 12)]),
          ),
      ],
    );
  }
}

/// One data row: the label, the value cell (monospace + copy + source
/// tooltip + status chip) — unavailable rows render muted.
class _DeviceValueRow extends StatelessWidget {
  const _DeviceValueRow({
    required this.row,
    required this.stats,
    this.muted = false,
    super.key,
  });

  final _DeviceRow row;
  final DeviceStats? stats;
  final bool muted;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final l10n = AppLocalizations.of(context);
    final provenance = stats?.provenance[row.field];
    final value = row.unavailable || row.value.isEmpty
        ? l10n.deviceChipUnavailable
        : row.value;
    final reason = stats?.unavailable[row.field ?? ''];
    final isError =
        (row.unavailable || row.value.isEmpty) &&
        (reason == StatsUnavailableReason.commandFailed ||
            reason == StatsUnavailableReason.timeout ||
            reason == StatsUnavailableReason.shellUnavailable);
    final isEstimated = row.estimated;
    final monoStyle = theme.textTheme.bodyMedium?.copyWith(
      fontFamily: 'Menlo',
      fontFamilyFallback: const ['Menlo', 'Consolas', 'monospace'],
      fontFeatures: const [FontFeature.tabularFigures()],
      color: muted || row.unavailable || row.value.isEmpty
          ? theme.colorScheme.onSurfaceVariant
          : null,
    );
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: AppTokens.space2),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Expanded(
            flex: 1,
            child: Text(
              row.label,
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ),
          const SizedBox(width: AppTokens.space3),
          // Flexible: inside a groups-in-row pane the value cell is narrow
          // and long values wrap instead of overflowing the row.
          Flexible(
            child: AnimatedSwitcher(
              duration: MotionDurations.fast,
              child: (provenance?.source ?? (muted ? null : row.value)) == null
                  ? Text(
                      value,
                      key: ValueKey('v-$value'),
                      style: monoStyle,
                      textAlign: TextAlign.end,
                    )
                  : Tooltip(
                      key: ValueKey('tooltip-${row.field ?? row.label}-$value'),
                      message: provenance?.source ?? row.value,
                      child: Text(
                        value,
                        style: monoStyle,
                        textAlign: TextAlign.end,
                      ),
                    ),
            ),
          ),
          const SizedBox(width: AppTokens.space2),
          if (row.copyable && !row.unavailable && row.value.isNotEmpty)
            _CopyButton(value: row.value),
          if (isEstimated)
            Padding(
              padding: const EdgeInsets.only(left: AppTokens.space1),
              child: _StatusChip(
                label: l10n.deviceChipEstimated,
                color: theme.colorScheme.primary,
              ),
            ),
          if (isError && !muted)
            Padding(
              padding: const EdgeInsets.only(left: AppTokens.space1),
              child: _StatusChip(
                label: l10n.deviceChipError,
                color: theme.colorScheme.error,
              ),
            ),
        ],
      ),
    );
  }
}

/// The copy affordance: copies the raw value, confirms by the icon swap.
class _CopyButton extends StatefulWidget {
  const _CopyButton({required this.value});

  final String value;

  @override
  State<_CopyButton> createState() => _CopyButtonState();
}

class _CopyButtonState extends State<_CopyButton> {
  bool _copied = false;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return IconButton(
      tooltip: l10n.deviceCopy,
      visualDensity: VisualDensity.compact,
      icon: Icon(
        _copied ? Icons.check : Icons.copy,
        size: 16,
        color: Theme.of(context).colorScheme.onSurfaceVariant,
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

/// Probe status row in the device card header: shows «Зонд установлен /
/// не установлен / удалён / мог остаться» and offers the manual removal
/// button while the package is on the device. The probe itself is managed
/// automatically by [BatteryProbeService]; this control is the user's
/// escape hatch (and the honest status display).
class _ProbeControl extends StatefulWidget {
  const _ProbeControl({
    required this.device,
    required this.service,
    required this.revision,
    super.key,
  });

  final DeviceIdentity device;
  final BatteryProbeService service;

  /// Bumped by the parent after every stats round; a change re-queries the
  /// installed state (the auto probe cycle removes the package silently).
  final int revision;

  @override
  State<_ProbeControl> createState() => _ProbeControlState();
}

class _ProbeControlState extends State<_ProbeControl> {
  bool? _installed;
  bool _busy = false;
  String? _removedFlash;
  ProbeErrorKind? _error;

  @override
  void initState() {
    super.initState();
    unawaited(_queryInstalled());
  }

  Future<void> _queryInstalled() async {
    try {
      final installed = await widget.service.isInstalled(widget.device);
      if (!mounted) return;
      setState(() => _installed = installed);
    } on Object {
      // adb missing etc. — keep the row silent rather than alarming.
    }
  }

  @override
  void didUpdateWidget(_ProbeControl oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.revision != widget.revision) {
      unawaited(_queryInstalled());
    }
  }

  Future<void> _remove() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await widget.service.uninstallVerified(widget.device);
      if (!mounted) return;
      setState(() {
        _installed = false;
        _removedFlash = 'removed';
      });
    } on ProbeException catch (error) {
      if (!mounted) return;
      setState(() => _error = error.kind);
    } on Object {
      if (!mounted) return;
      setState(() => _error = ProbeErrorKind.installFailed);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final style = theme.textTheme.bodySmall?.copyWith(
      color: theme.colorScheme.onSurfaceVariant,
    );
    if (_error != null) {
      return _ProbeMessageRow(
        text: _errorText(l10n, _error!),
        style: style,
        error: true,
      );
    }
    if (_busy) {
      return Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          const SizedBox(
            width: 12,
            height: 12,
            child: CircularProgressIndicator(strokeWidth: 2),
          ),
          const SizedBox(width: AppTokens.space2),
          Text(l10n.probeRemoving, style: style),
        ],
      );
    }
    if (_removedFlash != null) {
      return _ProbeMessageRow(text: l10n.probeLabelRemoved, style: style);
    }
    // The last failed install/collection round explains itself in plain
    // language (raw adb output stays in the device journal).
    final lastError = widget.service.lastError(widget.device.id);
    if (lastError != null) {
      return _ProbeMessageRow(
        text: _errorText(l10n, lastError),
        style: style,
        error: true,
        showCommand: lastError == ProbeErrorKind.uninstallFailed,
      );
    }
    if (widget.service.isFlagged(widget.device.id)) {
      return _ProbeMessageRow(text: l10n.probeLabelMaybeLeft, style: style);
    }
    final installed = _installed;
    if (installed == null) return const SizedBox.shrink();
    if (!installed) {
      return _ProbeMessageRow(text: l10n.probeLabelNotInstalled, style: style);
    }
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Flexible(child: Text(l10n.probeLabelInstalled, style: style)),
        const SizedBox(width: AppTokens.space2),
        TextButton(onPressed: _remove, child: Text(l10n.probeRemoveButton)),
      ],
    );
  }

  String _errorText(AppLocalizations l10n, ProbeErrorKind kind) =>
      switch (kind) {
        ProbeErrorKind.usbInstallDisabled => l10n.probeInstallDisabled,
        ProbeErrorKind.notAuthorized => l10n.probeUnauthorized,
        ProbeErrorKind.targetSdkRejected => l10n.probeTargetSdkRejected,
        ProbeErrorKind.deviceOffline => l10n.probeDeviceOffline,
        ProbeErrorKind.downgrade => l10n.probeDowngrade,
        ProbeErrorKind.uninstallFailed => l10n.probeRemoveFailed,
        ProbeErrorKind.apkMissing => l10n.probeApkMissing,
        ProbeErrorKind.adbMissing => l10n.probeUnavailable,
        ProbeErrorKind.noResult => l10n.probeNoResult,
        ProbeErrorKind.installFailed => l10n.probeInstallFailed,
      };
}

/// One quiet status line (used for «удалён» and the error messages; the
/// uninstall failure additionally carries the manual adb command).
class _ProbeMessageRow extends StatelessWidget {
  const _ProbeMessageRow({
    required this.text,
    required this.style,
    this.error = false,
    this.showCommand = false,
  });

  final String text;
  final TextStyle? style;
  final bool error;

  /// Appends the manual removal command (`adb uninstall …`).
  final bool showCommand;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final resolved = showCommand
        ? '$text — ${l10n.probeRemoveManual(ProbeException.manualUninstallCommand)}'
        : text;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Flexible(
          child: Text(resolved, style: style, overflow: TextOverflow.ellipsis),
        ),
      ],
    );
  }
}
