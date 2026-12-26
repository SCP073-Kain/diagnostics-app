import '../../models/device.dart';
import '../../models/gpu_load.dart';
import 'adb_binary.dart';
import 'gpu_provider.dart';
import 'device_log.dart';
import 'device_provider.dart';
import 'process_runner.dart';

/// Desktop Android provider: reads device statistics over adb shell
/// (`getprop`, `dumpsys battery`, `/proc/meminfo`, `df -h`, `dumpsys wifi`,
/// `/proc/uptime`). Parsers are static and vendor-tolerant — ROMs differ in
/// ordering, extra lines and localized suffixes; a refused field degrades to
/// null («недоступно»), never to zero and never to an exception.
class AndroidDeviceProvider implements DeviceProvider {
  AndroidDeviceProvider({
    ProcessRunner? runner,
    AdbBinaryResolver? adb,
    AndroidGpuProvider? gpuProvider,
  }) : _runner =
           runner ??
           ProcessRunner(
             environment: AdbBinaryResolver.platformServerEnvironment,
           ),
       _adb = adb ?? AdbBinaryResolver(),
       _gpu =
           gpuProvider ?? (runner == null ? AndroidGpuProvider.shared : null);

  /// Result of one adb shell source: stdout when the command succeeded,
  /// otherwise the structured failure reason (never both meaningful).
  /// Null stdout + null failure = exit 0 with empty output (not supported).

  final ProcessRunner _runner;
  final AdbBinaryResolver _adb;
  final AndroidGpuProvider? _gpu;

  @override
  Future<DeviceStats?> stats(DeviceIdentity device) async {
    // Never spawn adb shell or APK-probe processes for unconfirmed USB-only
    // candidates or non-ready states — a synthetic USB id is not a phone
    // serial and only floods device.log with `offline`/10061 failures.
    if (device.platform == DetectedPlatform.android) {
      if (device.issue == DeviceIssue.androidUnauthorized ||
          device.state == 'unauthorized' ||
          device.state == 'authorizing') {
        return _allSources(StatsUnavailableReason.notAuthorized);
      }
      if (device.state == 'offline') {
        return _allSources(StatsUnavailableReason.offline);
      }
      if (device.issue == DeviceIssue.toolsMissing) {
        return _allSources(StatsUnavailableReason.adbNotFound);
      }
      if (device.issue != null) {
        return _allSources(StatsUnavailableReason.notAuthorized);
      }
    }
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
          'sysfs': StatsUnavailableReason.adbNotFound,
          'healthd': StatsUnavailableReason.adbNotFound,
        },
      );
    }
    final serial = device.id;
    // GPU chain runs concurrently with the base shell batch; its own
    // single-flight + >=1.5 s gate prevents parallel Perfetto runs.
    final gpuFuture = _gpu?.read(serial);

    // All base commands in parallel: a hung source times out on its own
    // deadline instead of stretching the whole snapshot (N x 5 s serially).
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
      // One roundtrip for everything sysfs-based: the battery supply dir is
      // vendor-dependent (battery / bms), so the command probes both and
      // tags every line with its directory.
      _shell(
        adb,
        serial,
        'echo ---PSU---; ls /sys/class/power_supply/ 2>/dev/null; '
        'echo ---FILES---; '
        'for d in battery bms; do '
        'for f in cycle_count charge_full charge_full_design capacity temp '
        'voltage_now current_now status health; do '
        '[ -r /sys/class/power_supply/\$d/\$f ] && '
        'echo "\$d/\$f=\$(cat /sys/class/power_supply/\$d/\$f 2>/dev/null '
        '| head -n 1)"; done; done; '
        'echo ---WIFI---; cat /sys/class/net/wlan0/address 2>/dev/null; '
        'echo ---BT---; cat /sys/class/bluetooth/hci0/address 2>/dev/null',
      ),
    ]);
    final props = AndroidParsers.parseGetprop(results[0].stdout);
    final battery = AndroidParsers.parseBattery(results[1].stdout);
    final mem = AndroidParsers.parseMeminfo(results[2].stdout);
    final storage = AndroidParsers.parseDf(results[3].stdout);
    final wifi = AndroidParsers.parseWifi(results[4].stdout);
    final uptime = AndroidParsers.parseUptime(results[5].stdout);
    final sysfs = AndroidParsers.parseSysfs(results[6].stdout);
    GpuLoadReading? gpuReading;
    try {
      gpuReading = await gpuFuture;
    } on Object {
      gpuReading = null;
    }

    // Xiaomi only, and only when dumpsys+sysfs did not expose the cycles:
    // the MIUI healthd daemon logs battery counters (`cc=/fc=/t=`) that no
    // other source reports. logcat -d is read-only and bounded.
    var healthd = const HealthdInfo();
    final isXiaomi =
        props.manufacturer?.toLowerCase().contains('xiaomi') == true ||
        props.manufacturer?.toLowerCase().contains('redmi') == true ||
        props.manufacturer?.toLowerCase().contains('poco') == true;
    if (isXiaomi && battery.cycles == null && sysfs.cycles == null) {
      healthd = AndroidParsers.parseHealthd(
        (await _shell(adb, serial, 'logcat -d -s healthd | tail -n 20')).stdout,
      );
    }

    final effectiveCycles = battery.cycles ?? sysfs.cycles ?? healthd.cycles;
    final effectiveTemp = battery.temperatureC ?? sysfs.temperatureC;
    // Wear comes only from two MEASURED capacities; a reference passport
    // value never produces a wear number (plan decision 3).
    final wear = DeviceStats.wearPercent(
      sysfs.chargeFullMah,
      sysfs.chargeFullDesignMah,
    );
    // Android 10+ privacy: the system deliberately hides wireless
    // identifiers from third-party apps — «ограничено Android 10+», not an
    // error. SDK 29 is the cutoff (WiFi MAC placeholder era).
    final sdkInt = int.tryParse(props.sdk ?? '') ?? 0;
    final privacyRestricted = sdkInt >= 29;
    final restrictedKeys = <String, String?>{
      'imei': props.imei,
      'meid': props.meid,
      'wifiMac': sysfs.wifiMac ?? props.wifiMac,
      'bluetoothMac': sysfs.bluetoothMac,
    };
    final unavailableExtra = <String, StatsUnavailableReason>{
      for (final entry in restrictedKeys.entries)
        if (entry.value == null && privacyRestricted)
          entry.key: StatsUnavailableReason.restricted,
    };

    final provenance = <String, FieldProvenance>{
      if (battery.voltageMv != null && sysfs.voltageMv == null)
        'batteryVoltageMv': const FieldProvenance(
          'dumpsys battery (лимит зарядки)',
        ),
      if (sysfs.voltageMv != null)
        'batteryVoltageMv': const FieldProvenance('sysfs voltage_now'),
      if (battery.currentMa != null && sysfs.currentMa == null)
        'batteryCurrentMa': const FieldProvenance(
          'dumpsys battery (лимит зарядки)',
        ),
      if (sysfs.currentMa != null)
        'batteryCurrentMa': const FieldProvenance('sysfs current_now'),
      if (sysfs.cycles != null)
        'batteryCycles': const FieldProvenance('sysfs cycle_count')
      else if (healthd.cycles != null)
        'batteryCycles': const FieldProvenance('healthd (logcat, MIUI)'),
      if (sysfs.chargeFullMah != null)
        'batteryFullChargeCapacityMah': const FieldProvenance(
          'sysfs charge_full',
        ),
      if (sysfs.chargeFullDesignMah != null)
        'batteryDesignCapacityMah': const FieldProvenance(
          'sysfs charge_full_design',
        ),
      if (effectiveTemp != null && battery.temperatureC == null)
        'batteryTemperatureC': const FieldProvenance('sysfs temp'),
      if (props.imei != null) 'imei': const FieldProvenance('getprop'),
      if (props.wifiMac != null || sysfs.wifiMac != null)
        'wifiMac': const FieldProvenance('sysfs wlan0/address'),
      if (sysfs.bluetoothMac != null)
        'bluetoothMac': const FieldProvenance('sysfs hci0/address'),
      if (props.serial != null)
        'deviceSerial': const FieldProvenance('getprop ro.serialno'),
    };

    return DeviceStats(
      unavailable: {
        ...unavailableExtra,
        ..._reasons(results, [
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
          // sysfs is optional on locked-down ROMs: it only feeds the extended
          // battery fields, so a silent empty result is «not supported» rather
          // than a device failure. The markers make an empty parse explicit.
          sysfs.sawMarkers,
          // healthd runs only for Xiaomi devices that need it.
          !isXiaomi || healthd.cycles != null,
        ]),
      },
      manufacturer: props.manufacturer,
      model: props.model,
      osVersion: props.release,
      osSdk: props.sdk,
      batteryLevel: battery.level,
      batteryHealth: battery.health,
      batteryTemperatureC: effectiveTemp,
      batteryCycles: effectiveCycles,
      batteryCapacityMah: battery.capacityMah,
      charging: battery.charging,
      chargeStatus: battery.status,
      batteryVoltageMv: battery.voltageMv ?? sysfs.voltageMv,
      batteryCurrentMa: battery.currentMa ?? sysfs.currentMa,
      batteryDesignCapacityMah: sysfs.chargeFullDesignMah,
      batteryFullChargeCapacityMah: sysfs.chargeFullMah,
      batteryWearPercent: wear,
      imei: props.imei,
      wifiMac: sysfs.wifiMac ?? props.wifiMac,
      bluetoothMac: sysfs.bluetoothMac,
      deviceSerial: props.serial ?? device.id,
      ramTotalKb: mem.totalKb,
      ramAvailableKb: mem.availableKb,
      storageTotalBytes: storage.totalBytes,
      storageFreeBytes: storage.freeBytes,
      wifiEnabled: wifi.enabled,
      wifiSsid: wifi.ssid,
      wifiIp: wifi.ip,
      uptimeSeconds: uptime,
      gpuReading: gpuReading,
      capabilities: device.mode == DeviceMode.normal
          ? const ['info', 'stats', 'logs']
          : const [],
      provenance: provenance,
    );
  }

  /// The same reason for all sources (device-level refusals).
  DeviceStats _allSources(StatsUnavailableReason reason) =>
      DeviceStats(unavailable: {for (final key in _sourceKeys) key: reason});

  static const List<String> _sourceKeys = [
    'getprop',
    'battery',
    'meminfo',
    'storage',
    'wifi',
    'uptime',
    'sysfs',
    'healthd',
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
  const GetpropInfo({
    this.manufacturer,
    this.model,
    this.release,
    this.sdk,
    this.serial,
    this.wifiMac,
    this.imei,
    this.meid,
  });

  final String? manufacturer;
  final String? model;
  final String? release;
  final String? sdk;
  final String? serial;
  final String? wifiMac;
  final String? imei;

  /// CDMA counterpart; most GSM devices never report it.
  final String? meid;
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
    this.voltageMv,
    this.currentMa,
  });

  final int? level;
  final String? health;
  final double? temperatureC;
  final int? cycles;
  final int? capacityMah;
  final bool? charging;
  final String? status;

  /// dumpsys fallback for the sysfs values (mV, normalised).
  final int? voltageMv;
  final int? currentMa;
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

/// sysfs battery probe (`/sys/class/power_supply/<supply>/…`), the fields
/// the kernel power-supply ABI defines. Units are normalised here: µV→mV,
/// µA→mA, µAh→mAh, 0.1 °C→°C.
class SysfsBatteryInfo {
  const SysfsBatteryInfo({
    this.sawMarkers = false,
    this.cycles,
    this.chargeFullMah,
    this.chargeFullDesignMah,
    this.temperatureC,
    this.voltageMv,
    this.currentMa,
    this.status,
    this.health,
    this.wifiMac,
    this.bluetoothMac,
  });

  /// True when the probe ran and printed its section markers (distinguishes
  /// «ROM ответил пусто» from «команда не выполнилась»).
  final bool sawMarkers;
  final int? cycles;
  final int? chargeFullMah;
  final int? chargeFullDesignMah;
  final double? temperatureC;
  final int? voltageMv;
  final int? currentMa;
  final String? status;
  final String? health;
  final String? wifiMac;
  final String? bluetoothMac;
}

/// MIUI healthd counters (`cc/fc/t`), see [AndroidParsers.parseHealthd].
class HealthdInfo {
  const HealthdInfo({
    this.cycles,
    this.fullChargeCapacityMah,
    this.temperatureC,
  });

  final int? cycles;
  final int? fullChargeCapacityMah;
  final double? temperatureC;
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
      model: pick(const ['ro.product.model']),
      release: pick(const ['ro.build.version.release']),
      sdk: pick(const ['ro.build.version.sdk']),
      serial: pick(const ['ro.serialno', 'ro.boot.serialno']),
      // A 02:00:00… value is Android's privacy placeholder (the real MAC is
      // readable from /sys/class/net/wlan0/address instead) — treat as
      // missing, never as a value.
      wifiMac: _macOrPlaceholder(
        pick(const ['ro.wifi.mac_address', 'ro.boot.wifimacaddr']),
      ),
      imei: pick(const [
        'ro.ril.oem.imei',
        'ro.boot.imei',
        'persist.vendor.radio.imei',
      ]),
      meid: pick(const ['ro.ril.oem.meid', 'ro.boot.meid']),
    );
  }

  /// A MAC-like `aa:bb:…` value, or null for placeholders/empties.
  static String? _macOrPlaceholder(String? value) {
    if (value == null) return null;
    final match = RegExp(r'^[0-9a-fA-F]{2}(:[0-9a-fA-F]{2}){5}$')
        .firstMatch(value.trim());
    if (match == null) return null;
    final mac = value.trim().toLowerCase();
    // The all-zero and the 02-locally-administered privacy placeholders.
    if (mac == '00:00:00:00:00:00' || mac == '02:00:00:00:00:00') return null;
    return mac;
  }

  /// The `---PSU--- / ---FILES--- / ---WIFI--- / ---BT---` dump of the
  /// sysfs battery probe (one adb shell roundtrip).
  static SysfsBatteryInfo parseSysfs(String? stdout) {
    if (stdout == null) return const SysfsBatteryInfo();
    final info = <String, String>{};
    String? wifiMac;
    String? bluetoothMac;
    var sawMarkers = false;
    String section = '';
    for (final line in stdout.split('\n')) {
      final trimmed = line.trim();
      if (trimmed == '---PSU---' ||
          trimmed == '---FILES---' ||
          trimmed == '---WIFI---' ||
          trimmed == '---BT---') {
        section = trimmed;
        sawMarkers = true;
        continue;
      }
      if (trimmed.isEmpty) continue;
      switch (section) {
        case '---PSU---':
          // The supply directory list is not parsed further: the FILES probe
          // already covers battery and bms.
          break;
        case '---FILES---':
          final eq = trimmed.indexOf('=');
          if (eq <= 0) continue;
          info[trimmed.substring(0, eq)] = trimmed.substring(eq + 1).trim();
        case '---WIFI---':
          wifiMac ??= _macOrPlaceholder(trimmed);
        case '---BT---':
          bluetoothMac ??= _macOrPlaceholder(trimmed);
      }
    }
    // battery beats bms: prefer the canonical supply, fall back to Xiaomi's
    // fuel-gauge node.
    String? valueOf(String field) =>
        info['battery/$field'] ?? info['bms/$field'];
    int? intOf(String field) {
      final raw = valueOf(field);
      return raw == null ? null : int.tryParse(raw.trim());
    }

    final temp = intOf('temp'); // tenths of °C per the kernel ABI
    final voltage = intOf('voltage_now'); // µV
    final current = intOf('current_now'); // µA (signed: + charging)
    final full = intOf('charge_full'); // µAh
    final design = intOf('charge_full_design'); // µAh
    return SysfsBatteryInfo(
      sawMarkers: sawMarkers,
      cycles: intOf('cycle_count'),
      chargeFullMah: full == null || full <= 0 ? null : full ~/ 1000,
      chargeFullDesignMah: design == null || design <= 0
          ? null
          : design ~/ 1000,
      temperatureC: temp == null ? null : temp / 10,
      voltageMv: voltage == null || voltage <= 0 ? null : voltage ~/ 1000,
      currentMa: current == null ? null : current ~/ 1000,
      status: _nonEmpty(valueOf('status')),
      health: _nonEmpty(valueOf('health')),
      wifiMac: wifiMac,
      bluetoothMac: bluetoothMac,
    );
  }

  static String? _nonEmpty(String? value) =>
      value == null || value.isEmpty ? null : value;

  /// MIUI `healthd` logcat lines: `healthd: battery cc=55 fc=64 t=28.5`.
  ///
  /// Vendor-documented semantics: cc — cycle count, fc — full-charge
  /// capacity, t — temperature. fc is treated as mAh only when the value is
  /// in the mAh range (>= 1000); a percent-scale fc is ignored rather than
  /// mislabelled. TODO(maintainer): verify on a live Xiaomi device — the
  /// fields are vendor-specific and were not verifiable during the stage.
  static HealthdInfo parseHealthd(String? stdout) {
    if (stdout == null) return const HealthdInfo();
    int? cycles;
    int? fullChargeMah;
    double? temperatureC;
    for (final match in RegExp(
      r'cc=(\d+)\s+fc=(\d+)\s+t=([\d.]+)',
    ).allMatches(stdout)) {
      cycles ??= int.tryParse(match.group(1)!);
      final fc = int.tryParse(match.group(2)!);
      if (fc != null && fc >= 1000) fullChargeMah ??= fc;
      final t = double.tryParse(match.group(3)!);
      if (t != null && t > 0 && t < 90) temperatureC ??= t;
    }
    return HealthdInfo(
      cycles: cycles,
      fullChargeCapacityMah: fullChargeMah,
      temperatureC: temperatureC,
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
    // Live voltage/current fallbacks: some ROMs expose plain `voltage` /
    // `current` keys, others only the charging LIMITS (`Max charging
    // voltage/current`). Raw values above 100000 are µV/µA → normalised to
    // mV/mA; anything else stays untouched. Limits are marked as such by the
    // caller (provenance «dumpsys battery», полю «Текущий» они не равны).
    int? normalised(String key) {
      final raw = num(key);
      if (raw == null || raw <= 0) return null;
      return raw > 100000 ? raw ~/ 1000 : raw;
    }

    return BatteryInfo(
      level: level == null ? null : (level * 100 ~/ scale).clamp(0, 100),
      health: _healthName(healthIndex),
      temperatureC: temperature == null ? null : temperature / 10,
      cycles: num('cycle count') ?? num('cycles'),
      capacityMah: chargeCounter == null ? null : chargeCounter ~/ 1000,
      charging: charging,
      status: _statusName(statusIndex),
      voltageMv: normalised('voltage') ?? normalised('max charging voltage'),
      currentMa: normalised('current') ?? normalised('max charging current'),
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
