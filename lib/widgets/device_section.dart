import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../l10n/app_localizations.dart';
import '../models/device.dart';
import '../services/device/adb_binary.dart';
import '../services/device/android_connection_doctor.dart';
import '../services/device/android_monitor_service.dart';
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
import '../ui/scroll_affordance.dart';
import 'app_motion.dart';
import 'app_section.dart';
import 'device/android_doctor_panel.dart';
import 'device/device_card.dart';
import 'device/hardware_monitor_panel.dart';
import 'device/status_banner.dart';
import 'glass_surface.dart' show GlassModeScope, GlassSurfaceButton;
import 'restore_pane.dart';

export 'device/battery_ring.dart';
export 'device/device_card.dart';
export 'device/info_row.dart';
export 'device/status_banner.dart';

/// Default interval of the quiet background refresh of the snapshots on
/// screen: half the «данные устарели» threshold, so a connected device
/// normally never reaches it.
const Duration defaultStatsRefreshInterval = Duration(seconds: 15);

/// Starts the [DeviceDetector] while the «Устройство» section is on screen
/// and stops it when the section unloads — the spec's event-driven model:
/// streams run only while they can be seen, the fallback poll never runs in
/// the background.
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

/// Whether the «Устройство» screen uses the rail layout: the «Информация»
/// pane and a fixed-width right rail (summary + «Прошивка»). Below
/// [AppDimens.deviceRailBreakpoint] everything is one column:
/// summary → details → firmware. A Recovery/DFU iPhone keeps the classic
/// 50/50 split so the restore flow keeps its width.
bool deviceUsesRailLayout(double width, Iterable<DeviceIdentity> devices) {
  if (width < AppDimens.deviceRailBreakpoint) return false;
  return !devices.any(
    (device) =>
        device.platform == DetectedPlatform.ios &&
        (device.mode == DeviceMode.recovery || device.mode == DeviceMode.dfu),
  );
}

/// One row of the screen's single source of truth: the device identity plus
/// the merged statistics snapshot. Summary and detail cards are both views
/// over this record — never over a second fetch.
@immutable
class _DeviceEntry {
  const _DeviceEntry({
    required this.device,
    required this.stats,
    required this.loading,
    required this.connected,
    required this.updatedAt,
    required this.status,
    required this.title,
  });

  final DeviceIdentity device;
  final DeviceStats? stats;
  final bool loading;
  final bool connected;
  final DateTime? updatedAt;
  final DeviceStatus status;
  final String title;
}

/// «Информация об устройствах»: the pane heading plus glass cards per
/// connected device. The statistics snapshot lives HERE (one fetch per
/// device, merged into the last known snapshot), and the cards and the
/// right-hand summary panel are views over the same record.
class DeviceInfoCards extends StatefulWidget {
  const DeviceInfoCards({
    required this.detector,
    this.statsProvider,
    this.exportSave,
    this.probeService,
    this.firmwareAside,
    this.scrollController,
    this.pinnedRail = false,
    this.padding,
    this.refreshInterval = defaultStatsRefreshInterval,
    this.androidDoctor,
    this.androidDoctorInitiallyVisible = false,
    this.hardwareMonitorInitiallyVisible = false,
    this.monitorService,
    super.key,
  });

  final DeviceDetector detector;

  /// Overrides the platform provider (tests inject a stub; production uses
  /// [AndroidDeviceProvider]/[IosDeviceProvider] per card).
  final DeviceProvider? statsProvider;

  /// Overrides the diagnostics save flow (tests inject a stub so no system
  /// dialog opens; production uses [FilePicker.saveFile]).
  final Future<Object?> Function(String fileName, String content)? exportSave;

  /// Battery probe lifecycle (install/run/read/uninstall). Null disables the
  /// probe entirely — widget tests stay adb-free by default; production
  /// passes [BatteryProbeService.production] from app.dart.
  final BatteryProbeService? probeService;

  /// «Прошивка» pane shown in the right rail on wide windows and at the end
  /// of the single column on narrow ones. The pane widget stays owned by the
  /// screen; only its placement moves.
  final Widget? firmwareAside;

  /// Scroll controller owned by the screen, so the pinned main column shares
  /// the same scroll position and affordance as the other tabs.
  final ScrollController? scrollController;

  /// True when the screen gives this widget the full height (wide layouts):
  /// the main column scrolls on its own and the right rail stays pinned.
  final bool pinnedRail;

  /// Outer padding of the pinned main column (defaults to the 8-pt page
  /// inset plus the bottom safe area).
  final EdgeInsets? padding;

  /// How often the snapshot of an already introduced device is refreshed
  /// while this widget is mounted. The background round is quiet: it never
  /// publishes the «loading» status, so the screen does not flicker; a round
  /// still in flight is never duplicated. [Duration.zero] disables it.
  final Duration refreshInterval;

  /// Optional doctor override (tests inject a scripted doctor; production
  /// builds its own with [detector] attached so repairs re-sync streams).
  final AndroidConnectionDoctor? androidDoctor;

  /// Test/preview seam: opens the Android doctor panel on mount. Production
  /// defaults to closed so the 2.4.4 reference layout stays pixel-identical
  /// until the user taps «Диагностика Android».
  final bool androidDoctorInitiallyVisible;
  final bool hardwareMonitorInitiallyVisible;

  /// Optional live hardware monitor service (tests inject a stub; production
  /// uses the bundled adb over `/proc/stat` + cpufreq + meminfo + battery).
  final AndroidMonitorService? monitorService;

  @override
  State<DeviceInfoCards> createState() => _DeviceInfoCardsState();
}

class _DeviceInfoCardsState extends State<DeviceInfoCards> {
  /// Merged snapshot per device key; absent until the first round lands.
  final Map<String, DeviceStats> _stats = {};

  /// Time of the last snapshot that changed/arrived, per device key.
  final Map<String, DateTime> _updatedAt = {};

  /// Devices with a collection round in flight (first load or «Обновить»).
  final Set<String> _loading = {};

  /// Devices whose request is currently awaiting the provider.
  final Set<String> _inFlight = {};

  /// Devices that asked for a refresh while a round was already in flight;
  /// the refresh is coalesced into one follow-up round.
  final Set<String> _pendingRefresh = {};

  /// Monotonic request counter per device and the last applied sequence, so
  /// a slow, stale response can never overwrite a newer snapshot.
  final Map<String, int> _requestSeq = {};
  final Map<String, int> _appliedSeq = {};

  /// Devices that disappeared from the detector while this screen was open.
  /// Their last snapshot stays on screen with an explicit «disconnected»
  /// status instead of silently collapsing to «—».
  final Map<String, DeviceIdentity> _disconnected = {};

  /// Probe failure per device key, mirrored from [BatteryProbeService] after
  /// every round so the status can be derived synchronously.
  final Map<String, ProbeErrorKind?> _probeErrors = {};

  /// Devices whose last provider call threw or returned nothing.
  final Set<String> _fetchFailed = {};

  /// Serials already covered by the startup residue sweep.
  final Set<String> _sweptSerials = {};

  /// Fallback scroll controller for standalone use (tests, previews).
  final ScrollController _fallbackScroll = ScrollController();

  /// The pinned rail scrolls independently from the main column.
  final ScrollController _railScroll = ScrollController();

  /// Whether the screen is still mounted: async probe rounds and follow-up
  /// refreshes that complete after dispose must not touch detectors or call
  /// setState.
  bool _alive = false;

  /// Quiet background refresh of the visible snapshots.
  Timer? _pollTimer;

  BatteryProbeService? get _probeService => widget.probeService;

  /// Whether the Android connection doctor panel is expanded below the
  /// device cards. Off by default (reference layout untouched).
  late bool _androidDoctorVisible = widget.androidDoctorInitiallyVisible;

  /// Whether the live CPU / RAM monitor is expanded below the device cards.
  late bool _hardwareMonitorVisible = widget.hardwareMonitorInitiallyVisible;

  @override
  void initState() {
    super.initState();
    _alive = true;
    widget.detector.addListener(_onDevicesChanged);
    _refreshAll();
    _pollTimer = widget.refreshInterval > Duration.zero
        ? Timer.periodic(widget.refreshInterval, (_) => _refreshInBackground())
        : null;
  }

  /// Background refresh of the snapshots already on screen, so a device
  /// left connected does not turn «данные устарели» for good.
  void _refreshInBackground() {
    if (!mounted || !_alive) return;
    for (final device in widget.detector.devices) {
      if (device.mode != DeviceMode.normal) continue;
      final key = device.key;
      // Only devices the user already sees (the first round publishes the
      // loading status itself), never a failed or in-flight round.
      if (!_stats.containsKey(key) ||
          _inFlight.contains(key) ||
          _fetchFailed.contains(key)) {
        continue;
      }
      unawaited(_refresh(device, quiet: true));
    }
  }

  @override
  void didUpdateWidget(DeviceInfoCards oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.detector != widget.detector) {
      oldWidget.detector.removeListener(_onDevicesChanged);
      widget.detector.addListener(_onDevicesChanged);
      _stats.clear();
      _updatedAt.clear();
      _loading.clear();
      _inFlight.clear();
      _pendingRefresh.clear();
      _requestSeq.clear();
      _appliedSeq.clear();
      _disconnected.clear();
      _probeErrors.clear();
      _fetchFailed.clear();
      _sweptSerials.clear();
      _refreshAll();
      return;
    }
    final providerChanged =
        oldWidget.statsProvider != widget.statsProvider ||
        oldWidget.probeService != widget.probeService;
    if (providerChanged) {
      _refreshAll(force: true);
    } else {
      // A parent rebuild is not a reason to hit adb again: only devices that
      // have no snapshot yet are refreshed (new connections are handled by
      // the detector listener).
      _refreshAll();
    }
  }

  @override
  void dispose() {
    _alive = false;
    _pollTimer?.cancel();
    _pollTimer = null;
    widget.detector.removeListener(_onDevicesChanged);
    _fallbackScroll.dispose();
    _railScroll.dispose();
    super.dispose();
  }

  /// Detector changed: remember devices that disappeared (tombstones), drop
  /// tombstones for devices that came back, and fetch snapshots for devices
  /// we have not seen yet.
  void _onDevicesChanged() {
    if (!mounted) return;
    final connected = widget.detector.devices;
    final connectedKeys = connected.map((device) => device.key).toSet();
    var changed = false;
    for (final device in connected) {
      final reconnected = _disconnected.remove(device.key) != null;
      final previousIdentity = _lastKnownIdentity[device.key];
      final stateChanged =
          previousIdentity != null &&
          (previousIdentity.state != device.state ||
              previousIdentity.issue != device.issue);
      if (reconnected) {
        changed = true;
        // A returning device starts again from «Получение данных…»; the
        // merged snapshot stays visible while the round is in flight.
        _loading.add(device.key);
        _fetchFailed.remove(device.key);
        _probeErrors.remove(device.key);
      }
      if ((reconnected || stateChanged) && device.mode == DeviceMode.normal) {
        unawaited(_refresh(device));
      } else if (!_stats.containsKey(device.key) &&
          !_inFlight.contains(device.key) &&
          device.mode == DeviceMode.normal &&
          !_fetchFailed.contains(device.key)) {
        unawaited(_refresh(device));
      } else {
        _lastKnownIdentity[device.key] = device;
      }
    }
    for (final entry in _stats.keys.toList(growable: false)) {
      if (connectedKeys.contains(entry)) continue;
      final previous = _lastKnownIdentity[entry];
      if (previous != null && _disconnected[entry] == null) {
        _disconnected[entry] = previous;
        _loading.remove(entry);
        changed = true;
      }
    }
    if (changed && mounted) setState(() {});
  }

  /// Identity of every device we have fetched at least once, so a device
  /// that leaves the detector can be shown as disconnected with its data.
  final Map<String, DeviceIdentity> _lastKnownIdentity = {};

  void _refreshAll({bool force = false}) {
    final probe = _probeService;
    if (probe != null) {
      final unswept = widget.detector.devices
          .where(
            (device) =>
                device.platform == DetectedPlatform.android &&
                device.issue == null &&
                (device.state == null || device.state == 'device') &&
                !_sweptSerials.contains(device.id),
          )
          .map((device) => device.id)
          .toList(growable: false);
      if (unswept.isNotEmpty) {
        _sweptSerials.addAll(unswept);
        unawaited(probe.cleanupDevices(unswept));
      }
    }
    for (final device in widget.detector.devices) {
      if (device.mode != DeviceMode.normal) continue;
      final key = device.key;
      if (force) {
        if (_inFlight.contains(key)) {
          _pendingRefresh.add(key);
        } else {
          unawaited(_refresh(device));
        }
      } else if (!_stats.containsKey(key) &&
          !_inFlight.contains(key) &&
          !_fetchFailed.contains(key)) {
        unawaited(_refresh(device));
      }
    }
  }

  /// Collects one snapshot. Concurrent calls for the same device are
  /// coalesced into one follow-up round; a response from an older round is
  /// ignored, so values never roll back or oscillate between two snapshots.
  Future<void> _refresh(
    DeviceIdentity device, {
    bool allowProbe = true,
    bool quiet = false,
  }) async {
    if (device.mode != DeviceMode.normal) return;
    final key = device.key;
    if (_inFlight.contains(key)) {
      // A background round is a poll: the snapshot on screen is still the
      // last valid one, so there is nothing to queue behind the live round.
      if (quiet) return;
      _pendingRefresh.add(key);
      return;
    }
    _inFlight.add(key);
    _lastKnownIdentity[key] = device;
    final seq = (_requestSeq[key] ?? 0) + 1;
    _requestSeq[key] = seq;
    // A round that hits the session cache completes in the same microtask
    // turn; the «loading» state is only published when the round really
    // awaits the provider/probe, so cached refreshes never flash it.
    var loadingPublished = false;
    void publishLoading() {
      if (quiet) return;
      if (loadingPublished || !mounted || !_alive) return;
      loadingPublished = true;
      setState(() => _loading.add(key));
    }

    Future<void> afterMicrotasks() => Future<void>.microtask(() {});

    DeviceStats? fresh;
    ProbeErrorKind? probeError;
    var failed = false;
    try {
      final statsFuture = providerFor(
        device,
        widget.statsProvider,
      ).stats(device);
      // Let an already-completed synchronous provider settle before the
      // loading state is shown.
      unawaited(afterMicrotasks().then((_) => publishLoading()));
      fresh = await statsFuture;
      final probe = _probeService;
      // A background round never starts a live probe cycle (it could install
      // the probe on the user's phone): only the report already captured
      // this session is merged in.
      final settled = quiet
          ? probe != null &&
                probe.hasCompleted(device.id) &&
                !probe.isFlagged(device.id)
          : probe != null;
      final probeEligible =
          device.issue == null &&
          (device.state == null || device.state == 'device');
      if (allowProbe &&
          settled &&
          probeEligible &&
          device.platform == DetectedPlatform.android) {
        if (!quiet &&
            (!probe.hasCompleted(device.id) || probe.isFlagged(device.id))) {
          // A live cycle really starts: keep the last settled status until
          // it settles instead of flashing «not installed» in between.
          _probeCycles.add(key);
          if (mounted && _alive) setState(() {});
        }
        final report = quiet
            ? probe.completedReport(device.id)
            : await probe.collectOnce(device);
        if (report != null) fresh = mergeProbeStats(fresh, report);
        // The probe cycle has settled (cached or live); keep the loading
        // state only while a live cycle is really running.
        if (!probe.isCycleRunning(device.id)) _probeCycles.remove(key);
      }
      probeError = probe?.lastError(device.id);
      if (fresh == null) failed = true;
    } on Object {
      failed = true;
      probeError = _probeService?.lastError(device.id);
    }
    if (!mounted || !_alive) {
      _inFlight.remove(key);
      _probeCycles.remove(key);
      return;
    }
    final latest = seq >= (_appliedSeq[key] ?? 0);
    // The round that finishes first releases the in-flight slot; an older,
    // stale response that arrives later is ignored entirely (it must not
    // touch the snapshot, the status or the in-flight bookkeeping).
    _inFlight.remove(key);
    if (!latest) {
      // A stale response is dropped as a whole: it neither updates the
      // snapshot nor triggers a queued round (that would hit adb again for
      // nothing); a device that still needs a refresh is picked up by the
      // next detector change or a manual «Обновить».
      _pendingRefresh.remove(key);
      return;
    }
    setState(() {
      _loading.remove(key);
      if (_probeService != null) _probeCycles.remove(key);
      _appliedSeq[key] = seq;
      if (fresh != null) {
        final previous = _stats[key];
        _stats[key] = mergeDeviceStats(previous, fresh);
        // A timestamp is refreshed only when a snapshot actually arrived;
        // an empty/failed round keeps the old values and the old age.
        _updatedAt[key] = DateTime.now();
      }
      if (!_disconnected.containsKey(key)) {
        _fetchFailed.remove(key);
        if (failed) _fetchFailed.add(key);
        _probeErrors[key] = probeError;
      }
    });
    if (_pendingRefresh.remove(key) && mounted && _alive) {
      final current = widget.detector.devices.where((d) => d.key == key);
      final target = current.isEmpty ? device : current.first;
      unawaited(_refresh(target, allowProbe: allowProbe));
    }
  }

  void _manualRefresh(DeviceIdentity device) {
    if (_disconnected.containsKey(device.key)) {
      // The tombstone has no live transport: a manual retry never runs a
      // stats round against a device the detector no longer lists (that
      // would only produce «—» and a fake fresh timestamp). A reconnect is
      // picked up by the detector listener.
      return;
    }
    unawaited(_refresh(device, allowProbe: true));
  }

  /// Device keys whose probe round is running (first cycle or follow-up):
  /// the status stays on the last settled one, a probe round over existing
  /// data never flashes a transient «installed / missing».
  final Set<String> _probeCycles = {};

  /// Status of one entry: loading / ready / probeMissing / disconnected /
  /// error. Every branch returns a non-empty message, an icon (by kind) and
  /// an action where one makes sense.
  DeviceStatus _statusFor(_DeviceEntry draft, AppLocalizations l10n) {
    final device = draft.device;
    final key = device.key;
    final refresh = l10n.deviceRefresh;
    VoidCallback? retry = device.mode == DeviceMode.normal
        ? () => _manualRefresh(device)
        : null;
    if (_disconnected.containsKey(key)) {
      return DeviceStatus(
        kind: DeviceStatusKind.disconnected,
        message: l10n.probeDeviceOffline,
        actionLabel: refresh,
        onAction: retry,
      );
    }
    if (device.issue != null) {
      return DeviceStatus(
        kind: DeviceStatusKind.error,
        message: deviceIssueText(l10n, device.issue!),
        actionLabel: l10n.deviceRetry,
        onAction: retry,
      );
    }
    // «Получение данных…» only while there is nothing to show yet. A refresh
    // over an existing snapshot keeps the last settled status on screen: the
    // banner never flashes «loading» over values that already arrived.
    if (draft.loading && draft.stats == null) {
      return DeviceStatus(
        kind: DeviceStatusKind.loading,
        message: l10n.deviceStatusLoading,
      );
    }
    if (_fetchFailed.contains(key)) {
      return DeviceStatus(
        kind: DeviceStatusKind.error,
        message: l10n.deviceStatusError,
        actionLabel: l10n.deviceRetry,
        onAction: retry,
      );
    }
    final probe = _probeService;
    if (device.platform == DetectedPlatform.android && probe != null) {
      // The status is derived synchronously from the session cache: while a
      // probe round is running over existing data the last settled probe
      // outcome stays on screen (no flashing «not installed» / «error»).
      if (_probeCycles.contains(key) || probe.isCycleRunning(device.id)) {
        if (draft.stats == null) {
          return DeviceStatus(
            kind: DeviceStatusKind.loading,
            message: l10n.deviceStatusLoading,
          );
        }
        // Settled outcome of the previous round, if any, is computed below
        // with the cached errors/report; an in-flight first cycle simply
        // falls through to the probe cache checks.
      }
      final probeError = _probeErrors[key] ?? probe.lastError(device.id);
      if (probeError != null) {
        if (probeError == ProbeErrorKind.deviceOffline) {
          return DeviceStatus(
            kind: DeviceStatusKind.disconnected,
            message: l10n.probeDeviceOffline,
            actionLabel: refresh,
            onAction: retry,
          );
        }
        return DeviceStatus(
          kind: DeviceStatusKind.error,
          message: _probeErrorText(l10n, probeError),
          actionLabel: l10n.deviceRetry,
          onAction: retry,
        );
      }
      if (probe.isFlagged(device.id)) {
        return DeviceStatus(
          kind: DeviceStatusKind.probeMissing,
          message: l10n.probeLabelMaybeLeft,
          actionLabel: refresh,
          onAction: retry,
        );
      }
      final completed = probe.hasCompleted(device.id);
      final report = probe.completedReport(device.id);
      if (!completed &&
          (_probeCycles.contains(key) || probe.isCycleRunning(device.id))) {
        // No settled probe outcome yet and the first cycle is running: keep
        // the loading wording while the snapshot is already on screen, never
        // a premature «Зонд не установлен». A finished cycle without a
        // report is already a settled «probeMissing» — a manual follow-up
        // round must not flash «loading» over it.
        return DeviceStatus(
          kind: DeviceStatusKind.loading,
          message: l10n.deviceStatusLoading,
        );
      }
      if (!completed || report == null) {
        return DeviceStatus(
          kind: DeviceStatusKind.probeMissing,
          message: l10n.deviceStatusProbeMissing,
          actionLabel: refresh,
          onAction: retry,
        );
      }
    }
    if (draft.stats == null) {
      return DeviceStatus(
        kind: DeviceStatusKind.loading,
        message: l10n.deviceStatusLoading,
      );
    }
    // A snapshot that arrived with values (even partial) is «ready»: the
    // missing fields are listed behind «Недоступно (N)» with their own
    // reasons; the banner only turns to «error» when nothing could be read
    // at all (a null/failed round sets `_fetchFailed` above).
    return DeviceStatus(
      kind: DeviceStatusKind.ready,
      message: l10n.deviceStatusReady,
      actionLabel: refresh,
      onAction: retry,
    );
  }

  String _probeErrorText(AppLocalizations l10n, ProbeErrorKind kind) =>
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

  List<_DeviceEntry> _entries(AppLocalizations l10n) {
    final connected = widget.detector.devices;
    final connectedKeys = connected.map((device) => device.key).toSet();
    final ordered = <({DeviceIdentity device, bool connected})>[
      for (final device in connected) (device: device, connected: true),
      for (final device in _disconnected.values)
        if (!connectedKeys.contains(device.key))
          (device: device, connected: false),
    ];
    return [
      for (final item in ordered)
        () {
          final device = item.device;
          final key = device.key;
          final stats = _stats[key];
          final loading = _loading.contains(key) || _inFlight.contains(key);
          final draft = _DeviceEntry(
            device: device,
            stats: stats,
            loading: loading,
            connected: item.connected,
            updatedAt: _updatedAt[key],
            status: const DeviceStatus(
              kind: DeviceStatusKind.loading,
              message: '…',
            ),
            title: '',
          );
          return _DeviceEntry(
            device: device,
            stats: stats,
            loading: loading,
            connected: item.connected,
            updatedAt: _updatedAt[key],
            status: _statusFor(draft, l10n).copyWith(enabled: item.connected),
            title: deviceDisplayName(device, stats, l10n, loading: loading),
          );
        }(),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return ListenableBuilder(
      listenable: widget.detector,
      builder: (context, _) {
        final entries = _entries(l10n);
        return LayoutBuilder(
          builder: (context, constraints) {
            final width = constraints.maxWidth;
            final narrow = width < AppDimens.deviceRailBreakpoint;
            final wideRail = width >= AppDimens.deviceWideRailBreakpoint;
            final railWidth = wideRail
                ? AppDimens.deviceRailWidth
                : AppDimens.deviceRailNarrowWidth;
            final mainWidth = narrow
                ? width
                : width - railWidth - AppTokens.space4;
            // The three groups of a card share one row once the main column
            // is wide enough for readable columns; below that they stack.
            final groupsInRow = mainWidth >= AppDimens.deviceGroupsRowMinWidth;
            final heading = _heading(context, l10n);
            final doctorSection = _doctorBlock(context, l10n);
            final cards = _cardsColumn(context, entries, groupsInRow);
            final hasSummary = entries.any(
              (entry) => entry.device.mode == DeviceMode.normal,
            );
            final summary = hasSummary
                ? _SummaryPanel(
                    entries: entries,
                    onRetry: _manualRefresh,
                    compact: narrow,
                  )
                : null;
            final firmware = widget.firmwareAside;
            final hasRail = summary != null || firmware != null;
            final rail = Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (summary != null) summary,
                if (summary != null && firmware != null)
                  const SizedBox(height: AppTokens.space4),
                if (firmware != null) firmware,
              ],
            );

            if (narrow) {
              // One column: summary → details → firmware. Nothing overlaps,
              // nothing is clipped, the caller's scroll owns the page.
              return Column(
                key: const ValueKey('device-layout-narrow'),
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  heading,
                  const SizedBox(height: AppTokens.space4),
                  if (summary != null) ...[
                    summary,
                    const SizedBox(height: AppTokens.space4),
                  ],
                  cards,
                  doctorSection,
                  if (firmware != null) ...[
                    const SizedBox(height: AppTokens.space4),
                    firmware,
                  ],
                ],
              );
            }

            if (widget.pinnedRail) {
              // Wide layout owned by this widget: the main column scrolls,
              // the rail (summary + firmware) stays pinned and never slides
              // under the pinned header.
              final controller = widget.scrollController ?? _fallbackScroll;
              final media = MediaQuery.of(context);
              final padding =
                  widget.padding ??
                  EdgeInsets.fromLTRB(
                    AppTokens.space4,
                    AppTokens.space4,
                    AppTokens.space4,
                    media.padding.bottom + AppTokens.space6,
                  );
              return Row(
                key: const ValueKey('device-layout-rail'),
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Expanded(
                    child: ScrollAffordance(
                      controller: controller,
                      hintKey: 'device',
                      child: ListView(
                        key: const ValueKey('device-main-scroll'),
                        controller: controller,
                        padding: padding,
                        children: [
                          heading,
                          const SizedBox(height: AppTokens.space4),
                          cards,
                          doctorSection,
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(width: AppTokens.space4),
                  SizedBox(
                    width: railWidth,
                    child: SingleChildScrollView(
                      key: const ValueKey('device-rail-scroll'),
                      controller: _railScroll,
                      padding: EdgeInsets.only(
                        bottom: media.padding.bottom + AppTokens.space6,
                      ),
                      child: rail,
                    ),
                  ),
                ],
              );
            }

            // Wide layout without a pinned rail (standalone widget / tests /
            // the 50-50 Recovery split): the whole page scrolls together.
            return Column(
              key: const ValueKey('device-layout-wide'),
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                heading,
                const SizedBox(height: AppTokens.space4),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [cards, doctorSection],
                      ),
                    ),
                    const SizedBox(width: AppTokens.space4),
                    if (hasRail) SizedBox(width: railWidth, child: rail),
                  ],
                ),
              ],
            );
          },
        );
      },
    );
  }

  Widget _doctorBlock(BuildContext context, AppLocalizations l10n) {
    if (!Platform.isWindows && !Platform.isMacOS && !Platform.isLinux) {
      return const SizedBox.shrink();
    }
    final readyAndroid = widget.detector.devices
        .where(
          (device) =>
              device.platform == DetectedPlatform.android &&
              device.issue == null &&
              (device.state == null || device.state == 'device'),
        )
        .toList(growable: false);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Wrap(
          spacing: AppTokens.space2,
          runSpacing: AppTokens.space1,
          children: [
            if (readyAndroid.isNotEmpty)
              TextButton.icon(
                key: const ValueKey('hardware-monitor-toggle'),
                onPressed: () => setState(
                  () => _hardwareMonitorVisible = !_hardwareMonitorVisible,
                ),
                icon: const Icon(Icons.speed_outlined, size: AppTokens.iconMd),
                label: Text(l10n.monitorToggleButton),
              ),
            TextButton.icon(
              key: const ValueKey('android-doctor-toggle'),
              onPressed: () => setState(
                () => _androidDoctorVisible = !_androidDoctorVisible,
              ),
              icon: const Icon(
                Icons.medical_information_outlined,
                size: AppTokens.iconMd,
              ),
              label: Text(l10n.androidDoctorButton),
            ),
          ],
        ),
        if (_hardwareMonitorVisible && readyAndroid.isNotEmpty)
          Padding(
            key: const ValueKey('device-hardware-monitor-slot'),
            padding: const EdgeInsets.only(bottom: AppTokens.space4),
            child: HardwareMonitorPanel(
              key: ValueKey('hw-monitor-${readyAndroid.first.key}'),
              device: readyAndroid.first,
              monitorService: widget.monitorService,
              autoStart:
                  widget.monitorService != null ||
                  !Platform.environment.containsKey('FLUTTER_TEST'),
            ),
          ),
        if (_androidDoctorVisible)
          AndroidDoctorPanel(
            key: const ValueKey('android-doctor-panel'),
            detector: widget.detector,
            doctor: widget.androidDoctor,
            autoRun:
                widget.androidDoctor != null ||
                !Platform.environment.containsKey('FLUTTER_TEST'),
          ),
      ],
    );
  }

  Widget _heading(BuildContext context, AppLocalizations l10n) {
    final theme = Theme.of(context);
    return Wrap(
      alignment: WrapAlignment.spaceBetween,
      crossAxisAlignment: WrapCrossAlignment.center,
      spacing: AppTokens.space3,
      runSpacing: AppTokens.space2,
      children: [
        Text(
          l10n.deviceSectionTitle,
          style: theme.textTheme.titleLarge,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
        ),
        DiagnosticsExportButton(
          detector: widget.detector,
          saveReport: widget.exportSave,
        ),
      ],
    );
  }

  Widget _cardsColumn(
    BuildContext context,
    List<_DeviceEntry> entries,
    bool groupsInRow,
  ) {
    final l10n = AppLocalizations.of(context);
    if (entries.isEmpty) {
      return AppSection(
        id: 'device-info',
        title: null,
        child: DeviceEmptyState(
          icon: Icons.usb,
          title: l10n.deviceEmptyTitle,
          body: l10n.deviceEmptyBody,
        ),
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (var i = 0; i < entries.length; i++) ...[
          if (i > 0) const SizedBox(height: AppTokens.space6),
          DeviceCard(
            key: ValueKey('device-card-${entries[i].device.key}'),
            device: entries[i].device,
            title: entries[i].title,
            status: entries[i].status,
            stats: entries[i].stats,
            updatedAt: entries[i].updatedAt,
            loading: entries[i].loading,
            groupsInRow: groupsInRow,
            onRefresh: entries[i].device.mode == DeviceMode.normal
                ? () => _manualRefresh(entries[i].device)
                : null,
          ),
        ],
      ],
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
class DiagnosticsExportButton extends StatelessWidget {
  const DiagnosticsExportButton({
    required this.detector,
    this.saveReport,
    this.saveJson,
    this.appVersion,
    super.key,
  });

  final DeviceDetector detector;

  /// Overrides the save flow (tests); production uses [FilePicker.saveFile].
  final Future<Object?> Function(String fileName, String content)? saveReport;

  /// Overrides the baked app version (tests).
  final String? appVersion;

  /// Overrides the JSON save flow (tests).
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
      // Saving is best-effort: a cancelled/failed dialog stays silent here.
    }
  }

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
    // Wrap, not Row: on a phone-width window the two glass buttons drop to
    // the next line instead of overflowing.
    return Wrap(
      spacing: AppTokens.space4,
      runSpacing: AppTokens.space4,
      children: [
        GlassSurfaceButton(
          mode: mode,
          quality: LiquidGlassTheme.scrollingContentQuality,
          height: AppDimens.controlHeight,
          padding: const EdgeInsets.symmetric(horizontal: AppTokens.space4),
          semanticLabel: l10n.deviceExportDiagnostics,
          onPressed: () => unawaited(_export(context)),
          child: Text(
            l10n.deviceExportDiagnostics,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ),
        GlassSurfaceButton(
          mode: mode,
          quality: LiquidGlassTheme.scrollingContentQuality,
          height: AppDimens.controlHeight,
          padding: const EdgeInsets.symmetric(horizontal: AppTokens.space4),
          semanticLabel: l10n.deviceExportJson,
          onPressed: () => unawaited(_exportJson(context)),
          child: Text(
            l10n.deviceExportJson,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ),
      ],
    );
  }
}

/// Summary panel: one battery card per device. On narrow windows it is a
/// full-width block above the detail cards; on wide windows it rides in the
/// fixed right rail.
class _SummaryPanel extends StatelessWidget {
  const _SummaryPanel({
    required this.entries,
    required this.onRetry,
    this.compact = false,
  });

  final List<_DeviceEntry> entries;
  final void Function(DeviceIdentity device) onRetry;

  /// Narrow window: smaller ring, full-width cards.
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final normal = entries
        .where((entry) => entry.device.mode == DeviceMode.normal)
        .toList(growable: false);
    if (normal.isEmpty) return const SizedBox.shrink();
    final cards = <Widget>[
      for (final entry in normal)
        Padding(
          padding: const EdgeInsets.only(bottom: AppTokens.space4),
          child: DeviceSummaryCard(
            key: ValueKey('device-summary-card-${entry.device.key}'),
            device: entry.device,
            title: entry.title,
            stats: entry.stats,
            loading: entry.loading,
            updatedAt: entry.updatedAt,
            compact: compact,
            onRetry: () => onRetry(entry.device),
          ),
        ),
    ];
    return Column(
      key: const ValueKey('device-summary-panel'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: cards,
    );
  }
}
