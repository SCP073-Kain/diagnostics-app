import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart' show visibleForTesting;
import 'package:flutter/services.dart' show rootBundle;

import '../../models/device.dart';
import 'adb_binary.dart';
import 'battery_probe.dart';
import 'device_log.dart';
import 'process_runner.dart';

import '../updater/update_bootstrap.dart' show UpdateBootstrap;

/// Why a probe step failed; the UI maps every kind to a plain-language
/// message (никаких сырых stderr в интерфейсе — детали идут в журнал).
enum ProbeErrorKind {
  /// adb is not available on the desktop host.
  adbMissing,

  /// The APK asset is missing from the app bundle (broken build).
  apkMissing,

  /// The device refuses adb commands (USB debugging not authorized).
  notAuthorized,

  /// The device went away mid-cycle (unplugged / offline).
  deviceOffline,

  /// The ROM blocks installs over USB (Xiaomi/Honor «Установка через USB»).
  usbInstallDisabled,

  /// The ROM rejected the targetSdk (deprecated SDK version).
  targetSdkRejected,

  /// A lower versionCode than the installed probe blocked the update.
  downgrade,

  /// Any other install failure (detail carries the adb output excerpt).
  installFailed,

  /// The probe ran but never reported its JSON within the deadline.
  noResult,

  /// The package could not be removed after 3 attempts.
  uninstallFailed,
}

/// One failed probe step. [detail] is for the journal/UI hint, never a raw
/// dump into the interface.
class ProbeException implements Exception {
  ProbeException(this.kind, {this.detail});

  final ProbeErrorKind kind;
  final String? detail;

  /// The manual removal command shown when the desktop cannot delete the
  /// probe itself.
  static const String manualUninstallCommand =
      'adb uninstall $kBatteryProbePackage';

  @override
  String toString() => '$kind${detail == null ? '' : ': $detail'}';
}

/// Lifecycle owner of the Android battery probe.
///
/// Contract: the desktop installs the probe APK over adb, launches it,
/// reads the JSON report and GUARANTEES the uninstall — the removal runs in
/// a `finally` block with up to 3 attempts plus a `pm list packages`
/// verification, and any device that escapes a cycle is remembered by
/// serial («зонд мог остаться») and cleaned on the next connection or the
/// next stats round. The probe is read-only, needs no permissions and has
/// no «keep installed» option.
class BatteryProbeService {
  BatteryProbeService({
    ProcessRunner? runner,
    AdbBinaryResolver? adb,
    Future<String?> Function()? apkPathProvider,
    this.residueStoreProvider,
    this.resultTimeout = const Duration(seconds: 15),
    this.pollInterval = const Duration(milliseconds: 700),
    Future<void> Function(Duration delay)? delay,
    DateTime Function()? clock,
  }) : _runner = runner ?? const ProcessRunner(environment: AdbBinaryResolver.serverEnvironment, timeout: Duration(seconds: 20)),
       _adb = adb ?? AdbBinaryResolver(),
       _apkPathProvider = apkPathProvider ?? _assetApkPath,
       _delay = delay ?? Future<void>.delayed,
       _now = clock ?? DateTime.now;

  final ProcessRunner _runner;
  final AdbBinaryResolver _adb;
  final Future<String?> Function() _apkPathProvider;

  /// Optional production store for the residue file (tests inject a temp
  /// directory provider; null falls back to the system temp dir).
  final Future<Directory?> Function()? residueStoreProvider;
  final Duration resultTimeout;
  final Duration pollInterval;
  final Future<void> Function(Duration delay) _delay;

  /// Wall clock used for the result deadline (injectable for tests; the
  /// wait loop calls `_delay(0)` so a fake async can fast-forward it).
  final DateTime Function() _now;

  /// Whether a probe cycle is currently running for [serial] (install →
  /// run → read → uninstall). Lets the UI show a stable «probe in flight»
  /// state instead of guessing from timers.
  bool isCycleRunning(String serial) => _running.contains(serial);

  final Set<String> _running = {};

  /// Serials with a possibly-installed probe (persisted so a crash or an
  /// unplug never orphans the package silently).
  final Set<String> _residue = {};

  /// Serials whose probe cycle already completed this session — the probe
  /// runs ONCE per device per session; refreshes reuse the cached report.
  final Map<String, BatteryProbeReport?> _completed = {};

  /// Last failed probe step per serial (the UI shows a plain-language
  /// message; cleared on any success for that serial).
  final Map<String, ProbeErrorKind> _lastErrors = {};

  String? _apkPathCache;
  File? _residueFile;
  Future<void>? _residueLoad;

  /// Persisted «probe may still be installed» flags (read-mostly).
  Iterable<String> get flaggedSerials => List.unmodifiable(_residue);

  /// [flaggedSerials] after the persisted store is loaded — the
  /// deterministic way to inspect flags from the outside.
  Future<Iterable<String>> loadFlaggedSerials() async {
    await _ensureResidueLoaded();
    return flaggedSerials;
  }

  /// Production wiring: the residue store lives next to the device journal
  /// (`<support>/logs`), so «зонд мог остаться» survives app restarts.
  factory BatteryProbeService.production() => BatteryProbeService(
    residueStoreProvider: defaultResidueStore,
  );

  /// Resolves the directory for the residue file; null when the support
  /// directory is unavailable (in-memory only).
  static Future<Directory?> defaultResidueStore() async {
    try {
      final updates = await UpdateBootstrap.resolveDownloadDirectory();
      return Directory('${updates.parent.path}${Platform.pathSeparator}logs');
    } on Object {
      return null;
    }
  }

  bool isFlagged(String serial) => _residue.contains(serial);

  /// Why the last probe round for [serial] failed, or null when it
  /// succeeded (or never ran).
  ProbeErrorKind? lastError(String serial) => _lastErrors[serial];

  /// Whether a probe cycle has already finished for [serial] in this
  /// session (successfully or not). Lets the UI derive a stable probe
  /// status synchronously instead of re-querying adb on every rebuild.
  bool hasCompleted(String serial) => _completed.containsKey(serial);

  /// The report captured by the completed probe cycle, or null when the
  /// probe never ran / returned nothing. Cached for the session.
  BatteryProbeReport? completedReport(String serial) => _completed[serial];

  /// Test seam: records a finished probe cycle for [serial] without touching
  /// adb, so widget tests can exercise the probe-backed statuses with a real
  /// service instance (the UI only reads the synchronous getters above).
  @visibleForTesting
  void seedCompletedForTest(
    String serial,
    BatteryProbeReport? report, {
    ProbeErrorKind? error,
  }) {
    _completed[serial] = report;
    if (error != null) {
      _lastErrors[serial] = error;
    } else {
      _lastErrors.remove(serial);
    }
  }

  // -- Public lifecycle ---------------------------------------------------

  /// Full cycle for one device: install → run → read → uninstall (finally).
  /// Cached per serial per session; residue from an earlier failed cycle is
  /// cleaned before anything else. Never throws — a failure is remembered
  /// (null) and reported through the journal.
  Future<BatteryProbeReport?> collectOnce(DeviceIdentity device) async {
    if (device.platform == DetectedPlatform.ios) return null;
    final serial = device.id;
    if (_completed.containsKey(serial)) {
      // The cycle already ran this session: no file probe, no adb — the
      // cached report is returned synchronously. A device that escaped a
      // cycle (unplugged before the uninstall) still gets its residue
      // checked right here when the store was already loaded.
      if (isFlagged(serial)) {
        unawaited(_cleanupFlagged(serial));
      } else if (_residueLoad == null) {
        await _ensureResidueLoaded();
        if (isFlagged(serial)) unawaited(_cleanupFlagged(serial));
      }
      return _completed[serial];
    }
    await _ensureResidueLoaded();
    if (device.issue == DeviceIssue.androidUnauthorized ||
        device.state == 'unauthorized') {
      return null;
    }
    BatteryProbeReport? report;
    _running.add(serial);
    try {
      report = await _runCycle(serial);
      _lastErrors.remove(serial);
    } on ProbeException catch (error) {
      _lastErrors[serial] = error.kind;
      _logEvent('probe cycle failed serial=$serial: $error');
    } on Object catch (error) {
      _lastErrors[serial] = ProbeErrorKind.installFailed;
      _logEvent('probe cycle crashed serial=$serial: $error');
    } finally {
      _running.remove(serial);
      _completed[serial] = report;
    }
    return report;
  }

  /// Removes leftover probe files/package from a flagged serial (runs
  /// fire-and-forget on reconnect; never throws into the caller).
  Future<void> _cleanupFlagged(String serial) async {
    final adb = await _resolveAdb();
    if (adb == null) return;
    try {
      await _removeProbeFiles(adb, serial);
      final removed = await _uninstallVerified(adb, serial);
      if (removed) {
        await _unflagResidue(serial);
        _logEvent('probe residue removed on reconnect serial=$serial');
      }
    } on Object {
      // Device gone again — the flag stays for the next connection.
    }
  }

  /// Manual removal («Удалить зонд с устройства»): uninstall with up to 3
  /// attempts, verify via `pm list packages`, then clean leftover files.
  /// Returns true only after the verification shows the package gone;
  /// throws [ProbeException] of kind [ProbeErrorKind.uninstallFailed]
  /// otherwise.
  Future<bool> uninstallVerified(DeviceIdentity device) async {
    await _ensureResidueLoaded();
    final adb = await _resolveAdb();
    if (adb == null) throw ProbeException(ProbeErrorKind.adbMissing);
    final serial = device.id;
    _logEvent('probe manual removal serial=$serial');
    final removed = await _uninstallVerified(adb, serial);
    await _removeProbeFiles(adb, serial);
    if (!removed) {
      await _flagResidue(serial);
      throw ProbeException(
        ProbeErrorKind.uninstallFailed,
        detail: ProbeException.manualUninstallCommand,
      );
    }
    await _unflagResidue(serial);
    _lastErrors.remove(device.id);
    _logEvent('probe removed serial=$serial');
    return true;
  }

  /// Startup/reconnect sweep: for every given serial check the package and
  /// remove it when found. Serials without the package only get their
  /// (stale) residue flag cleared.
  Future<void> cleanupDevices(Iterable<String> serials) async {
    await _ensureResidueLoaded();
    final adb = await _resolveAdb();
    if (adb == null) return;
    for (final serial in serials.toSet()) {
      final installed = await _isInstalled(adb, serial);
      if (!installed) {
        await _unflagResidue(serial);
        continue;
      }
      _logEvent('probe residue detected serial=$serial');
      await _removeProbeFiles(adb, serial);
      final removed = await _uninstallVerified(adb, serial);
      if (removed) {
        await _unflagResidue(serial);
        _logEvent('probe residue removed serial=$serial');
      }
    }
  }

  /// Is the probe package currently installed on the device?
  Future<bool> isInstalled(DeviceIdentity device) async {
    final adb = await _resolveAdb();
    if (adb == null) return false;
    return _isInstalled(adb, device.id);
  }

  // -- Cycle --------------------------------------------------------------

  Future<BatteryProbeReport?> _runCycle(String serial) async {
    final adb = await _resolveAdb();
    if (adb == null) throw ProbeException(ProbeErrorKind.adbMissing);

    // Residue from an earlier failed cycle: clean BEFORE collecting so the
    // fresh install starts from a verified-absent package.
    if (isFlagged(serial)) {
      _logEvent('probe residue cleanup before cycle serial=$serial');
      await _removeProbeFiles(adb, serial);
      final removed = await _uninstallVerified(adb, serial);
      if (removed) await _unflagResidue(serial);
    }
    final alive = await _shell(adb, serial, 'true');
    if (alive.failure != null) {
      throw ProbeException(
        ProbeErrorKind.deviceOffline,
        detail: alive.stderr,
      );
    }

    await _ensureInstalled(adb, serial);
    BatteryProbeReport? report;
    var removed = false;
    try {
      report = await _launchAndRead(adb, serial);
    } finally {
      // GUARANTEED removal — even on timeout, garbage output or crash.
      removed = await _uninstallVerified(adb, serial);
      await _removeProbeFiles(adb, serial);
      if (removed) {
        await _unflagResidue(serial);
        _logEvent('probe uninstalled serial=$serial');
      } else {
        // The phone was likely unplugged mid-cycle; remember it and clean
        // on the next connection of the same serial. The report is NOT
        // returned: the cycle only counts as complete when the probe is
        // verifiably gone, so the next connection runs a clean one.
        await _flagResidue(serial);
        _logEvent('probe UNINSTALL FAILED serial=$serial (residue flagged)');
      }
    }
    if (!removed) {
      throw ProbeException(
        ProbeErrorKind.uninstallFailed,
        detail: ProbeException.manualUninstallCommand,
      );
    }
    if (report == null) throw ProbeException(ProbeErrorKind.noResult);
    if (report.probeVersion != kBatteryProbeVersion) {
      throw ProbeException(
        ProbeErrorKind.noResult,
        detail: 'probe version ${report.probeVersion} != $kBatteryProbeVersion',
      );
    }
    return report;
  }

  Future<void> _ensureInstalled(String adb, String serial) async {
    final apkPath = await _prepareApk();
    if (apkPath == null) throw ProbeException(ProbeErrorKind.apkMissing);
    final installedVersion = await _installedVersion(adb, serial);
    if (installedVersion == kBatteryProbeVersion) return;
    await _installApk(adb, serial, apkPath);
    _logEvent('probe installed serial=$serial apk=$apkPath');
  }

  Future<void> _installApk(String adb, String serial, String apkPath) async {
    final record = await _run(
      adb,
      ['-s', serial, 'install', '-r', apkPath],
    );
    if (record.outcome == ProcessOutcome.ok) return;
    final output = '${record.stderrHead}\n${record.stdout ?? ''}'.toLowerCase();
    if (output.contains('unauthorized')) {
      throw ProbeException(
        ProbeErrorKind.notAuthorized,
        detail: _excerpt(record),
      );
    }
    if (output.contains('device offline') || output.contains('device not found')) {
      throw ProbeException(
        ProbeErrorKind.deviceOffline,
        detail: _excerpt(record),
      );
    }
    if (output.contains('user_restricted') ||
        output.contains('cancelled by user') ||
        output.contains('canceled by user')) {
      throw ProbeException(
        ProbeErrorKind.usbInstallDisabled,
        detail: _excerpt(record),
      );
    }
    if (output.contains('deprecated_sdk_version')) {
      throw ProbeException(
        ProbeErrorKind.targetSdkRejected,
        detail: _excerpt(record),
      );
    }
    if (output.contains('version_downgrade') ||
        output.contains('update_incompatible')) {
      // A stale probe with a higher versionCode blocks the update: remove
      // it once and retry a single time before giving up.
      await _uninstallVerified(adb, serial);
      final retry = await _run(adb, [
        '-s',
        serial,
        'install',
        '-r',
        apkPath,
      ]);
      if (retry.outcome == ProcessOutcome.ok) return;
      throw ProbeException(
        ProbeErrorKind.downgrade,
        detail: _excerpt(retry),
      );
    }
    throw ProbeException(
      ProbeErrorKind.installFailed,
      detail: _excerpt(record),
    );
  }

  /// Launches the probe via BOTH entry points and polls until the JSON
  /// appears or the deadline passes.
  ///
  /// Live ROM findings (Honor/MagicOS):
  /// - broadcasts into a just-installed (stopped-state) app are silently
  ///   dropped without `--include-stopped-packages`;
  /// - some ROMs suppress third-party app logs entirely, so logcat may
  ///   never carry the report — the file in the probe's own external dir
  ///   is polled alongside logcat, never as a last resort.
  Future<BatteryProbeReport?> _launchAndRead(
    String adb,
    String serial,
  ) async {
    final deadline = _now().add(resultTimeout);
    final receiver = await _shell(
      adb,
      serial,
      'am broadcast --include-stopped-packages '
      '-n $kBatteryProbePackage/.ProbeReceiver',
    );
    if (!_launchAccepted(receiver)) {
      _logEvent('probe broadcast refused: ${receiver.failure?.name}');
    }
    final activity = await _shell(
      adb,
      serial,
      'am start -n $kBatteryProbePackage/.ProbeActivity',
    );
    if (!_launchAccepted(activity)) {
      _logEvent('probe am start refused: ${activity.failure?.name}');
    }
    Future<BatteryProbeReport?> readOnce() async {
      final log = await _shell(adb, serial, 'logcat -d -s BATTERY_PROBE');
      final report = BatteryProbeParser.parseLogcat(log.stdout);
      if (report != null) return report;
      final file = await _shell(
        adb,
        serial,
        'cat /sdcard/Android/data/$kBatteryProbePackage/files/battery_probe.json',
      );
      return BatteryProbeParser.parseJson(file.stdout);
    }

    while (_now().isBefore(deadline)) {
      final report = await readOnce();
      if (report != null) return report;
      await _delay(pollInterval);
    }
    return null;
  }

  bool _launchAccepted(_Source launch) =>
      launch.failure == null &&
      !(launch.stderr ?? '').contains('SecurityException') &&
      !(launch.stderr ?? '').contains('not exported');

  Future<bool> _uninstallVerified(String adb, String serial) async {
    for (var attempt = 1; attempt <= 3; attempt++) {
      final record = await _run(adb, [
        '-s',
        serial,
        'uninstall',
        kBatteryProbePackage,
      ]);
      if (record.outcome == ProcessOutcome.ok &&
          await _verifyAbsent(adb, serial)) {
        return true;
      }
      await _delay(Duration(milliseconds: 300 * attempt));
    }
    return !(await _isInstalled(adb, serial));
  }

  /// The only accepted proof of removal: the package must be missing from
  /// `pm list packages` — «Success» alone is not trusted.
  Future<bool> _verifyAbsent(String adb, String serial) async =>
      !(await _isInstalled(adb, serial));

  Future<bool> _isInstalled(String adb, String serial) async {
    final record = await _shell(
      adb,
      serial,
      'pm list packages $kBatteryProbePackage',
    );
    if (record.failure != null) return false;
    return (record.stdout ?? '').contains(
      'package:$kBatteryProbePackage',
    );
  }

  Future<String?> _installedVersion(String adb, String serial) async {
    final record = await _shell(
      adb,
      serial,
      'dumpsys package $kBatteryProbePackage',
    );
    if (record.failure != null) return null;
    final match = RegExp(
      r'versionName=([\w.\-]+)',
    ).firstMatch(record.stdout ?? '');
    return match?.group(1);
  }

  /// Deletes the probe's own files after removal: its external dir is
  /// normally wiped by the uninstall, but the check is explicit, and
  /// /data/local/tmp never holds anything the probe wrote — swept anyway.
  /// Nothing outside the probe's own paths is ever touched.
  Future<void> _removeProbeFiles(String adb, String serial) async {
    await _shell(
      adb,
      serial,
      'rm -rf /sdcard/Android/data/$kBatteryProbePackage; '
      'rm -f /data/local/tmp/battery_probe*',
    );
  }

  /// Runs one shell command on the device; every invocation lands in the
  /// device journal (with time and masked serial).
  Future<_Source> _shell(String adb, String serial, String command) async {
    final record = await _run(adb, ['-s', serial, 'shell', command]);
    return _Source(
      stdout: record.stdout ?? record.stdoutHead,
      stderr: record.stderrHead,
      failure: record.outcome == ProcessOutcome.ok
          ? null
          : record.outcome,
    );
  }

  /// One recorded adb invocation (the journal entry carries the time, the
  /// masked serial and the outcome).
  Future<ProcessRunRecord> _run(String adb, List<String> arguments) async {
    final record = await _runner.runRecorded(adb, arguments);
    DeviceLog.instance.record(record);
    return record;
  }

  static String _excerpt(ProcessRunRecord record) =>
    '${record.stderrHead} ${record.stdout ?? ''}'
          .trim()
          .substringSafe(200);

  Future<String?> _resolveAdb() => _adb.resolve();

  Future<String?> _prepareApk() async {
    if (_apkPathCache != null) return _apkPathCache;
    final path = await _apkPathProvider();
    if (path != null) _apkPathCache = path;
    return path;
  }

  /// Writes the bundled probe APK to a temp file (adb install needs a real
  /// path — Flutter assets are not files on disk). Null when the asset is
  /// missing (broken build): the service refuses instead of improvising.
  static Future<String?> _assetApkPath() async {
    try {
      final data = await rootBundle.load('assets/probe/battery-probe.apk');
      final bytes = data.buffer.asUint8List(
        data.offsetInBytes,
        data.lengthInBytes,
      );
      final dir = await Directory.systemTemp.createTemp('battery-probe');
      final file = File('${dir.path}/battery-probe.apk');
      await file.writeAsBytes(bytes, flush: true);
      return file.path;
    } on Object {
      return null;
    }
  }

  // -- Residue persistence -----------------------------------------------

  void _logEvent(String message) {
    DeviceLog.instance.event('PROBE $message');
  }

  Future<void> _flagResidue(String serial) async {
    _residue.add(serial);
    await _persistResidue();
  }

  Future<void> _unflagResidue(String serial) async {
    if (_residue.remove(serial)) await _persistResidue();
  }

  Future<void> _persistResidue() async {
    final file = _residueFile ?? await _resolveResidueFile();
    try {
      await file.writeAsString(
        jsonEncode({
          'serials': _residue.toList()..sort(),
        }),
        flush: true,
      );
    } on Object {
      // Best effort: an unwritable store must not break the cycle.
    }
  }

  /// Eager, single-shot load of the persisted flags: every public entry
  /// point awaits it, so reconnect logic sees the previous session's
  /// «зонд мог остаться» flags before deciding anything.
  Future<void> _ensureResidueLoaded() {
    return _residueLoad ??= () async {
      final file = await _resolveResidueFile();
      try {
        final decoded = jsonDecode(await file.readAsString());
        if (decoded is Map<String, Object?> &&
            decoded['serials'] is List<Object?>) {
          _residue.addAll(
            (decoded['serials'] as List<Object?>).whereType<String>(),
          );
        }
      } on Object {
        // Missing/corrupt file: start with an empty flag set.
      }
    }();
  }

  Future<File> _resolveResidueFile() async {
    final existing = _residueFile;
    if (existing != null) return existing;
    final residueProvider = residueStoreProvider;
    final store = residueProvider != null ? await residueProvider() : null;
    final directory = store ?? Directory.systemTemp;
    final file = File('${directory.path}/battery_probe_residue.json');
    _residueFile = file;
    return file;
  }
}

/// Outcome of one adb shell step in the probe lifecycle.
class _Source {
  const _Source({this.stdout, this.failure, this.stderr});

  final String? stdout;
  final ProcessOutcome? failure;
  final String? stderr;
}

extension on String {
  String substringSafe(int max) =>
      length <= max ? this : '${substring(0, max)}…';
}
