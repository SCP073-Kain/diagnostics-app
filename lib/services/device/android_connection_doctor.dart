import 'dart:io';

import 'adb_binary.dart';
import 'adb_source.dart';
import 'device_log.dart';
import 'device_detector.dart';
import 'process_runner.dart';
import 'usb_enumerator.dart';
import 'usb_ids.dart';

/// Why `adb devices` failed to talk to the local ADB server.
enum AndroidServerFailure {
  none,
  notRunning,
  remoteHostBlocked,
  versionMismatch,
  unknown,
}

/// Action kinds the in-app doctor can execute on demand.
enum AndroidDoctorAction { autoFix, repairServer, reconnect, restartUsb }

/// Outcome of a doctor action: localized explanation lives in the UI layer.
enum DoctorActionStatus { success, failed, needsAdmin }

enum AndroidDoctorStepStatus { running, done, failed }

/// Live progress notification from a doctor repair action, so the UI shows
/// a determinate progress bar and a step-by-step journal of what happened.
class AndroidDoctorStepEvent {
  const AndroidDoctorStepEvent({
    required this.stepIndex,
    required this.totalSteps,
    required this.stepId,
    required this.status,
    this.detail = '',
  });

  final int stepIndex;
  final int totalSteps;
  final String stepId;
  final AndroidDoctorStepStatus status;
  final String detail;
}

/// One structured finding shown by the doctor panel. [detail] and
/// [instanceLabel] are safe to display (identifiers masked); [instanceId]
/// keeps the real PnP DeviceID only for executing `pnputil`.
class AndroidFinding {
  const AndroidFinding({
    required this.kind,
    this.detail = '',
    this.instanceId,
    this.instanceLabel,
    this.problemCode,
  });

  final AndroidFindingKind kind;
  final String detail;
  final String? instanceId;
  final String? instanceLabel;
  final int? problemCode;
}

enum AndroidFindingKind {
  adbMissing,
  serverRemoteHostBlocked,
  serverNotRunning,
  serverVersionMismatch,
  usbEnumerationFailed,
  usbDriverProblem,
  unauthorized,
  offline,
  debuggingDisabled,
  usbAdbInterfaceSilent,
  noPhoneOnUsb,
  healthy,
}

/// Immutable snapshot produced by [AndroidConnectionDoctor.inspect].
class AndroidDoctorReport {
  const AndroidDoctorReport({
    required this.adbFound,
    required this.serverOk,
    required this.usbEnumerationOk,
    required this.findings,
    required this.healthy,
    required this.readyCount,
    required this.adbCount,
    required this.adbSerials,
    this.adbPath,
    this.adbSource,
    this.adbVersion,
    this.serverFailure = AndroidServerFailure.none,
    this.serverErrorSnippet = '',
    this.windowsDeviceCount = 0,
    this.usbCandidateCount = 0,
    this.hasRestartableUsbInterface = false,
  });

  final bool adbFound;
  final bool serverOk;
  final bool usbEnumerationOk;
  final List<AndroidFinding> findings;
  final bool healthy;
  final int readyCount;
  final int adbCount;
  final List<String> adbSerials;
  final String? adbPath;
  final String? adbSource;
  final String? adbVersion;
  final AndroidServerFailure serverFailure;
  final String serverErrorSnippet;
  final int windowsDeviceCount;
  final int usbCandidateCount;
  final bool hasRestartableUsbInterface;
}

class AndroidDoctorActionResult {
  const AndroidDoctorActionResult({
    required this.status,
    required this.action,
    required this.report,
    this.detail = '',
  });

  final DoctorActionStatus status;
  final AndroidDoctorAction action;
  final AndroidDoctorReport report;
  final String detail;
}

/// Diagnoses and repairs Android-over-USB/adb connection problems from inside
/// the desktop app — no separate SDK installation or command line needed.
///
/// The doctor checks the adb binary, whether the local daemon is reachable
/// (and why it fails: socket-env remote-host refusal, daemon down, version
/// mismatch), Windows PnP USB enumeration and driver problem codes (code 28
/// missing driver, code 43 device error, etc.), and cross-checks the USB
/// phone candidates against `adb devices -l` states (unauthorized,
/// authorizing, offline, debugging off).
class AndroidConnectionDoctor {
  AndroidConnectionDoctor({
    this.detector,
    ProcessRunner? runner,
    ProcessRunner? longRunner,
    AdbBinaryResolver? adbResolver,
    void Function(String message)? log,
  }) : _runner =
           runner ??
           ProcessRunner(
             environment: AdbBinaryResolver.platformServerEnvironment,
           ),
       _longRunner =
           longRunner ??
           ProcessRunner(
             timeout: const Duration(seconds: 90),
             environment: AdbBinaryResolver.platformServerEnvironment,
           ),
       _adb = adbResolver ?? AdbBinaryResolver(),
       _log = log ?? DeviceLog.instance.event;

  final DeviceDetector? detector;
  final ProcessRunner _runner;

  /// Longer-timeout runner for user-driven repairs (UAC confirmation, USB
  /// interface restart) that must not be cut off at the 5 s poll deadline.
  final ProcessRunner _longRunner;
  final AdbBinaryResolver _adb;
  final void Function(String message) _log;

  /// Optional listener receiving live step progress for every repair action.
  void Function(AndroidDoctorStepEvent event)? onProgress;

  void _emit(
    int step,
    int total,
    String id,
    AndroidDoctorStepStatus status, [
    String detail = '',
  ]) {
    onProgress?.call(
      AndroidDoctorStepEvent(
        stepIndex: step,
        totalSteps: total,
        stepId: id,
        status: status,
        detail: detail,
      ),
    );
  }

  Future<AndroidDoctorReport> inspect() async {
    final adbPath = await _adb.resolve();
    var adbVersion = '';
    String? adbVersionLine;
    var serverOk = false;
    var serverFailure = AndroidServerFailure.none;
    var serverSnippet = '';
    List<AdbDeviceLine> adbLines = const [];

    if (adbPath == null) {
      serverFailure = AndroidServerFailure.unknown;
    } else {
      final versionInfo = await _runner.runDetailed(adbPath, const ['version']);
      adbVersion = versionInfo?.stdout ?? '';
      for (final line in adbVersion.split('\n')) {
        final trimmed = line.trim();
        if (trimmed.startsWith('Version ') ||
            trimmed.startsWith('Android Debug Bridge version')) {
          adbVersionLine ??= trimmed;
        }
      }
      adbVersionLine ??= adbVersion.trim().split('\n').firstOrNull;

      final devicesInfo = await _runner.runDetailed(adbPath, const [
        'devices',
        '-l',
      ]);
      if (devicesInfo != null && devicesInfo.exitCode == 0) {
        serverOk = true;
        adbLines = AdbTrackDevicesClient.parseDevicesLong(devicesInfo.stdout);
      } else {
        serverSnippet = _cleanErrorSnippet(
          '${devicesInfo?.stderr ?? ''}\n${devicesInfo?.stdout ?? ''}',
        );
        final combined = serverSnippet.toLowerCase();
        if (combined.contains('cannot start server on remote host')) {
          serverFailure = AndroidServerFailure.remoteHostBlocked;
        } else if (combined.contains('server version') &&
            (combined.contains('match') || combined.contains('protocol'))) {
          serverFailure = AndroidServerFailure.versionMismatch;
        } else if (devicesInfo == null) {
          serverFailure = AndroidServerFailure.unknown;
        } else {
          serverFailure = AndroidServerFailure.notRunning;
        }
      }
    }

    // Windows PnP enumeration (also reports driver problem codes).
    final isWin = Platform.isWindows;
    var usbEnumerationOk = true;
    var rawWindows = const <WindowsPnpEntry>[];
    var usbGroups = const <UsbDeviceInfo>[];
    if (isWin) {
      final raw = await UsbEnumerator(_runner).queryWindowsPnp();
      usbEnumerationOk = raw != null;
      rawWindows = raw ?? const <WindowsPnpEntry>[];
      usbGroups = UsbEnumerator.fromWindowsPnp(rawWindows);
    }

    final adbSerialsLower = {
      for (final line in adbLines) line.serial.toLowerCase(),
    };
    final usbCandidates = <UsbDeviceInfo>[
      for (final group in usbGroups)
        if (hintFor(group) == UsbHint.androidVendor &&
            !(group.serial != null &&
                adbSerialsLower.contains(group.serial!.toLowerCase())))
          group,
    ];

    // Driver-problem groups: Android vendor devices or ADB interfaces with a
    // non-zero Windows ConfigManagerErrorCode (28 = no driver, 43 = error…).
    AndroidFinding? driverFinding;
    for (final group in usbGroups) {
      final isAndroidOrAdb =
          hintFor(group) == UsbHint.androidVendor ||
          group.hasAdbInterface ||
          group.service?.toLowerCase() == 'androidwinusb';
      final code = group.problemCode;
      if (isAndroidOrAdb && code != null && code != 0) {
        driverFinding ??= AndroidFinding(
          kind: AndroidFindingKind.usbDriverProblem,
          problemCode: code,
          detail: group.name ?? '',
          instanceId: group.instanceId,
          instanceLabel: maskInstanceId(group.instanceId ?? ''),
        );
      }
    }
    // Also catch standalone ADB interfaces with driver errors that were
    // attached under a non-listed VID.
    for (final entry in rawWindows) {
      if (entry.isAdbLike && (entry.problemCode ?? 0) != 0) {
        driverFinding ??= AndroidFinding(
          kind: AndroidFindingKind.usbDriverProblem,
          problemCode: entry.problemCode,
          detail: entry.name ?? '',
          instanceId: entry.deviceId,
          instanceLabel: maskInstanceId(entry.deviceId),
        );
      }
    }

    final unauthorized = <AdbDeviceLine>[
      for (final line in adbLines)
        if (line.state == 'unauthorized' || line.state == 'authorizing') line,
    ];
    final offline = <AdbDeviceLine>[
      for (final line in adbLines)
        if (line.state == 'offline') line,
    ];
    final readyCount = adbLines.where((line) => line.state == 'device').length;

    final findings = <AndroidFinding>[];
    if (adbPath == null) {
      findings.add(const AndroidFinding(kind: AndroidFindingKind.adbMissing));
    }
    if (adbPath != null && !serverOk) {
      findings.add(
        AndroidFinding(
          kind: switch (serverFailure) {
            AndroidServerFailure.remoteHostBlocked =>
              AndroidFindingKind.serverRemoteHostBlocked,
            AndroidServerFailure.versionMismatch =>
              AndroidFindingKind.serverVersionMismatch,
            AndroidServerFailure.notRunning ||
            AndroidServerFailure.unknown => AndroidFindingKind.serverNotRunning,
            AndroidServerFailure.none => AndroidFindingKind.serverNotRunning,
          },
          detail: serverSnippet,
        ),
      );
    }
    if (!usbEnumerationOk) {
      findings.add(
        const AndroidFinding(kind: AndroidFindingKind.usbEnumerationFailed),
      );
    }
    if (driverFinding != null) {
      findings.add(driverFinding);
    }
    if (unauthorized.isNotEmpty) {
      findings.add(
        AndroidFinding(
          kind: AndroidFindingKind.unauthorized,
          detail: unauthorized
              .map((line) => AdbDeviceLine.maskSerial(line.serial))
              .join(', '),
        ),
      );
    }
    if (offline.isNotEmpty) {
      findings.add(
        AndroidFinding(
          kind: AndroidFindingKind.offline,
          detail: offline
              .map((line) => AdbDeviceLine.maskSerial(line.serial))
              .join(', '),
        ),
      );
    }
    // Only blame USB debugging settings once the adb server is actually
    // running — a dead server makes every phone look "absent from adb".
    if (serverOk &&
        driverFinding == null &&
        usbCandidates.isNotEmpty &&
        readyCount == 0) {
      findings.add(
        AndroidFinding(
          kind: AndroidFindingKind.debuggingDisabled,
          detail: usbCandidates
              .map((group) {
                final serial = group.serial;
                return serial != null
                    ? AdbDeviceLine.maskSerial(serial)
                    : group.name ?? '';
              })
              .where((s) => s.isNotEmpty)
              .take(3)
              .join(', '),
          instanceId: usbCandidates.first.instanceId,
          instanceLabel: maskInstanceId(usbCandidates.first.instanceId ?? ''),
        ),
      );
    }

    final anyUsbAdbInterface =
        rawWindows.any((entry) => entry.isAdbLike) ||
        usbGroups.any((group) => group.hasAdbInterface);

    // Windows sees a healthy WinUSB ADB interface, the adb daemon itself is
    // reachable — yet `adb devices` is empty. On Windows this is typically a
    // WinUSB handle held by another service (VMware USB Arbitrator, Phone
    // Link, another ADB stack) or a stale USB port state after sleep/resume
    // (CreateFile fails with ERROR_ACCESS_DENIED until the interface is
    // reset with admin rights or physically replugged).
    String? silentAdbInstanceId;
    String silentAdbLabel = '';
    if (isWin) {
      for (final entry in rawWindows) {
        if (entry.isAdbLike && (entry.problemCode ?? 0) == 0) {
          silentAdbInstanceId = entry.deviceId;
          silentAdbLabel = maskInstanceId(entry.deviceId);
          break;
        }
      }
      silentAdbInstanceId ??= usbGroups
          .where((group) => group.hasAdbInterface)
          .map((group) => group.instanceId)
          .firstWhere((id) => id != null && id.isNotEmpty, orElse: () => null);
    }
    if (isWin &&
        serverOk &&
        adbLines.isEmpty &&
        driverFinding == null &&
        silentAdbInstanceId != null) {
      findings.add(
        AndroidFinding(
          kind: AndroidFindingKind.usbAdbInterfaceSilent,
          instanceId: silentAdbInstanceId,
          instanceLabel: silentAdbLabel,
          detail: '',
        ),
      );
    }
    final hasKnownAndroidUsb =
        usbCandidates.isNotEmpty ||
        usbGroups.any((group) => hintFor(group) == UsbHint.androidVendor);
    if (serverOk &&
        readyCount == 0 &&
        findings.isEmpty &&
        (!hasKnownAndroidUsb || !anyUsbAdbInterface) &&
        usbCandidates.isEmpty) {
      findings.add(const AndroidFinding(kind: AndroidFindingKind.noPhoneOnUsb));
    }

    final healthy =
        serverOk && readyCount > 0 && findings.isEmpty && driverFinding == null;
    if (healthy) {
      findings.add(const AndroidFinding(kind: AndroidFindingKind.healthy));
    }

    final restartable = <AndroidFinding>[
      for (final finding in findings)
        if (finding.instanceId != null &&
            finding.instanceId!.isNotEmpty &&
            (finding.kind == AndroidFindingKind.usbDriverProblem ||
                finding.kind == AndroidFindingKind.debuggingDisabled))
          finding,
    ];

    final report = AndroidDoctorReport(
      adbFound: adbPath != null,
      adbPath: adbPath,
      adbSource: _adb.resolvedFrom,
      adbVersion: adbVersionLine,
      serverOk: serverOk,
      serverFailure: serverFailure,
      serverErrorSnippet: serverSnippet,
      usbEnumerationOk: usbEnumerationOk,
      windowsDeviceCount: rawWindows.length,
      usbCandidateCount: usbCandidates.length,
      findings: List.unmodifiable(findings),
      healthy: healthy,
      readyCount: readyCount,
      adbCount: adbLines.length,
      adbSerials: [for (final line in adbLines) line.serial],
      hasRestartableUsbInterface: restartable.isNotEmpty,
    );
    _log(
      'ANDROID-DOCTOR inspect: adb=${report.adbSource ?? 'none'} '
      'serverOk=$serverOk failure=${serverFailure.name} '
      'adbDevices=${report.adbCount} ready=$readyCount '
      'usbCandidates=${usbCandidates.length} '
      'usbEnumOk=$usbEnumerationOk healthy=$healthy '
      'findings=${findings.map((f) => f.kind.name).join(',')}',
    );
    return report;
  }

  /// Smart repair chosen from the detected problems.
  Future<AndroidDoctorActionResult> autoFix({
    String? preferredInstanceId,
  }) async {
    _emit(0, 5, 'diagnose', AndroidDoctorStepStatus.running);
    final report = await inspect();
    _emit(0, 5, 'diagnose', AndroidDoctorStepStatus.done);
    final kinds = {for (final f in report.findings) f.kind};
    if (kinds.contains(AndroidFindingKind.serverRemoteHostBlocked) ||
        kinds.contains(AndroidFindingKind.serverNotRunning) ||
        kinds.contains(AndroidFindingKind.serverVersionMismatch) ||
        kinds.contains(AndroidFindingKind.offline)) {
      return repairServer(action: AndroidDoctorAction.autoFix);
    }
    if (kinds.contains(AndroidFindingKind.unauthorized)) {
      return reconnectDevices(action: AndroidDoctorAction.autoFix);
    }
    if (kinds.contains(AndroidFindingKind.usbDriverProblem) ||
        kinds.contains(AndroidFindingKind.usbAdbInterfaceSilent) ||
        kinds.contains(AndroidFindingKind.debuggingDisabled)) {
      final id = preferredInstanceId ?? _firstRestartableInstance(report);
      if (id != null) {
        return restartUsbInterface(id, action: AndroidDoctorAction.autoFix);
      }
    }
    // Nothing broken or only manual phone steps remain: reconnect once and
    // give back a fresh snapshot.
    return reconnectDevices(action: AndroidDoctorAction.autoFix);
  }

  /// Stops and starts the local adb daemon with a clean socket environment
  /// (never `ADB_SERVER_SOCKET=tcp:...` which causes «cannot start server on
  /// remote host»), waits for it to answer, then reconnects the detector.
  Future<AndroidDoctorActionResult> repairServer({
    AndroidDoctorAction action = AndroidDoctorAction.repairServer,
  }) async {
    const total = 5;
    final adb = await _adb.resolve();
    if (adb == null) {
      _log('ANDROID-DOCTOR repairServer: adb binary not found');
      _emit(
        1,
        total,
        'startServer',
        AndroidDoctorStepStatus.failed,
        'adb not found',
      );
      return AndroidDoctorActionResult(
        status: DoctorActionStatus.failed,
        action: action,
        report: await inspect(),
      );
    }
    _log('ANDROID-DOCTOR repairServer: kill-server + start-server');
    _emit(1, total, 'killServer', AndroidDoctorStepStatus.running);
    await _runner.run(adb, const ['kill-server']);
    _emit(1, total, 'killServer', AndroidDoctorStepStatus.done);
    await Future<void>.delayed(const Duration(milliseconds: 400));
    _emit(2, total, 'startServer', AndroidDoctorStepStatus.running);
    final startOut = await _longRunner.run(adb, const ['start-server']);
    _emit(
      2,
      total,
      'startServer',
      startOut != null
          ? AndroidDoctorStepStatus.done
          : AndroidDoctorStepStatus.failed,
    );

    _emit(3, total, 'waitDevices', AndroidDoctorStepStatus.running);
    var answered = false;
    for (var i = 0; i < 8; i++) {
      final check = await _runner.runDetailed(adb, const ['devices', '-l']);
      if (check != null && check.exitCode == 0) {
        answered = true;
        break;
      }
      await Future<void>.delayed(const Duration(milliseconds: 500));
    }
    _emit(
      3,
      total,
      'waitDevices',
      answered ? AndroidDoctorStepStatus.done : AndroidDoctorStepStatus.failed,
    );
    _emit(4, total, 'reconnectTrack', AndroidDoctorStepStatus.running);
    await detector?.reconnectAdb();
    _emit(4, total, 'reconnectTrack', AndroidDoctorStepStatus.done);
    _emit(5, total, 'verify', AndroidDoctorStepStatus.running);
    final after = await inspect();
    final ok = answered && after.serverOk;
    _emit(
      5,
      total,
      'verify',
      ok ? AndroidDoctorStepStatus.done : AndroidDoctorStepStatus.failed,
      'adb devices: ${after.adbCount}',
    );
    _log(
      'ANDROID-DOCTOR repairServer result ok=$ok serverOk=${after.serverOk}',
    );
    return AndroidDoctorActionResult(
      status: ok ? DoctorActionStatus.success : DoctorActionStatus.failed,
      action: action,
      report: after,
      detail: after.serverErrorSnippet,
    );
  }

  /// Runs `adb reconnect` so the phone re-evaluates this PC's RSA key and
  /// shows the «Allow USB debugging?» dialog again.
  Future<AndroidDoctorActionResult> reconnectDevices({
    AndroidDoctorAction action = AndroidDoctorAction.reconnect,
  }) async {
    const total = 4;
    _emit(1, total, 'startServer', AndroidDoctorStepStatus.running);
    final adb = await _adb.resolve();
    if (adb != null) {
      await _runner.run(adb, const ['start-server']);
    }
    _emit(1, total, 'startServer', AndroidDoctorStepStatus.done);
    _emit(2, total, 'sendReconnect', AndroidDoctorStepStatus.running);
    if (adb != null) {
      final res = await _runner.runDetailed(adb, const ['reconnect']);
      _log(
        'ANDROID-DOCTOR reconnect exit=${res?.exitCode} '
        'stderr=${_cleanErrorSnippet(res?.stderr ?? '')}',
      );
      _emit(
        2,
        total,
        'sendReconnect',
        res != null && res.exitCode == 0
            ? AndroidDoctorStepStatus.done
            : AndroidDoctorStepStatus.failed,
        _cleanErrorSnippet(res?.stderr ?? ''),
      );
    } else {
      _emit(
        2,
        total,
        'sendReconnect',
        AndroidDoctorStepStatus.failed,
        'adb missing',
      );
    }
    _emit(3, total, 'reconnectTrack', AndroidDoctorStepStatus.running);
    await detector?.reconnectAdb();
    _emit(3, total, 'reconnectTrack', AndroidDoctorStepStatus.done);
    await Future<void>.delayed(const Duration(seconds: 1));
    _emit(4, total, 'verify', AndroidDoctorStepStatus.running);
    final after = await inspect();
    final ok =
        after.serverOk &&
        !after.findings.any(
          (f) =>
              f.kind == AndroidFindingKind.unauthorized ||
              f.kind == AndroidFindingKind.offline,
        );
    _emit(
      4,
      total,
      'verify',
      ok ? AndroidDoctorStepStatus.done : AndroidDoctorStepStatus.failed,
      'adb devices: ${after.adbCount}',
    );
    return AndroidDoctorActionResult(
      status: ok ? DoctorActionStatus.success : DoctorActionStatus.failed,
      action: action,
      report: after,
    );
  }

  /// Restarts the Windows PnP ADB/USB interface via `pnputil /restart-device`.
  /// When unelevated access is denied, returns [DoctorActionStatus.needsAdmin]
  /// so the UI can offer the UAC-elevated button; with [elevated] = true it
  /// launches an elevated PowerShell (`Start-Process -Verb RunAs`) after the
  /// user explicitly taps the button.
  Future<AndroidDoctorActionResult> restartUsbInterface(
    String instanceId, {
    bool elevated = false,
    AndroidDoctorAction action = AndroidDoctorAction.restartUsb,
  }) async {
    if (!Platform.isWindows || instanceId.trim().isEmpty) {
      return AndroidDoctorActionResult(
        status: DoctorActionStatus.failed,
        action: action,
        report: await inspect(),
      );
    }
    _log(
      'ANDROID-DOCTOR restartUsb elevated=$elevated '
      'device=${maskInstanceId(instanceId)}',
    );
    const total = 4;
    _emit(1, total, 'restartUsb', AndroidDoctorStepStatus.running);
    var ok = false;
    var detailOut = '';
    if (!elevated) {
      final res = await _longRunner.runDetailed('pnputil.exe', [
        '/restart-device',
        instanceId,
      ]);
      final output = '${res?.stderr ?? ''} ${res?.stdout ?? ''}';
      detailOut = _cleanErrorSnippet(output);
      ok = res != null && res.exitCode == 0 && !_pnputilReportedFailure(output);
      _log('ANDROID-DOCTOR pnputil direct exit=${res?.exitCode} ok=$ok');
      if (!ok) {
        _emit(
          1,
          total,
          'restartUsb',
          AndroidDoctorStepStatus.failed,
          detailOut,
        );
        final after = await inspect();
        // Unprivileged PnP restart normally fails with access denied: offer
        // the one-click UAC-elevated retry instead of a dead end.
        return AndroidDoctorActionResult(
          status: DoctorActionStatus.needsAdmin,
          action: action,
          report: after,
          detail: detailOut,
        );
      }
    } else {
      final escaped = instanceId.replaceAll("'", "''");
      final marker = File(
        '${Directory.systemTemp.path}${Platform.pathSeparator}'
        'diag-pnputil-${DateTime.now().microsecondsSinceEpoch}.txt',
      );
      final markerPath = marker.path.replaceAll("'", "''");
      try {
        final command =
            "try { \$p = Start-Process -FilePath 'pnputil.exe' "
            "-ArgumentList @('/restart-device','$escaped') "
            "-Verb RunAs -PassThru -Wait -WindowStyle Hidden; "
            "Set-Content -Path '$markerPath' -Value \$p.ExitCode -Encoding ASCII "
            "} catch { Set-Content -Path '$markerPath' -Value 'cancelled' -Encoding ASCII }";
        await _longRunner.runDetailed('powershell.exe', [
          '-NoProfile',
          '-ExecutionPolicy',
          'Bypass',
          '-Command',
          command,
        ]);
        final code = marker.existsSync()
            ? marker.readAsStringSync().trim()
            : '';
        ok = code == '0';
        _log('ANDROID-DOCTOR pnputil elevated marker=$code');
      } finally {
        if (marker.existsSync()) {
          try {
            marker.deleteSync();
          } on Object {
            // best-effort cleanup
          }
        }
      }
    }
    _emit(1, total, 'restartUsb', AndroidDoctorStepStatus.done);
    _emit(2, total, 'waitUsb', AndroidDoctorStepStatus.running);
    // Give Windows PnP and adb a few seconds to re-enumerate the interface.
    await Future<void>.delayed(const Duration(seconds: 3));
    _emit(2, total, 'waitUsb', AndroidDoctorStepStatus.done);
    _emit(3, total, 'reconnectTrack', AndroidDoctorStepStatus.running);
    await detector?.reconnectAdb();
    _emit(3, total, 'reconnectTrack', AndroidDoctorStepStatus.done);
    await Future<void>.delayed(const Duration(seconds: 2));
    _emit(4, total, 'verify', AndroidDoctorStepStatus.running);
    final after = await inspect();
    _emit(
      4,
      total,
      'verify',
      ok ? AndroidDoctorStepStatus.done : AndroidDoctorStepStatus.failed,
      'adb devices: ${after.adbCount}',
    );
    return AndroidDoctorActionResult(
      status: ok ? DoctorActionStatus.success : DoctorActionStatus.failed,
      action: action,
      report: after,
      detail: detailOut.isNotEmpty ? detailOut : after.serverErrorSnippet,
    );
  }

  static bool _pnputilReportedFailure(String output) {
    final lower = output.toLowerCase();
    return lower.contains('failed to restart') ||
        lower.contains('access is denied') ||
        lower.contains('отказано в доступе') ||
        lower.contains('не удалось перезапустить');
  }

  /// Opens Windows Device Manager (`devmgmt.msc`) for manual driver review.
  Future<bool> openDeviceManager() async {
    if (!Platform.isWindows) return false;
    try {
      await Process.start('mmc.exe', const [
        'devmgmt.msc',
      ], mode: ProcessStartMode.detached);
      _log('ANDROID-DOCTOR opened Device Manager');
      return true;
    } on Object catch (error) {
      _log('ANDROID-DOCTOR failed to open Device Manager: $error');
      return false;
    }
  }

  String? _firstRestartableInstance(AndroidDoctorReport report) {
    for (final finding in report.findings) {
      if (finding.instanceId != null && finding.instanceId!.isNotEmpty) {
        return finding.instanceId;
      }
    }
    return null;
  }

  static String _cleanErrorSnippet(String raw) {
    final oneLine = raw.replaceAll(RegExp(r'\s+'), ' ').trim();
    if (oneLine.isEmpty) return '';
    return oneLine.length <= 240 ? oneLine : '${oneLine.substring(0, 240)}…';
  }

  /// Masks the serial segment of a Windows PnP DeviceID so DeviceID strings
  /// in findings and copied reports never expose the full serial.
  static String maskInstanceId(String id) {
    if (id.isEmpty) return '';
    final parts = id.split('\\');
    if (parts.length < 3) return id;
    final last = parts.last;
    if (last.contains('&')) {
      return '${parts.sublist(0, parts.length - 1).join('\\')}\\…';
    }
    final masked = last.length <= 8
        ? '••••'
        : '${last.substring(0, 4)}••••${last.substring(last.length - 4)}';
    return '${parts.sublist(0, parts.length - 1).join('\\')}\\$masked';
  }
}

extension _FirstOrNull<T> on List<T> {
  T? get firstOrNull => isEmpty ? null : first;
}

/// Renders a masked plain-text report for clipboard/support sharing.
String buildAndroidDoctorReportText(
  AndroidDoctorReport report, {
  String Function(String label, String value)? formatter,
}) {
  String line(String label, String value) =>
      formatter != null ? formatter(label, value) : '$label: $value';
  final buffer = StringBuffer()
    ..writeln('=== Android connection doctor ===')
    ..writeln(line('adb path', report.adbPath ?? '—'))
    ..writeln(line('adb source', report.adbSource ?? '—'))
    ..writeln(line('adb version', report.adbVersion ?? '—'))
    ..writeln(line('adb server ok', report.serverOk.toString()))
    ..writeln(line('server failure', report.serverFailure.name));
  if (report.serverErrorSnippet.isNotEmpty) {
    var snippet = report.serverErrorSnippet;
    for (final serial in report.adbSerials) {
      if (serial.isNotEmpty) {
        snippet = snippet.replaceAll(serial, AdbDeviceLine.maskSerial(serial));
      }
    }
    buffer.writeln(line('server stderr', snippet));
  }
  buffer
    ..writeln(line('USB enumeration ok', report.usbEnumerationOk.toString()))
    ..writeln(line('Windows USB entries', '${report.windowsDeviceCount}'))
    ..writeln(
      line('adb devices', '${report.adbCount} (ready: ${report.readyCount})'),
    )
    ..writeln('findings:');
  for (final finding in report.findings) {
    final extra = [
      if (finding.problemCode != null) 'code=${finding.problemCode}',
      if (finding.instanceLabel != null && finding.instanceLabel!.isNotEmpty)
        finding.instanceLabel!,
      if (finding.detail.isNotEmpty)
        () {
          var d = finding.detail;
          for (final serial in report.adbSerials) {
            if (serial.isNotEmpty) {
              d = d.replaceAll(serial, AdbDeviceLine.maskSerial(serial));
            }
          }
          return d;
        }(),
    ].join(' · ');
    buffer.writeln(
      '  - ${finding.kind.name}${extra.isEmpty ? '' : ' ($extra)'}',
    );
  }
  return buffer.toString();
}
