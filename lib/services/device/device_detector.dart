import 'dart:async';

import 'package:flutter/foundation.dart';

import '../../models/device.dart';
import 'adb_binary.dart';
import 'adb_source.dart';
import 'binary_lookup.dart';
import 'ios_provider.dart';
import 'irecovery_source.dart';
import 'process_runner.dart';
import 'usb_enumerator.dart';
import 'usb_ids.dart';
import 'usbmuxd_source.dart';

/// Detects attached Android/iPhone devices and exposes the unified
/// [DeviceIdentity] list to the UI.
///
/// Channels, by priority:
/// 1. **Event streams** (no polling): `adb track-devices` (Android states)
///    and usbmuxd `Listen` (normal-mode iOS). Both push on change.
/// 2. **Fallback poll** (spec: timer only as a fallback — recovery/DFU
///    devices have no event source without libusb): a 4 s cycle runs the OS
///    USB enumeration, `irecovery -q` and the trust probe, but only while
///    [start]ed; the device screen stops the detector when hidden.
///
/// Cross-matching rules (see the stage C notes): «не Apple» не значит
/// «Android»; Apple VID accessories are never shown as iPhones — a phone
/// needs usbmuxd confirmation, a recovery/DFU PID or an irecovery answer.
class DeviceDetector extends ChangeNotifier {
  DeviceDetector({
    ProcessRunner? runner,
    this.pollInterval = const Duration(seconds: 4),
    @visibleForTesting String? irecoveryPath,
  }) : _runner =
           runner ??
           const ProcessRunner(
             environment: AdbBinaryResolver.serverEnvironment,
           ),
       // Tests inject a concrete path and skip the lookup entirely;
       // production resolves through [BinaryLookup] once per session.
       _irecovery = irecoveryPath,
       _irecoveryResolved = irecoveryPath != null;

  final ProcessRunner _runner;
  final AdbBinaryResolver _adbResolver = AdbBinaryResolver();

  /// Resolved irecovery path; the sentinel `_irecoveryResolved` marks a
  /// finished (possibly negative) resolution so tools are not re-probed
  /// every 4 s poll — they do not appear mid-session.
  String? _irecovery;
  bool _irecoveryResolved = false;
  final Duration pollInterval;

  final List<DeviceIdentity> devices = [];
  bool _adbAvailable = true;
  bool _running = false;
  bool _polling = false;

  Timer? _pollTimer;
  AdbTrackDevicesClient? _adbClient;
  UsbmuxdSource? _usbmuxd;

  /// Per-poll snapshot state.
  final Map<String, UsbmuxdAttachment> _attached = {};
  final Map<String, bool> _trustVerdicts = {};

  /// Pairing/trust probe over lockdown (`ideviceinfo` exit code); tests
  /// inject a deterministic probe. Missing binary → unknown → no verdict.
  Future<bool?> Function(String udid)? _trustProbe = (udid) async {
    final verdict = await IosDeviceProvider().trust(udid);
    return switch (verdict) {
      TrustVerdict.trusted => true,
      TrustVerdict.untrusted => false,
      TrustVerdict.unknown => null,
    };
  };

  @visibleForTesting
  void setTrustProbe(Future<bool?> Function(String udid)? probe) =>
      _trustProbe = probe;

  /// Test hook: forces a fresh irecovery resolution on the next poll.
  @visibleForTesting
  void resetIrecoveryResolution() => _irecoveryResolved = false;

  /// Resolves irecovery once per session (bundle first, then PATH).
  Future<String?> _resolveIrecovery() async {
    if (_irecoveryResolved) return _irecovery;
    _irecoveryResolved = true;
    _irecovery = await BinaryLookup.resolve(
      'irecovery',
      probeArguments: const ['-q'],
      runner: _runner,
    );
    return _irecovery;
  }

  Future<void> _probeTrust(String serial) async {
    final probe = _trustProbe;
    if (probe == null) return;
    final verdict = await probe(serial);
    if (verdict == null) return;
    if (_trustVerdicts[serial] == verdict) return;
    _trustVerdicts[serial] = verdict;
    _rebuild();
  }

  List<UsbDeviceInfo> _usb = const [];
  IrecoveryInfo? _recovery;
  List<AdbDeviceLine> _adb = const [];

  /// Whether an adb binary answered at least once; drives the
  /// «установите platform-tools» notice.
  bool get adbAvailable => _adbAvailable;

  @visibleForTesting
  bool get isRunning => _running;

  /// Test hook: seeds the per-channel snapshots and reruns cross-matching
  /// (the emulated-USB-events scheme of the stage C checklist).
  @visibleForTesting
  void rebuildForTest({
    List<AdbDeviceLine> adb = const [],
    List<UsbDeviceInfo> usb = const [],
    Map<String, UsbmuxdAttachment> attached = const {},
    IrecoveryInfo? recovery,
    bool adbAvailable = true,
  }) {
    _adb = adb;
    _usb = usb;
    _attached
      ..clear()
      ..addAll(attached);
    _recovery = recovery;
    _adbAvailable = adbAvailable;
    _trustVerdicts.clear();
    _rebuild();
    // Match the real attach path: attached iPhones get a trust probe.
    for (final serial in attached.keys) {
      unawaited(_probeTrust(serial));
    }
  }

  // ── Lifecycle ────────────────────────────────────────────────────────────

  /// Starts the event streams and the fallback poll. Idempotent.
  Future<void> start() async {
    if (_running) return;
    _running = true;
    await _startAdb();
    await _startUsbmuxd();
    await _poll(); // First snapshot immediately; timer only continues it.
    _pollTimer = Timer.periodic(pollInterval, (_) => _poll());
  }

  /// Stops everything; the device screen calls this when hidden.
  Future<void> stop() async {
    if (!_running) return;
    _running = false;
    _pollTimer?.cancel();
    _pollTimer = null;
    await _adbClient?.dispose();
    _adbClient = null;
    await _usbmuxd?.dispose();
    _usbmuxd = null;
  }

  @override
  void dispose() {
    unawaited(stop());
    super.dispose();
  }

  // ── Channels ─────────────────────────────────────────────────────────────

  Future<void> _startAdb() async {
    // The track-devices socket needs no adb binary — the server on
    // 127.0.0.1:5037 answers regardless (and on macOS the sandboxed app can
    // only reach it over loopback; spawning outside binaries is restricted).
    // The resolver guards the *commands* (start-server, devices -l) only.
    final adb = await _adbResolver.resolve();
    late final AdbTrackDevicesClient client;
    client = AdbTrackDevicesClient(
      onDevices: (lines) {
        _adb = lines;
        _rebuild();
        // Model details arrive with `adb devices -l`; run it on changes.
        unawaited(_refreshAdbDetails());
      },
      onUnavailable: (error) {
        // Server not running or adb missing: try to wake the server once and
        // let the poll cycle retry the socket.
        _adbAvailable = false;
        if (adb == null) return;
        unawaited(
          _runner.run(adb, const ['start-server']).then((stdout) {
            if (stdout != null) _adbAvailable = true;
            unawaited(client.connect());
          }),
        );
      },
    );
    _adbClient = client;
    await client.connect();
  }

  Future<void> _refreshAdbDetails() async {
    final adb = await _adbResolver.resolve();
    if (adb == null) return;
    final stdout = await _runner.run(adb, const ['devices', '-l']);
    if (stdout == null) {
      _adbAvailable = false;
      _rebuild();
      return;
    }
    _adbAvailable = true;
    final detailed = AdbTrackDevicesClient.parseDevicesLong(stdout);
    // Prefer the detailed list (it carries model:) when it agrees on count.
    if (detailed.isNotEmpty || _adb.isEmpty) _adb = detailed;
    _rebuild();
  }

  Future<void> _startUsbmuxd() async {
    final source = UsbmuxdSource(
      onAttached: (device) {
        _attached[device.serial] = device;
        _rebuild();
        // Lockdown trust probe (async; verdict lands in a later rebuild).
        unawaited(_probeTrust(device.serial));
      },
      onDetached: (deviceId) {
        _attached.removeWhere((_, device) => device.deviceId == deviceId);
        _rebuild();
      },
      onUnavailable: (error) {
        // No usbmuxd (Linux without the service, Windows without Apple
        // support) — iPhone detection degrades to USB+irecovery.
        debugPrint('usbmuxd unavailable: $error');
      },
    );
    _usbmuxd = source;
    await source.start();
  }

  /// The fallback poll: OS USB enumeration + irecovery.
  Future<void> _poll() async {
    if (!_running || _polling) return;
    _polling = true;
    try {
      _usb = await UsbEnumerator(_runner).list();
      final irecovery = await _resolveIrecovery();
      final recoveryOutput = irecovery == null
          ? null
          : await _runner.run(irecovery, const ['-q']);
      _recovery = IrecoveryInfo.parse(recoveryOutput);
      _rebuild();
    } finally {
      _polling = false;
    }
  }

  // ── Cross-matching ───────────────────────────────────────────────────────

  void _rebuild() {
    final result = <DeviceIdentity>[];

    // Android: what adb sees first — authoritative states.
    final adbSerials = <String>{};
    for (final device in _adb) {
      adbSerials.add(device.serial);
      result.add(_androidFromAdb(device));
    }

    // Android candidates on USB that adb does not report: debugging off.
    for (final device in _usb) {
      final hint = hintFor(device);
      if (hint != UsbHint.androidVendor) continue;
      if (adbSerials.contains(device.serial ?? '')) continue;
      result.add(
        DeviceIdentity(
          id:
              device.serial ??
              'vid${device.vid.toRadixString(16)}:pid${device.pid.toRadixString(16)}',
          platform: DetectedPlatform.android,
          mode: DeviceMode.normal,
          connection: DeviceConnection.usb,
          issue: _adbAvailable
              ? DeviceIssue.androidDebuggingDisabled
              : DeviceIssue.toolsMissing,
          state: _adbAvailable ? null : 'adb missing',
          model: device.name,
        ),
      );
    }

    // iPhone in normal mode: usbmuxd is the confirmation.
    for (final attachment in _attached.values) {
      if (attachment.serial.isEmpty) continue;
      result.add(
        DeviceIdentity(
          id: attachment.serial,
          platform: DetectedPlatform.ios,
          mode: DeviceMode.normal,
          connection: attachment.usb
              ? DeviceConnection.usb
              : DeviceConnection.wifi,
          // The lockdown trust probe (ideviceinfo exit code) reports the
          // «Доверять» state; until it answers, no verdict is claimed.
          issue: _trustIssue(attachment.serial),
        ),
      );
    }

    // iPhone in Recovery/DFU: Apple PID from the USB list + irecovery answer.
    final appleModeDevices = _usb
        .where(
          (device) =>
              hintFor(device) == UsbHint.appleRecovery ||
              hintFor(device) == UsbHint.appleDfu,
        )
        .toList();
    if (appleModeDevices.isNotEmpty) {
      final info = _recovery;
      for (final device in appleModeDevices) {
        final isDfu = hintFor(device) == UsbHint.appleDfu;
        result.add(
          DeviceIdentity(
            id: device.serial ?? info?.ecid ?? 'ecid-unconfirmed',
            platform: DetectedPlatform.ios,
            mode: isDfu ? DeviceMode.dfu : DeviceMode.recovery,
            connection: DeviceConnection.usb,
            model: info?.model ?? device.name,
          ),
        );
      }
    }

    // Sort for stable cards: Android first, then by id.
    result.sort((a, b) {
      if (a.platform != b.platform) {
        return a.platform == DetectedPlatform.android ? -1 : 1;
      }
      return a.id.compareTo(b.id);
    });

    final changed = !listEquals(result, devices);
    devices
      ..clear()
      ..addAll(result);
    if (changed) notifyListeners();
  }

  /// The card hint for an attached iPhone: «Доверять» when the lockdown
  /// probe has confirmed the device is untrusted; null while unknown.
  DeviceIssue? _trustIssue(String serial) =>
      _trustVerdicts[serial] == false ? DeviceIssue.iosTrustRequired : null;

  DeviceIdentity _androidFromAdb(AdbDeviceLine device) {
    DeviceIssue? issue;
    switch (device.state) {
      case 'device':
        issue = null;
      case 'unauthorized':
        issue = DeviceIssue.androidUnauthorized;
      case 'offline':
        issue = null; // raw state is shown on the card
      default:
        if (device.state.startsWith('no permissions')) {
          issue = DeviceIssue.androidNoPermissions;
        }
    }
    return DeviceIdentity(
      id: device.serial,
      platform: DetectedPlatform.android,
      mode: DeviceMode.normal,
      connection: DeviceConnection.usb,
      issue: issue,
      state: device.state,
      model: device.model,
    );
  }
}
