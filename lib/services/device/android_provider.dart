import '../../models/device.dart';
import 'adb_binary.dart';
import 'device_log.dart';
import 'device_provider.dart';
import 'process_runner.dart';

/// Desktop Android provider: reads device statistics over adb shell
/// (`getprop`, `dumpsys battery`, `/proc/meminfo`, `df -h`, `dumpsys wifi`,
/// `/proc/uptime`). Parsers are static and vendor-tolerant — ROMs differ in
/// ordering, extra lines and localized suffixes; a refused field degrades to
/// null («недоступно»), never to zero and never to an exception.
class AndroidDeviceProvider implements DeviceProvider {
  AndroidDeviceProvider({ProcessRunner? runner, AdbBinaryResolver? adb})
    : _runner =
          runner ??
          const ProcessRunner(environment: AdbBinaryResolver.serverEnvironment),
      _adb = adb ?? AdbBinaryResolver();

  /// Result of one adb shell source: stdout when the command succeeded,
  /// otherwise the structured failure reason (never both meaningful).
  /// Null stdout + null failure = exit 0 with empty output (not supported).

  final ProcessRunner _runner;
  final AdbBinaryResolver _adb;

  @override
  Future<DeviceStats?> stats(DeviceIdentity device) async {
    final adb = await _adb.resolve();
    if (adb == null) {
      // adb is simply not here (sandbox + no SDK + no PATH): explain every
      // field instead of showing a mute «недоступно».
      DeviceLog.instance.record(
        const ProcessRunRecord(
          executable: 'adb',
          arguments: ['version'],
          outcome: ProcessOutcome.startFailed,
          durationMs: 0,
          error: 'adb not found: bundle, ANDROID_HOME and PATH all missed',
        ),
      );
      return const DeviceStats(
        unavailable: {
          'getprop': StatsUnavailableReason.adbNotFound,
          'battery': StatsUnavailableReason.adbNotFound,
          'meminfo': StatsUnavailableReason.adbNotFound,
          'storage': StatsUnavailableReason.adbNotFound,
          'wifi': StatsUnavailableReason.adbNotFound,
          'uptime': StatsUnavailableReason.adbNotFound,
        },
      );
    }
    if (device.issue == DeviceIssue.androidUnauthorized ||
        device.state == 'unauthorized') {
      return _allSources(StatsUnavailableReason.notAuthorized);
    }
    if (device.state == 'offline') {
      return _allSources(StatsUnavailableReason.offline);
    }
    final serial = device.id;

    // All six commands in parallel: a hung source times out on its own
    // deadline instead of stretching the whole snapshot (6 x 5 s serially).
    final results = await Future.wait([
      _shell(adb, serial, 'getprop'),
      _shell(adb, serial, 'dumpsys battery'),
      _shell(adb, serial, 'cat /proc/meminfo'),
      _shell(adb, serial, 'df -h'),
      _shell(
        adb,
        serial,
        "dumpsys wifi | grep -E 'mWifiInfo SSID|Wi-Fi is (enabled|disabled)'",
      ),
      _shell(adb, serial, 'cat /proc/uptime'),
    ]);
    final props = AndroidParsers.parseGetprop(results[0].stdout);
    final battery = AndroidParsers.parseBattery(results[1].stdout);
    final mem = AndroidParsers.parseMeminfo(results[2].stdout);
    final storage = AndroidParsers.parseDf(results[3].stdout);
    final wifi = AndroidParsers.parseWifi(results[4].stdout);
    final uptime = AndroidParsers.parseUptime(results[5].stdout);

    return DeviceStats(
      unavailable: _reasons(results, [
        props.manufacturer != null ||
            props.release != null ||
            props.sdk != null,
        battery.level != null ||
            battery.health != null ||
            battery.temperatureC != null ||
            battery.cycles != null ||
            battery.capacityMah != null ||
            battery.charging != null ||
            battery.status != null,
        mem.totalKb != null || mem.availableKb != null,
        storage.totalBytes != null || storage.freeBytes != null,
        wifi.enabled != null || wifi.ssid != null || wifi.ip != null,
        uptime != null,
      ]),
      manufacturer: props.manufacturer,
      osVersion: props.release,
      osSdk: props.sdk,
      batteryLevel: battery.level,
      batteryHealth: battery.health,
      batteryTemperatureC: battery.temperatureC,
      batteryCycles: battery.cycles,
      batteryCapacityMah: battery.capacityMah,
      charging: battery.charging,
      chargeStatus: battery.status,
      ramTotalKb: mem.totalKb,
      ramAvailableKb: mem.availableKb,
      storageTotalBytes: storage.totalBytes,
      storageFreeBytes: storage.freeBytes,
      wifiEnabled: wifi.enabled,
      wifiSsid: wifi.ssid,
      wifiIp: wifi.ip,
      uptimeSeconds: uptime,
      capabilities: device.mode == DeviceMode.normal
          ? const ['info', 'stats', 'logs']
          : const [],
    );
  }

  /// The same reason for all six sources (device-level refusals).
  DeviceStats _allSources(StatsUnavailableReason reason) =>
      DeviceStats(unavailable: {for (final key in _sourceKeys) key: reason});

  static const List<String> _sourceKeys = [
    'getprop',
    'battery',
    'meminfo',
    'storage',
    'wifi',
    'uptime',
  ];

  /// Per-source reason: timeout/startFailed/nonZeroExit from the record,
  /// notSupported when exit 0 yielded nothing the parser recognized.
  Map<String, StatsUnavailableReason> _reasons(
    List<_Source> results,
    List<bool> parsedSomething,
  ) {
    final reasons = <String, StatsUnavailableReason>{};
    for (var i = 0; i < results.length; i++) {
      final source = results[i];
      if (source.failure != null) {
        reasons[_sourceKeys[i]] = switch (source.failure!) {
          ProcessOutcome.timeout => StatsUnavailableReason.timeout,
          ProcessOutcome.startFailed => StatsUnavailableReason.shellUnavailable,
          _ => StatsUnavailableReason.commandFailed,
        };
        continue;
      }
      if (parsedSomething[i]) continue;
      reasons[_sourceKeys[i]] = StatsUnavailableReason.notSupported;
    }
    return reasons;
  }

  Future<_Source> _shell(String adb, String serial, String command) async {
    // `shell` is mandatory, and the command travels as ONE argument: adb
    // hands the whole string to the device shell, so pipes and quotes
    // (`dumpsys wifi | grep -E '…'`) survive. Splitting it on the host
    // turns every call into `adb <cmd>` ("unknown command getprop").
    final record = await _runner.runRecorded(adb, [
      '-s',
      serial,
      'shell',
      command,
    ]);
    DeviceLog.instance.record(record);
    return switch (record.outcome) {
      ProcessOutcome.ok => _Source(stdout: record.stdout ?? record.stdoutHead),
      ProcessOutcome.timeout => const _Source(failure: ProcessOutcome.timeout),
      ProcessOutcome.startFailed => const _Source(
        failure: ProcessOutcome.startFailed,
      ),
      ProcessOutcome.nonZeroExit => _Source(
        failure: ProcessOutcome.nonZeroExit,
        exitCode: record.exitCode,
      ),
    };
  }
}

/// One adb shell source's outcome (see [_shell]).
class _Source {
  const _Source({this.stdout, this.failure, this.exitCode});

  final String? stdout;
  final ProcessOutcome? failure;
  final int? exitCode;
}

/// Parse results for the individual sources, kept public for tests.
class GetpropInfo {
  const GetpropInfo({this.manufacturer, this.release, this.sdk});

  final String? manufacturer;
  final String? release;
  final String? sdk;
}

class BatteryInfo {
  const BatteryInfo({
    this.level,
    this.health,
    this.temperatureC,
    this.cycles,
    this.capacityMah,
    this.charging,
    this.status,
  });

  final int? level;
  final String? health;
  final double? temperatureC;
  final int? cycles;
  final int? capacityMah;
  final bool? charging;
  final String? status;
}

class MemInfo {
  const MemInfo({this.totalKb, this.availableKb});

  final int? totalKb;
  final int? availableKb;
}

class StorageInfo {
  const StorageInfo({this.totalBytes, this.freeBytes});

  final int? totalBytes;
  final int? freeBytes;
}

class WifiInfo {
  const WifiInfo({this.enabled, this.ssid, this.ip});

  final bool? enabled;
  final String? ssid;
  final String? ip;
}

abstract final class AndroidParsers {
  /// `getprop` lines: `[ro.product.model]: [Pixel 6 Pro]`.
  static GetpropInfo parseGetprop(String? stdout) {
    if (stdout == null) return const GetpropInfo();
    final values = <String, String>{};
    final pattern = RegExp(r'^\[(.+?)\]: \[(.*)\]$');
    for (final line in stdout.split('\n')) {
      final match = pattern.firstMatch(line.trim());
      if (match == null) continue;
      values[match.group(1)!] = match.group(2)!;
    }
    String? pick(List<String> keys) {
      for (final key in keys) {
        final value = values[key];
        if (value != null && value.isNotEmpty) return value;
      }
      return null;
    }

    return GetpropInfo(
      manufacturer: pick(const ['ro.product.manufacturer', 'ro.product.brand']),
      release: pick(const ['ro.build.version.release']),
      sdk: pick(const ['ro.build.version.sdk']),
    );
  }

  /// `dumpsys battery`: `key: value` lines; vendor ROMs add extra blocks —
  /// only the known keys are read, unknown lines never break the parse.
  static BatteryInfo parseBattery(String? stdout) {
    if (stdout == null) return const BatteryInfo();
    final values = <String, String>{};
    for (final line in stdout.split('\n')) {
      final trimmed = line.trim();
      final colon = trimmed.indexOf(':');
      if (colon <= 0) continue;
      values[trimmed.substring(0, colon).trim().toLowerCase()] = trimmed
          .substring(colon + 1)
          .trim();
    }
    int? num(String key) => int.tryParse(values[key] ?? '');
    bool powered(String key) => values[key]?.toLowerCase() == 'true';
    final statusIndex = num('status');
    final healthIndex = num('health');
    final temperature = num('temperature');
    final chargeCounter = num('charge counter');
    final level = num('level');
    final scale = num('scale') ?? 100;
    final charging =
        powered('ac powered') ||
        powered('usb powered') ||
        powered('wireless powered') ||
        statusIndex == 2;
    return BatteryInfo(
      level: level == null ? null : (level * 100 ~/ scale).clamp(0, 100),
      health: _healthName(healthIndex),
      temperatureC: temperature == null ? null : temperature / 10,
      cycles: num('cycle count') ?? num('cycles'),
      capacityMah: chargeCounter == null ? null : chargeCounter ~/ 1000,
      charging: charging,
      status: _statusName(statusIndex),
    );
  }

  static String? _healthName(int? index) => switch (index) {
    1 => 'unknown',
    2 => 'good',
    3 => 'overheat',
    4 => 'dead',
    5 => 'overvoltage',
    6 => 'failure',
    7 => 'cold',
    _ => null,
  };

  static String? _statusName(int? index) => switch (index) {
    1 => 'unknown',
    2 => 'charging',
    3 => 'discharging',
    4 => 'not charging',
    5 => 'full',
    _ => null,
  };

  /// `/proc/meminfo`: `MemTotal:  7724780 kB`.
  static MemInfo parseMeminfo(String? stdout) {
    if (stdout == null) return const MemInfo();
    int? valueOf(String key) {
      final match = RegExp(
        '^$key:\\s+(\\d+)\\s+kB',
        multiLine: true,
      ).firstMatch(stdout);
      return match == null ? null : int.parse(match.group(1)!);
    }

    return MemInfo(
      totalKb: valueOf('MemTotal'),
      availableKb: valueOf('MemAvailable') ?? valueOf('MemFree'),
    );
  }

  /// `df -h`: keeps the user-data rows (`/data`, `/storage/emulated`).
  /// Human units (`1.5G`, `240M`) are parsed into bytes; the largest
  /// matching mount wins (multi-device ROMs list several).
  static StorageInfo parseDf(String? stdout) {
    if (stdout == null) return const StorageInfo();
    int? total;
    int? free;
    for (final line in stdout.split('\n')) {
      final parts = line.trim().split(RegExp(r'\s+'));
      if (parts.length < 6) continue;
      final mount = parts[5];
      if (mount != '/data' && mount != '/storage/emulated') continue;
      final parsedTotal = _humanToBytes(parts[1]);
      final parsedFree = _humanToBytes(parts[3]);
      if (parsedTotal == null || parsedFree == null) continue;
      if (total == null || parsedTotal > total) {
        total = parsedTotal;
        free = parsedFree;
      }
    }
    return StorageInfo(totalBytes: total, freeBytes: free);
  }

  static int? _humanToBytes(String value) {
    final match = RegExp(r'^(\d+(?:\.\d+)?)([KMGT]?)$').firstMatch(value);
    if (match == null) return null;
    final number = double.parse(match.group(1)!);
    return switch (match.group(2)) {
      'T' => (number * 1024 * 1024 * 1024 * 1024).round(),
      'G' => (number * 1024 * 1024 * 1024).round(),
      'M' => (number * 1024 * 1024).round(),
      'K' => (number * 1024).round(),
      _ => number.round(),
    };
  }

  /// `dumpsys wifi` (filtered): enabled line + the mWifiInfo SSID line.
  static WifiInfo parseWifi(String? stdout) {
    if (stdout == null) return const WifiInfo();
    bool? enabled;
    String? ssid;
    String? ip;
    for (final line in stdout.split('\n')) {
      final trimmed = line.trim();
      if (trimmed.startsWith('Wi-Fi is ')) {
        enabled = trimmed.contains('enabled');
      }
      final ssidMatch = RegExp(r'mWifiInfo SSID: "([^"]*)"')
          .firstMatch(trimmed);
      if (ssidMatch != null) {
        final raw = ssidMatch.group(1)!;
        // <unknown ssid> is what Android reports for hidden/not-ssid states.
        ssid = raw.toLowerCase().startsWith('<') ? null : raw;
      }
      final ipMatch = RegExp(r'IP: /?(\d+\.\d+\.\d+\.\d+)').firstMatch(trimmed);
      if (ipMatch != null && ipMatch.group(1) != '0.0.0.0') {
        ip = ipMatch.group(1);
      }
    }
    return WifiInfo(enabled: enabled, ssid: ssid, ip: ip);
  }

  /// `/proc/uptime`: `19439.21 134650.37` — seconds (float).
  static int? parseUptime(String? stdout) {
    if (stdout == null) return null;
    final first = RegExp(r'^(\d+(?:\.\d+)?)').firstMatch(stdout.trim());
    if (first == null) return null;
    return double.parse(first.group(1)!).round();
  }
}
