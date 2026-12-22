import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:phone_intake_flutter/models/device.dart';
import 'package:phone_intake_flutter/services/device/adb_binary.dart';
import 'package:phone_intake_flutter/services/device/battery_probe.dart';
import 'package:phone_intake_flutter/services/device/battery_probe_service.dart';
import 'package:phone_intake_flutter/services/device/process_runner.dart';

const _package = kBatteryProbePackage;

const _reportJson =
    '{"probeVersion":"1.0.0","deviceSerial":"SER1","capturedAtMs":1,'
    '"values":{"levelPct":83,"temperatureC":28.5,"voltageV":4.171,'
    '"status":2,"health":2,"plugged":2,"technology":"Li-poly",'
    '"cycleCount":356,"stateOfHealthPct":95,"manufacturingDateRaw":null,'
    '"chargeCounterUah":3886000,"capacityPct":83,"currentNowUa":-412000,'
    '"currentAverageUa":-380000,"energyCounterUwh":16200000,'
    '"estimatedFullChargeMah":4681},'
    '"estimates":["estimatedFullChargeMah"],'
    '"reasons":{"manufacturingDateRaw":"EXTRA_MISSING"}}';

DeviceIdentity _device([String serial = 'SER1']) => DeviceIdentity(
  id: serial,
  platform: DetectedPlatform.android,
  mode: DeviceMode.normal,
  connection: DeviceConnection.usb,
);

/// Scripted adb: tracks the device-side package state and answers every
/// known command; unknown commands fail loudly so the test sees the whole
/// conversation.
class ScriptedAdb implements ProcessRunner {
  ScriptedAdb({this.installFailsWith, this.uninstallAlwaysFails = false});

  bool installed = false;
  final String? installFailsWith;
  final bool uninstallAlwaysFails;

  /// The recorded conversation (masked-free: test serials are synthetic).
  final List<String> commands = [];

  /// What the fake logcat returns for `logcat -d -s BATTERY_PROBE` calls.
  final List<String> logcatAnswers = [];

  int _logcatCalls = 0;

  @override
  void Function(ProcessRunRecord record)? get observer => null;

  @override
  Map<String, String> get environment => const {};

  @override
  Duration get timeout => const Duration(seconds: 5);

  @override
  Future<String?> run(
    String executable,
    List<String> arguments, {
    void Function(Object error)? onError,
  }) async =>
      (await runDetailed(executable, arguments))?.stdout;

  @override
  Future<ProcessResultInfo?> runDetailed(
    String executable,
    List<String> arguments, {
    void Function(Object error)? onError,
  }) async {
    final command = _describe(arguments);
    return _respond(command);
  }

  @override
  Future<ProcessRunRecord> runRecorded(
    String executable,
    List<String> arguments,
  ) async {
    final command = _describe(arguments);
    final result = await _respond(command);
    return ProcessRunRecord(
      executable: executable,
      arguments: arguments,
      outcome: result?.exitCode == 0
          ? ProcessOutcome.ok
          : ProcessOutcome.nonZeroExit,
      exitCode: result?.exitCode ?? 1,
      durationMs: 1,
      stdout: result?.stdout ?? '',
      stderrHead: result?.stderr ?? '',
    );
  }

  String _describe(List<String> arguments) {
    final shellIndex = arguments.indexOf('shell');
    if (shellIndex >= 0) {
      return 'shell ${arguments.sublist(shellIndex + 1).join(' ')}';
    }
    // Host-side commands (`install`, `uninstall`) carry `-s SERIAL` first.
    if (arguments.length > 2 && arguments.first == '-s') {
      return arguments.sublist(2).join(' ');
    }
    return arguments.join(' ');
  }

  Future<ProcessResultInfo?> _respond(String command) async {
    commands.add(command);
    if (command.startsWith('shell true')) {
      return _ok('');
    }
    if (command == 'install -r FAKE.apk') {
      if (installFailsWith != null) {
        return _fail(installFailsWith!);
      }
      installed = true;
      return _ok('Success');
    }
    if (command == 'uninstall $_package') {
      if (uninstallAlwaysFails || !installed) {
        return _ok(
          uninstallAlwaysFails ? 'Failure' : 'Failure [$_package not found]',
        );
      }
      installed = false;
      return _ok('Success');
    }
    if (command.startsWith('shell pm list packages')) {
      return _ok(installed ? 'package:$_package\n' : '');
    }
    if (command.startsWith('shell dumpsys package')) {
      return installed
          ? _ok('  versionName=1.0.0\n  versionCode=1\n')
          : _fail('not found');
    }
    if (command.startsWith('shell am broadcast')) {
      return installed
          ? _ok('Broadcast completed: result=0')
          : _fail('SecurityException: not exported');
    }
    if (command.startsWith('shell am start')) {
      return installed ? _ok('Starting: Intent') : _fail('not found');
    }
    if (command.startsWith('shell logcat -d -s BATTERY_PROBE')) {
      final index = _logcatCalls++;
      return _ok(
        index < logcatAnswers.length ? logcatAnswers[index] : '',
      );
    }
    if (command.startsWith('shell rm -rf') ||
        command.startsWith('shell rm -f')) {
      return _ok('');
    }
    if (command.startsWith('shell cat /sdcard/Android/data')) {
      return _ok('');
    }
    fail('Unexpected adb command in test: $command');
  }

  ProcessResultInfo _ok(String stdout) =>
      ProcessResultInfo(stdout: stdout, stderr: '', exitCode: 0);

  ProcessResultInfo _fail(String stderr) => ProcessResultInfo(
    stdout: '',
    stderr: stderr,
    exitCode: 1,
  );
}

BatteryProbeService _service(
  ScriptedAdb adb, {
  Directory? residueStore,
  Duration resultTimeout = const Duration(seconds: 2),
  Duration pollInterval = const Duration(milliseconds: 1),
}) => BatteryProbeService(
  runner: adb,
  adb: _FakeResolver(),
  apkPathProvider: () async => 'FAKE.apk',
  residueStoreProvider: () async => residueStore,
  resultTimeout: resultTimeout,
  pollInterval: pollInterval,
  delay: (_) async {},
);

class _FakeResolver extends AdbBinaryResolver {
  _FakeResolver()
    : super(bundleCandidates: const [], sdkRoot: null, home: null);

  @override
  Future<String?> resolve() async => '/fake/adb';

  @override
  String? get lastPath => '/fake/adb';

  @override
  String? get resolvedFrom => 'test';
}

void main() {
  test('happy path: install → broadcast → logcat JSON → verified uninstall',
      () async {
    final adb = ScriptedAdb()
      ..logcatAnswers.addAll([
        '',
        '12-22 14:00:00.000  1  1 I BATTERY_PROBE: $_reportJson',
      ]);
    final service = _service(adb, residueStore: Directory.systemTemp);
    final report = await service.collectOnce(_device());
    expect(report, isNotNull);
    expect(report!.intValue('cycleCount'), 356);
    // The whole lifecycle happened in order.
    expect(adb.commands.any((c) => c.startsWith('install -r')), isTrue);
    expect(adb.commands.any((c) => c.startsWith('shell am broadcast')), isTrue);
    expect(adb.commands.any((c) => c.startsWith('uninstall')), isTrue);
    // Removal verified: pm list packages shows nothing afterwards.
    expect(adb.installed, isFalse);
    final verify = adb.commands.indexWhere(
      (c) => c.contains('pm list packages'),
    );
    final uninstallIndex = adb.commands.lastIndexOf('uninstall $_package');
    expect(verify, greaterThan(uninstallIndex));
    // No residue flag for a clean cycle.
    expect(service.flaggedSerials, isEmpty);
    expect(service.lastError('SER1'), isNull);
    // Second collect reuses the cached report (one probe run per session).
    final again = await service.collectOnce(_device());
    expect(again!.intValue('levelPct'), 83);
    final logcatCalls = adb.commands
        .where((c) => c.startsWith('shell logcat'))
        .length;
    expect(logcatCalls, 2); // no extra rounds after caching
  });

  test('timeout → probe still removed in finally (report null)', () async {
    final adb = ScriptedAdb(); // logcat stays empty forever
    final service = _service(
      adb,
      residueStore: Directory.systemTemp,
      resultTimeout: const Duration(milliseconds: 40),
    );
    final report = await service.collectOnce(_device('TIMEOUTSER'));
    expect(report, isNull);
    // The guaranteed uninstall ran despite the timeout.
    expect(adb.commands.any((c) => c == 'uninstall $_package'), isTrue);
    expect(adb.installed, isFalse);
    expect(service.flaggedSerials, isEmpty);
    expect(service.lastError('TIMEOUTSER'), ProbeErrorKind.noResult);
    // The activity fallback was armed after the silent broadcast.
    expect(adb.commands.any((c) => c.startsWith('shell am start')), isTrue);
    // File fallback was tried too.
    expect(
      adb.commands.any((c) => c.contains('battery_probe.json')),
      isTrue,
    );
  });

  test('device disconnected mid-cycle → residue flagged, removed on next connect',
      () async {
    final store = Directory.systemTemp.createTempSync('probe-residue');
    addTearDown(() => store.deleteSync(recursive: true));
    final residueFile = File('${store.path}/battery_probe_residue.json');

    // Round 1: uninstall fails (the cable was pulled before removal).
    final adb1 = ScriptedAdb(uninstallAlwaysFails: true)
      ..logcatAnswers.add('12-22 14:00:00.000  1  1 I BATTERY_PROBE: $_reportJson');
    final service1 = _service(adb1, residueStore: store);
    final report = await service1.collectOnce(_device('GONESER'));
    expect(report, isNull); // data does not survive a failed guarantee
    expect(service1.flaggedSerials, contains('GONESER'));
    // The flag is persisted for the next app start.
    expect(
      (jsonDecode(residueFile.readAsStringSync())
              as Map<String, Object?>)['serials'],
      contains('GONESER'),
    );

    // Round 2: the device returns (fresh service = fresh app session), the
    // residue flag triggers the automatic check-and-remove BEFORE the new
    // cycle installs anything.
    final adb2 = ScriptedAdb()..installed = true;
    final service2 = _service(adb2, residueStore: store);
    expect(await service2.loadFlaggedSerials(), contains('GONESER'));
    final adb2BeforeInstall = adb2.commands
        .where((c) => c.startsWith('install -r'))
        .length;
    expect(adb2BeforeInstall, 0); // nothing installed yet
    await service2.collectOnce(_device('GONESER'));
    // The residue uninstall happened before the fresh install.
    final uninstallIndex = adb2.commands.indexOf('uninstall $_package');
    final installIndex = adb2.commands.indexWhere(
      (c) => c.startsWith('install -r'),
    );
    expect(uninstallIndex, inInclusiveRange(0, installIndex));
    // After the full clean cycle nothing remains and the flag is gone.
    expect(service2.flaggedSerials, isEmpty);
    expect(
      (jsonDecode(residueFile.readAsStringSync())
              as Map<String, Object?>)['serials'],
      isNot(contains('GONESER')),
    );
  });

  test('app crash with probe installed → cleanupDevices removes it at startup',
      () async {
    final store = Directory.systemTemp.createTempSync('probe-residue');
    addTearDown(() => store.deleteSync(recursive: true));
    // The previous session died between install and uninstall: the package
    // is on the device (no flag needed — cleanupDevices checks itself).
    final adb = ScriptedAdb()..installed = true;
    final service = _service(adb, residueStore: store);
    await service.cleanupDevices(['CRASHSER']);
    expect(adb.installed, isFalse);
    expect(adb.commands.any((c) => c == 'uninstall $_package'), isTrue);
    expect(adb.commands.any((c) => c.contains('rm -rf')), isTrue);
  });

  test('install blocked by USB policy → clear error, no uninstall attempts',
      () async {
    final adb = ScriptedAdb(
      installFailsWith:
          'Performing streamed install\n'
          'Failure [INSTALL_FAILED_USER_RESTRICTED: Install canceled by user]',
    );
    final service = _service(adb, residueStore: Directory.systemTemp);
    final report = await service.collectOnce(_device('MISER'));
    expect(report, isNull);
    expect(service.lastError('MISER'), ProbeErrorKind.usbInstallDisabled);
    expect(adb.installed, isFalse);
    expect(adb.commands.any((c) => c == 'uninstall $_package'), isFalse);
  });

  test('unauthorized device: adb install failure maps to notAuthorized',
      () async {
    final adb = ScriptedAdb(
      installFailsWith: 'adb: device unauthorized.',
    );
    final service = _service(adb, residueStore: Directory.systemTemp);
    await service.collectOnce(_device('AUTHSER'));
    expect(service.lastError('AUTHSER'), ProbeErrorKind.notAuthorized);
  });

  test('manual removal: verified removal clears the flag; failure raises',
      () async {
    final store = Directory.systemTemp.createTempSync('probe-residue');
    addTearDown(() => store.deleteSync(recursive: true));
    final adb = ScriptedAdb()..installed = true;
    final service = _service(adb, residueStore: store);
    expect(await service.uninstallVerified(_device('MANSER')), isTrue);
    expect(adb.installed, isFalse);
    expect(service.flaggedSerials, isEmpty);

    // Broken device: uninstall never succeeds → exception with the manual
    // command, and the residue flag stays for the next connection.
    final adbBroken = ScriptedAdb(uninstallAlwaysFails: true)
      ..installed = true;
    final serviceBroken = _service(adbBroken, residueStore: store);
    await expectLater(
      serviceBroken.uninstallVerified(_device('MANSER2')),
      throwsA(
        isA<ProbeException>()
            .having((e) => e.kind, 'kind', ProbeErrorKind.uninstallFailed)
            .having(
              (e) => e.detail,
              'detail',
              ProbeException.manualUninstallCommand,
            ),
      ),
    );
    expect(serviceBroken.flaggedSerials, contains('MANSER2'));
  });

  test('iOS devices never get a probe cycle', () async {
    final adb = ScriptedAdb();
    final service = _service(adb, residueStore: Directory.systemTemp);
    const iphone = DeviceIdentity(
      id: '00008140-001A70912E80401C',
      platform: DetectedPlatform.ios,
      mode: DeviceMode.normal,
      connection: DeviceConnection.usb,
    );
    expect(await service.collectOnce(iphone), isNull);
    expect(adb.commands, isEmpty);
  });

  test('probe version mismatch is rejected (stale report never merges)',
      () async {
    final stale = _reportJson.replaceAll('"probeVersion":"1.0.0"', '"probeVersion":"0.9.0"');
    final adb = ScriptedAdb()
      ..logcatAnswers.add('12-22 14:00:00.000  1  1 I BATTERY_PROBE: $stale');
    final service = _service(adb, residueStore: Directory.systemTemp);
    final report = await service.collectOnce(_device('OLDSER'));
    expect(report, isNull);
    expect(service.lastError('OLDSER'), ProbeErrorKind.noResult);
    // Even the stale round was fully removed.
    expect(adb.installed, isFalse);
  });
}
