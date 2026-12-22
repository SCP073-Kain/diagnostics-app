import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:phone_intake_flutter/models/device.dart';
import 'package:phone_intake_flutter/services/device/adb_binary.dart';
import 'package:phone_intake_flutter/services/device/android_provider.dart';
import 'package:phone_intake_flutter/services/device/process_runner.dart';

const _fixtures = 'test/device/fixtures';

String fixture(String name) => File('$_fixtures/$name').readAsStringSync();

void main() {
  group('AndroidParsers on the captured Honor fixture', () {
    final getprop = AndroidParsers.parseGetprop(fixture('getprop_honor.txt'));
    final battery = AndroidParsers.parseBattery(
      fixture('dumpsys_battery_honor.txt'),
    );
    final mem = AndroidParsers.parseMeminfo(fixture('meminfo_honor.txt'));
    final storage = AndroidParsers.parseDf(fixture('df_honor.txt'));
    final wifi = AndroidParsers.parseWifi(fixture('dumpsys_wifi_honor.txt'));
    final uptime = AndroidParsers.parseUptime(fixture('uptime_honor.txt'));

    test('getprop keys resolve across Honor/MagicOS naming', () {
      expect(getprop.manufacturer, isNotNull);
      expect(getprop.release, isNotNull);
      expect(getprop.sdk, isNotNull);
    });

    test('battery: level, health, temperature, charge counter', () {
      expect(battery.level, 80);
      expect(battery.health, 'good');
      expect(battery.temperatureC, 33.4);
      expect(battery.capacityMah, 5216); // charge counter µAh → mAh
      expect(battery.charging, isTrue); // USB powered
      expect(battery.status, 'discharging'); // status: 3
      // This ROM does not report cycle count — stays «недоступно».
      expect(battery.cycles, isNull);
    });

    test('meminfo: total and available kB', () {
      expect(mem.totalKb, 7724780);
      expect(mem.availableKb, 2510952);
    });

    test('df -h: user data mounts parsed into bytes', () {
      expect(storage.totalBytes, isNotNull);
      expect(storage.freeBytes, isNotNull);
      expect(storage.freeBytes! < storage.totalBytes!, isTrue);
    });

    test('wifi: enabled, SSID and IP from mWifiInfo', () {
      expect(wifi.enabled, isTrue);
      expect(wifi.ssid, 'Pedant');
      expect(wifi.ip, '192.168.1.89');
    });

    test('uptime seconds', () {
      expect(uptime, 19439);
    });
  });

  group('AndroidParsers vendor tolerance (synthetic variants)', () {
    test('Pixel-style battery dump', () {
      const pixel = '''
Current Battery Service state:
  AC powered: false
  USB powered: false
  status: 5
  health: 2
  present: true
  level: 97
  scale: 100
  Cycle count: 213
  Charge counter: 4321000
  temperature: 250
''';
      final battery = AndroidParsers.parseBattery(pixel);
      expect(battery.level, 97);
      expect(battery.charging, isFalse);
      expect(battery.status, 'full');
      expect(battery.cycles, 213);
      expect(battery.capacityMah, 4321);
      expect(battery.temperatureC, 25.0);
    });

    test('level is normalized against a non-100 scale', () {
      const scaled = 'level: 50\nscale: 200\nstatus: 2\n';
      expect(AndroidParsers.parseBattery(scaled).level, 25);
    });

    test('df without user-data mounts degrades to null', () {
      const fixture = '''
Filesystem        Size Used Avail Use% Mounted on
/dev/block/dm-23  2.4G 2.4G     0 100% /
tmpfs             3.6G 4.3M  3.6G   1% /dev
''';
      final storage = AndroidParsers.parseDf(fixture);
      expect(storage.totalBytes, isNull);
      expect(storage.freeBytes, isNull);
    });

    test('wifi disabled and hidden ssid', () {
      const fixture = '''
Wi-Fi is disabled
mWifiInfo SSID: <unknown ssid>, IP: /0.0.0.0
''';
      final wifi = AndroidParsers.parseWifi(fixture);
      expect(wifi.enabled, isFalse);
      expect(wifi.ssid, isNull);
      expect(wifi.ip, isNull); // 0.0.0.0 filtered as no network
    });

    test('null and garbage inputs never throw', () {
      expect(AndroidParsers.parseGetprop(null).release, isNull);
      expect(AndroidParsers.parseBattery('garbage').level, isNull);
      expect(AndroidParsers.parseMeminfo('junk').totalKb, isNull);
      expect(AndroidParsers.parseWifi('').enabled, isNull);
      expect(AndroidParsers.parseWifi('junk').ssid, isNull);
      expect(AndroidParsers.parseDf(null).totalBytes, isNull);
      expect(AndroidParsers.parseUptime('junk'), isNull);
    });
  });

  group('DeviceStats contract', () {
    test('copyWith keeps nulls («недоступно»), capabilities default empty', () {
      const stats = DeviceStats();
      expect(stats.batteryLevel, isNull);
      expect(stats.capabilities, isEmpty);
      expect(stats.copyWith(manufacturer: 'HONOR').manufacturer, 'HONOR');
      expect(
        stats.copyWith(manufacturer: 'HONOR').batteryLevel,
        isNull,
        reason: 'copyWith must not invent zeros for missing fields',
      );
    });
  });

  group('sysfs battery probe (kernel power-supply ABI)', () {
    test('parses units and both supplies from the captured snapshot', () {
      final sysfs = AndroidParsers.parseSysfs(
        fixture('sysfs_battery_honor.txt'),
      );
      expect(sysfs.sawMarkers, isTrue);
      // µAh → mAh, µV → mV, µA → mA (sign kept: negative = discharging),
      // 0.1 °C → °C, cycle_count stays plain.
      expect(sysfs.cycles, 142);
      expect(sysfs.chargeFullMah, 4780);
      expect(sysfs.chargeFullDesignMah, 4880);
      expect(sysfs.temperatureC, closeTo(29.8, 0.01));
      expect(sysfs.voltageMv, 4392);
      expect(sysfs.currentMa, -312);
      expect(sysfs.status, 'Discharging');
      expect(sysfs.health, 'Good');
      expect(sysfs.wifiMac, 'c2:5f:d5:11:22:33');
      expect(sysfs.bluetoothMac, 'aa:bb:cc:dd:ee:ff');
    });

    test('wear is computed from the two measured capacities', () {
      final sysfs = AndroidParsers.parseSysfs(
        fixture('sysfs_battery_honor.txt'),
      );
      final wear = DeviceStats.wearPercent(
        sysfs.chargeFullMah,
        sysfs.chargeFullDesignMah,
      );
      expect(wear, closeTo(97.95, 0.05));
    });

    test('a device without the files degrades to unavailable, not zero', () {
      final sysfs = AndroidParsers.parseSysfs(
        '---PSU---\nusb\n---FILES---\n---WIFI---\n---BT---\n',
      );
      expect(sysfs.sawMarkers, isTrue);
      expect(sysfs.cycles, isNull);
      expect(sysfs.voltageMv, isNull);
      expect(AndroidParsers.parseSysfs(null).sawMarkers, isFalse);
    });
  });

  group('getprop identification extensions', () {
    test('serial, model, IMEI and the privacy-placeholder MAC', () {
      final getprop = AndroidParsers.parseGetprop(
        '[ro.product.model]: [LNA-NX1]\n'
        '[ro.serialno]: [AE3U••••2931]\n'
        '[ro.ril.oem.imei]: [860000000000000]\n'
        '[ro.wifi.mac_address]: [02:00:00:00:00:00]\n'
        '[ro.product.manufacturer]: [HONOR]\n',
      );
      expect(getprop.model, 'LNA-NX1');
      expect(getprop.serial, 'AE3U••••2931');
      expect(getprop.imei, '860000000000000');
      // The 02:00… placeholder is a privacy stub, not a MAC.
      expect(getprop.wifiMac, isNull);
    });

    test('a real MAC from sysfs wins over the getprop placeholder', () {
      final sysfs = AndroidParsers.parseSysfs(
        fixture('sysfs_battery_honor.txt'),
      );
      expect(sysfs.wifiMac, isNotNull);
      expect(sysfs.wifiMac, isNot('02:00:00:00:00:00'));
    });
  });

  group('MIUI healthd counters (cc/fc/t)', () {
    test('cc maps to cycles, mAh-scale fc to full capacity', () {
      final healthd = AndroidParsers.parseHealthd(fixture('healthd_miui.txt'));
      expect(healthd.cycles, 231);
      expect(healthd.fullChargeCapacityMah, 4600);
      expect(healthd.temperatureC, closeTo(31.5, 0.01));
    });

    test('a percent-scale fc never masquerades as mAh', () {
      final healthd = AndroidParsers.parseHealthd(
        'healthd: battery cc=12 fc=87 t=25.0\n',
      );
      expect(healthd.cycles, 12);
      expect(healthd.fullChargeCapacityMah, isNull);
      expect(healthd.temperatureC, closeTo(25.0, 0.01));
    });

    test('no healthd lines → all fields unavailable', () {
      final healthd = AndroidParsers.parseHealthd(null);
      expect(healthd.cycles, isNull);
      expect(healthd.fullChargeCapacityMah, isNull);
      expect(healthd.temperatureC, isNull);
    });
  });

  group('AndroidDeviceProvider outcomes (injected runner/resolver)', () {
    const device = DeviceIdentity(
      id: 'RF8N20ABCD',
      platform: DetectedPlatform.android,
      mode: DeviceMode.normal,
      connection: DeviceConnection.usb,
    );

    ProcessRunRecord ok(String command, String stdout) => ProcessRunRecord(
      executable: 'adb',
      arguments: ['-s', device.id, 'shell', ...command.split(' ')],
      outcome: ProcessOutcome.ok,
      exitCode: 0,
      durationMs: 5,
      stdoutHead: stdout.substring(
        0,
        stdout.length > 400 ? 400 : stdout.length,
      ),
      stdout: stdout,
    );

    /// Runs the matching fixture for every adb shell command; [overrides]
    /// replaces the record for commands whose text contains the key.
    ProcessRunner script(
      Map<String, ProcessRunRecord> overrides,
    ) => _ScriptedRunner(
      {
        'getprop': ok('getprop', fixture('getprop_honor.txt')),
        'dumpsys battery': ok(
          'dumpsys battery',
          fixture('dumpsys_battery_honor.txt'),
        ),
        'cat /proc/meminfo': ok(
          'cat /proc/meminfo',
          fixture('meminfo_honor.txt'),
        ),
        'df -h': ok('df -h', fixture('df_honor.txt')),
        'dumpsys wifi': ok('dumpsys wifi', fixture('dumpsys_wifi_honor.txt')),
        'cat /proc/uptime': ok('cat /proc/uptime', fixture('uptime_honor.txt')),
        '---PSU---': ok('---PSU---', fixture('sysfs_battery_honor.txt')),
      }..addAll(overrides),
    );

    test(
      '(a) all commands succeed → fields filled, unavailable empty',
      () async {
        final stats = await AndroidDeviceProvider(
          runner: script(const {}),
          adb: _resolvedAdb(),
        ).stats(device);
        expect(stats, isNotNull);
        expect(stats!.manufacturer, isNotNull);
        expect(stats.batteryLevel, 80);
        expect(stats.uptimeSeconds, 19439);
        // The sysfs fixture fills the extended battery fields; the voltage
        // prefers the dumpsys fallback first (plan: dumpsys → sysfs).
        expect(stats.batteryCycles, 142);
        expect(stats.batteryVoltageMv, 4225);
        expect(stats.deviceSerial, isNotNull);
        // Android 10+ privacy: the fixture ROM (API 37) restricts IMEI/MEID
        // readout — a marker, not an error.
        expect(stats.unavailable, {
          'imei': StatsUnavailableReason.restricted,
          'meid': StatsUnavailableReason.restricted,
        });
      },
    );

    test(
      '(b) adb not found → non-null stats, every source adbNotFound',
      () async {
        final stats = await AndroidDeviceProvider(
          runner: script(const {}),
          adb: AdbBinaryResolver(
            bundleCandidates: const [],
            sdkRoot: null,
            home: null,
            runner: _FailingProbeRunner(),
          ),
        ).stats(device);
        expect(stats, isNotNull);
        expect(stats!.unavailable.length, 8);
        expect(stats.unavailable.values.toSet(), {
          StatsUnavailableReason.adbNotFound,
        });
      },
    );

    test('(c) one command times out → only its fields carry timeout', () async {
      final stats = await AndroidDeviceProvider(
        runner: script({
          'dumpsys battery': const ProcessRunRecord(
            executable: 'adb',
            arguments: ['-s', 'RF8N20ABCD', 'shell', 'dumpsys', 'battery'],
            outcome: ProcessOutcome.timeout,
            durationMs: 5000,
            error: 'timeout',
          ),
        }),
        adb: _resolvedAdb(),
      ).stats(device);
      expect(stats!.unavailable['battery'], StatsUnavailableReason.timeout);
      // Android 10+ privacy markers ride alongside (fixture ROM, API 37).
      expect(stats.unavailable['imei'], StatsUnavailableReason.restricted);
      expect(stats.manufacturer, isNotNull);
      expect(stats.uptimeSeconds, 19439);
    });

    test(
      '(d) exit 0 with empty stdout → notSupported for that source',
      () async {
        final stats = await AndroidDeviceProvider(
          runner: script({
            'df -h': const ProcessRunRecord(
              executable: 'adb',
              arguments: ['-s', 'RF8N20ABCD', 'shell', 'df', '-h'],
              outcome: ProcessOutcome.ok,
              exitCode: 0,
              durationMs: 5,
            ),
          }),
          adb: _resolvedAdb(),
        ).stats(device);
        expect(stats!.unavailable['storage'], StatsUnavailableReason.notSupported);
        expect(stats.unavailable['imei'], StatsUnavailableReason.restricted);
        expect(stats.storageTotalBytes, isNull);
      },
    );

    test('unauthorized device never runs commands', () async {
      final stats =
          await AndroidDeviceProvider(
            runner: _FailingProbeRunner(),
            adb: _resolvedAdb(),
          ).stats(
            const DeviceIdentity(
              id: 'RF8N20ABCD',
              platform: DetectedPlatform.android,
              mode: DeviceMode.normal,
              connection: DeviceConnection.usb,
              issue: DeviceIssue.androidUnauthorized,
              state: 'unauthorized',
            ),
          );
      expect(stats!.unavailable.length, 8);
      expect(stats.unavailable.values.toSet(), {
        StatsUnavailableReason.notAuthorized,
      });
    });
  });
}

/// Resolved bundle path (a temp file) so the resolver never probes PATH.
AdbBinaryResolver _resolvedAdb() {
  final adb = File(
    '${Directory.systemTemp.createTempSync('adb_provider_test').path}/adb',
  )..writeAsStringSync('#!/bin/sh\n');
  return AdbBinaryResolver(
    bundleCandidates: [adb.path],
    sdkRoot: null,
    home: null,
    runner: _FailingProbeRunner(),
  );
}

/// Fake runner replaying scripted [ProcessRunRecord]s by substring match.
class _ScriptedRunner implements ProcessRunner {
  _ScriptedRunner(this._scripts);

  final Map<String, ProcessRunRecord> _scripts;

  @override
  Duration get timeout => const Duration(seconds: 5);

  @override
  void Function(ProcessRunRecord record)? get observer => null;
  @override
  Map<String, String> get environment => const {};

  @override
  Future<ProcessRunRecord> runRecorded(
    String executable,
    List<String> arguments,
  ) async {
    final command = arguments.join(' ');
    // The real adb needs `shell` + one unsplit command argument; a fake
    // that only substring-matches hid exactly that bug once (the host
    // app logged "adb: unknown command getprop" on a real device).
    if (arguments.length != 4 ||
        arguments[0] != '-s' ||
        arguments[2] != 'shell') {
      throw StateError(
        'adb arguments must be [-s, serial, shell, command]: $arguments',
      );
    }
    for (final entry in _scripts.entries) {
      if (command.contains(entry.key)) return entry.value;
    }
    throw StateError('unexpected command: $command');
  }

  @override
  Future<String?> run(
    String executable,
    List<String> arguments, {
    void Function(Object error)? onError,
  }) => Future.error(StateError('run not expected in this test'));

  @override
  Future<ProcessResultInfo?> runDetailed(
    String executable,
    List<String> arguments, {
    void Function(Object error)? onError,
  }) => Future.error(StateError('runDetailed not expected in this test'));
}

/// Fails every PATH probe (binary missing).
class _FailingProbeRunner implements ProcessRunner {
  @override
  Duration get timeout => const Duration(seconds: 5);

  @override
  void Function(ProcessRunRecord record)? get observer => null;
  @override
  Map<String, String> get environment => const {};

  @override
  Future<String?> run(
    String executable,
    List<String> arguments, {
    void Function(Object error)? onError,
  }) async => null;

  @override
  Future<ProcessResultInfo?> runDetailed(
    String executable,
    List<String> arguments, {
    void Function(Object error)? onError,
  }) async => null;

  @override
  Future<ProcessRunRecord> runRecorded(
    String executable,
    List<String> arguments,
  ) async => ProcessRunRecord(
    executable: executable,
    arguments: arguments,
    outcome: ProcessOutcome.startFailed,
    durationMs: 0,
    error: 'missing',
  );
}
