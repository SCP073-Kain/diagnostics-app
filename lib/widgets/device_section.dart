import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:material_ui/material_ui.dart';

import '../l10n/app_localizations.dart';
import '../models/device.dart';
import '../services/device/adb_binary.dart';
import '../services/device/android_provider.dart';
import '../services/device/device_detector.dart';
import '../services/device/device_log.dart';
import '../services/device/diagnostics_report.dart';
import '../services/device/device_provider.dart';
import '../services/device/ios_provider.dart';
import '../services/device/restore/restore_controller.dart';
import '../services/updater/update_bootstrap.dart';
import '../theme/design_tokens.dart';
import '../theme/liquid_glass_theme.dart';
import 'app_notice.dart';
import 'app_section.dart';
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

/// «Информация об устройствах»: the pane heading plus one glass card per
/// connected device, or the shared empty state (inside a single section)
/// when nothing is attached. Cards are the sections themselves — the pane
/// heading is plain text, never a nested «окно в окне».
class DeviceInfoCards extends StatelessWidget {
  const DeviceInfoCards({
    required this.detector,
    this.statsProvider,
    this.exportSave,
    super.key,
  });

  final DeviceDetector detector;

  /// Overrides the platform provider (tests inject a stub; production uses
  /// [AndroidDeviceProvider] per card).
  final DeviceProvider? statsProvider;

  /// Overrides the diagnostics save flow (tests inject a stub so no system
  /// dialog opens; production uses [FilePicker.saveFile]).
  final Future<Object?> Function(String fileName, String content)? exportSave;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return ListenableBuilder(
      listenable: detector,
      builder: (context, _) {
        final devices = detector.devices;
        if (devices.isEmpty) {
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
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.only(bottom: AppTokens.space4),
              child: Text(
                l10n.deviceSectionTitle,
                style: theme.textTheme.titleLarge,
              ),
            ),
            Align(
              alignment: Alignment.centerLeft,
              child: DiagnosticsExportButton(
                detector: detector,
                saveReport: exportSave,
              ),
            ),
            for (final device in devices)
              Padding(
                padding: const EdgeInsets.only(bottom: AppTokens.space4),
                child: _DeviceCard(
                  device: device,
                  statsProvider: statsProvider,
                ),
              ),
          ],
        );
      },
    );
  }
}

/// «Прошивка»: reachable only for an iPhone. Recovery/DFU devices get the
/// full idevicerestore flow; a normal-mode iPhone gets the Recovery entry
/// instructions; anything else keeps the explanatory empty state.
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
          final theme = Theme.of(context);
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              AppNotice(
                color: LiquidGlassTheme.warning(theme.brightness),
                text: l10n.restoreNormalModeIntro,
              ),
              const SizedBox(height: AppTokens.space3),
              Text(l10n.restoreNormalModeSteps),
            ],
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
      final DeviceProvider provider;
      switch (device.platform) {
        case DetectedPlatform.android:
          provider = AndroidDeviceProvider();
        case DetectedPlatform.ios:
          provider = IosDeviceProvider();
        case DetectedPlatform.unknown:
          continue;
      }
      stats[device.key] = (await provider.stats(device)) ?? const DeviceStats();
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
      final DeviceProvider provider;
      switch (device.platform) {
        case DetectedPlatform.android:
          provider = AndroidDeviceProvider();
        case DetectedPlatform.ios:
          provider = IosDeviceProvider();
        case DetectedPlatform.unknown:
          continue;
      }
      stats[device.key] = (await provider.stats(device)) ?? const DeviceStats();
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
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        TextButton(
          onPressed: () => unawaited(_export(context)),
          child: Text(l10n.deviceExportDiagnostics),
        ),
        const SizedBox(width: AppTokens.space2),
        TextButton(
          onPressed: () => unawaited(_exportJson(context)),
          child: Text(l10n.deviceExportJson),
        ),
      ],
    );
  }
}

/// One device card: model (or platform fallback) as the title, the mode in
/// the summary, identity rows, a statistics block collected by the platform
/// provider and — when present — the state guidance notice.
class _DeviceCard extends StatefulWidget {
  const _DeviceCard({required this.device, this.statsProvider});

  final DeviceIdentity device;
  final DeviceProvider? statsProvider;

  @override
  State<_DeviceCard> createState() => _DeviceCardState();
}

class _DeviceCardState extends State<_DeviceCard> {
  /// Collected once per card mount; the device screen unloads on tab
  /// switches (AppSection semantics), so a revisit refetches.
  DeviceStats? _stats;

  @override
  void initState() {
    super.initState();
    _fetch();
  }

  @override
  void didUpdateWidget(_DeviceCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.device.key != widget.device.key) {
      _stats = null;
      _fetch();
    }
  }

  Future<void> _fetch() async {
    final device = widget.device;
    // The provider is chosen by the unified identity — the card never
    // branches on platform details beyond this selection.
    if (device.mode != DeviceMode.normal) return;
    final DeviceProvider provider;
    switch (device.platform) {
      case DetectedPlatform.android:
        provider = widget.statsProvider ?? AndroidDeviceProvider();
      case DetectedPlatform.ios:
        provider = widget.statsProvider ?? IosDeviceProvider();
      case DetectedPlatform.unknown:
        return;
    }
    setState(() => _loading = true);
    final stats = await provider.stats(device);
    if (!mounted || widget.device.key != device.key) return;
    setState(() {
      _stats = stats;
      _loading = false;
    });
  }

  /// True while a collection round is in flight (the «Обновить» button).
  bool _loading = false;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final device = widget.device;
    final stats = _stats;
    // Three groups per the plan: identity, battery, memory/network. A group
    // header is a caption row; dividers stay between rows inside a group.
    final general = <_DeviceRow>[
      _DeviceRow(
        l10n.deviceRowManufacturer,
        stats?.manufacturer ?? _notAvailable(l10n, stats, 'getprop'),
      ),
      _DeviceRow(l10n.deviceRowOs, _osValue(stats, l10n)),
      _DeviceRow(l10n.deviceRowId, device.id),
      _DeviceRow(
        l10n.deviceRowConnection,
        device.connection == DeviceConnection.usb
            ? l10n.deviceConnectionUsb
            : l10n.deviceConnectionWifi,
      ),
      if (device.state != null) _DeviceRow(l10n.deviceStateRow, device.state!),
      _DeviceRow(l10n.deviceRowImei, _identified(stats?.imei, 'imei')),
      _DeviceRow(l10n.deviceRowMeid, _identified(stats?.meid, 'meid')),
      _DeviceRow(l10n.deviceRowWifiMac, _identified(stats?.wifiMac, 'wifiMac')),
      _DeviceRow(
        l10n.deviceRowBtMac,
        _identified(stats?.bluetoothMac, 'bluetoothMac'),
      ),
    ];
    final battery = <_DeviceRow>[
      _DeviceRow(l10n.deviceRowBattery, _batteryValue(stats, l10n)),
      _DeviceRow(l10n.deviceRowCharging, _chargingValue(stats, l10n)),
      _DeviceRow(l10n.deviceRowCycles, _cyclesValue(stats, l10n)),
      _DeviceRow(l10n.deviceRowCapacity, _capacityValue(stats, l10n)),
      _DeviceRow(
        l10n.deviceRowDesignCapacity,
        _designCapacityValue(stats, l10n),
      ),
      _DeviceRow(l10n.deviceRowWear, _wearValue(stats, l10n)),
      _DeviceRow(l10n.deviceRowVoltage, _voltageValue(stats, l10n)),
      _DeviceRow(l10n.deviceRowCurrent, _currentValue(stats, l10n)),
      _DeviceRow(l10n.deviceRowTemperature, _temperatureValue(stats, l10n)),
    ];
    final memory = <_DeviceRow>[
      _DeviceRow(l10n.deviceRowRam, _ramValue(stats, l10n)),
      _DeviceRow(l10n.deviceRowStorage, _storageValue(stats, l10n)),
      _DeviceRow(l10n.deviceRowWifi, _wifiValue(stats, l10n)),
      _DeviceRow(l10n.deviceRowUptime, _uptimeValue(stats, l10n)),
    ];
    Widget group(String title, List<_DeviceRow> rows) => Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(title, style: theme.textTheme.titleSmall),
        const SizedBox(height: AppTokens.space2),
        for (var i = 0; i < rows.length; i++) ...[
          if (i > 0) AppSection.rowDivider,
          _row(theme, rows[i]),
        ],
      ],
    );
    final issue = device.issue;
    return Padding(
      padding: const EdgeInsets.only(bottom: AppTokens.space4),
      child: AppSection(
        id: 'device-${device.key}',
        // The humanized model arrives with the stats (lockdown ProductType
        // for iPhone, model: for adb) — until then the platform label.
        title:
            device.model ??
            stats?.model ??
            _platformLabel(l10n, device.platform),
        summary: Text(_modeLabel(l10n, device.mode)),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Align(
              alignment: Alignment.centerRight,
              child: TextButton.icon(
                onPressed: _loading ? null : _fetch,
                icon: _loading
                    ? const SizedBox(
                        width: 14,
                        height: 14,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.refresh),
                label: Text(l10n.deviceRefresh),
              ),
            ),
            group(l10n.deviceGroupGeneral, general),
            const SizedBox(height: AppTokens.space4),
            group(l10n.deviceGroupBattery, battery),
            const SizedBox(height: AppTokens.space4),
            group(l10n.deviceGroupMemory, memory),
            if (issue != null) ...[
              const SizedBox(height: AppTokens.space3),
              AppNotice(
                color: LiquidGlassTheme.warning(theme.brightness),
                text: _issueText(l10n, issue),
              ),
            ],
          ],
        ),
      ),
    );
  }

  // ── Provenance decoration ───────────────────────────────────────────────

  /// Appends the value source (iMazing-style «какой сработал») and flags
  /// reference values; unknown fields pass through unchanged.
  String _withSource(String value, DeviceStats? stats, String field) {
    final provenance = stats?.provenance[field];
    if (provenance == null) return value;
    final flag = provenance.reference
        ? ' (${AppLocalizations.of(context).deviceReferenceValue})'
        : '';
    return '$value · ${provenance.source}$flag';
  }

  /// Identification rows: a reported value, else the unified «недоступно».
  String _identified(String? value, String field) =>
      value == null ? '—' : _withSource(value, _stats, field);

  // ── Statistics value formatting (null → «недоступно») ────────────────────

  /// «недоступно», plus the per-source reason when the provider reported
  /// one («недоступно · adb не найден в приложении»). Same row, same style.
  String _notAvailable(
    AppLocalizations l10n,
    DeviceStats? stats,
    String source,
  ) {
    // A provider that answered (stats != null) but left this field empty
    // means the device itself does not report it (e.g. cycle count on most
    // Android ROMs) — that is a reason too, not a mute marker.
    final reason =
        stats?.unavailable[source] ??
        (stats == null ? null : StatsUnavailableReason.notSupported);
    if (reason == null) return l10n.deviceUnavailable;
    return '${l10n.deviceUnavailable} · ${_reasonText(l10n, reason)}';
  }

  static String _reasonText(
    AppLocalizations l10n,
    StatsUnavailableReason reason,
  ) => switch (reason) {
    StatsUnavailableReason.adbNotFound => l10n.deviceReasonAdbNotFound,
    StatsUnavailableReason.notAuthorized => l10n.deviceReasonNotAuthorized,
    StatsUnavailableReason.offline => l10n.deviceReasonOffline,
    StatsUnavailableReason.timeout => l10n.deviceReasonTimeout,
    StatsUnavailableReason.commandFailed => l10n.deviceReasonCommandFailed,
    StatsUnavailableReason.notSupported => l10n.deviceReasonNotSupported,
    StatsUnavailableReason.shellUnavailable =>
      l10n.deviceReasonShellUnavailable,
  };

  String _osValue(DeviceStats? stats, AppLocalizations l10n) {
    final parts = <String>[
      if (stats?.osVersion != null) stats!.osVersion!,
      if (stats?.osSdk != null) 'API ${stats!.osSdk!}',
    ];
    return parts.isEmpty
        ? _notAvailable(l10n, stats, 'getprop')
        : parts.join(' · ');
  }

  String _batteryValue(DeviceStats? stats, AppLocalizations l10n) {
    if (stats == null) return _notAvailable(l10n, stats, 'battery');
    final parts = <String>[
      if (stats.batteryLevel != null) '${stats.batteryLevel}%',
      if (stats.batteryTemperatureC != null)
        '${stats.batteryTemperatureC!.toStringAsFixed(1)} °C',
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
    // The ioreg battery explicitly says not charging while the vendor
    // status string is absent.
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
    return _withSource(
      '$design ${l10n.deviceUnitMah}',
      stats,
      'batteryDesignCapacityMah',
    );
  }

  String _wearValue(DeviceStats? stats, AppLocalizations l10n) {
    final wear = stats?.batteryWearPercent;
    if (wear == null) {
      return _notAvailableAny(l10n, stats, const ['sysfs', 'ios-analytics']);
    }
    return _withSource(
      '${wear.toStringAsFixed(0)}%',
      stats,
      'batteryWearPercent',
    );
  }

  String _voltageValue(DeviceStats? stats, AppLocalizations l10n) {
    final mv = stats?.batteryVoltageMv;
    if (mv == null) return _notAvailable(l10n, stats, 'sysfs');
    return _withSource(
      '${(mv / 1000).toStringAsFixed(2)} В',
      stats,
      'batteryVoltageMv',
    );
  }

  String _currentValue(DeviceStats? stats, AppLocalizations l10n) {
    final ma = stats?.batteryCurrentMa;
    if (ma == null) return _notAvailable(l10n, stats, 'sysfs');
    return _withSource('$ma мА', stats, 'batteryCurrentMa');
  }

  String _temperatureValue(DeviceStats? stats, AppLocalizations l10n) {
    final temp = stats?.batteryTemperatureC;
    if (temp == null) {
      return _notAvailableAny(l10n, stats, const ['battery', 'sysfs']);
    }
    return '${temp.toStringAsFixed(1)} °C';
  }

  /// «недоступно» с причиной первого сработавшего источника из списка.
  String _notAvailableAny(
    AppLocalizations l10n,
    DeviceStats? stats,
    List<String> sources,
  ) {
    for (final source in sources) {
      final reason = stats?.unavailable[source];
      if (reason != null) {
        return '${l10n.deviceUnavailable} · ${_reasonText(l10n, reason)}';
      }
    }
    return l10n.deviceUnavailable;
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

  Widget _row(ThemeData theme, _DeviceRow row) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          flex: 2,
          child: Text(
            row.label,
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
        ),
        const SizedBox(width: AppTokens.space3),
        Expanded(
          flex: 3,
          child: Text(
            row.value,
            style: theme.textTheme.bodyMedium,
            textAlign: TextAlign.end,
          ),
        ),
      ],
    );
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
}

class _DeviceRow {
  const _DeviceRow(this.label, this.value);

  final String label;
  final String value;
}
