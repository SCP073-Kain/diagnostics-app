import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:phone_intake_flutter/models/device.dart';
import 'package:phone_intake_flutter/services/device/adb_binary.dart';
import 'package:phone_intake_flutter/services/device/adb_source.dart';
import 'package:phone_intake_flutter/services/device/android_connection_doctor.dart';
import 'package:phone_intake_flutter/services/device/android_provider.dart';
import 'package:phone_intake_flutter/services/device/device_detector.dart';
import 'package:phone_intake_flutter/services/device/process_runner.dart';
import 'package:phone_intake_flutter/services/device/usb_enumerator.dart';
import 'package:phone_intake_flutter/services/device/usb_ids.dart';

void main() {
  group('buildAdbChildEnvironment (key must be removed, not empty)', () {
    const parent = {
      'ADB_SERVER_SOCKET': 'tcp:10.0.0.5:5037',
      'PATH': 'C:\\Windows',
    };

    test('Windows removes ADB_SERVER_SOCKET key completely and keeps PATH', () {
      final env = buildAdbChildEnvironment(
        const ['devices', '-l'],
        const {},
        parent,
        isMacOS: false,
      );
      expect(env.containsKey('ADB_SERVER_SOCKET'), isFalse);
      expect(env['PATH'], 'C:\\Windows');
    });

    test('start-server removes socket key even on macOS', () {
      final env = buildAdbChildEnvironment(
        const ['start-server'],
        const {'ADB_SERVER_SOCKET': 'tcp:127.0.0.1:5037'},
        parent,
        isMacOS: true,
      );
      expect(env.containsKey('ADB_SERVER_SOCKET'), isFalse);
    });

    test('macOS normal client commands keep explicit loopback socket', () {
      final env = buildAdbChildEnvironment(
        const ['-s', 'S1', 'shell', 'getprop'],
        const {'ADB_SERVER_SOCKET': 'tcp:127.0.0.1:5037'},
        parent,
        isMacOS: true,
      );
      expect(env['ADB_SERVER_SOCKET'], 'tcp:127.0.0.1:5037');
    });
  });

  group('Windows PnP JSON parsing, grouping and hints', () {
    const honorJson = [
      {
        'DeviceID': r'USB\VID_339B&PID_107F\AE3UVB6311002931',
        'Name': 'Составное USB устройство',
        'Status': 'OK',
        'ConfigManagerErrorCode': 0,
        'PNPClass': 'USB',
        'Service': 'usbccgp',
      },
      {
        'DeviceID': r'USB\VID_339B&PID_107F&MI_00\7&1CA9A1AD&0&0000',
        'Name': 'HONOR 600 Lite',
        'Status': 'OK',
        'ConfigManagerErrorCode': 0,
        'PNPClass': 'WPD',
        'Service': 'WUDFWpdMtp',
      },
      {
        'DeviceID': r'USB\VID_339B&PID_107F&MI_01\7&1CA9A1AD&0&0001',
        'Name': 'Запоминающее устройство для USB',
        'Status': 'OK',
        'ConfigManagerErrorCode': 0,
        'PNPClass': 'USB',
        'Service': 'USBSTOR',
      },
      {
        'DeviceID': r'USB\VID_339B&PID_107F&MI_02\7&1CA9A1AD&0&0002',
        'Name': 'ADB Interface',
        'Status': 'OK',
        'ConfigManagerErrorCode': 0,
        'PNPClass': 'USBDevice',
        'Service': 'WINUSB',
      },
      {
        'DeviceID': r'USB\VID_0E8D&PID_0608\000000000',
        'Name': 'Составное USB устройство',
        'Status': 'OK',
        'ConfigManagerErrorCode': 0,
        'PNPClass': 'USB',
        'Service': 'usbccgp',
      },
      {
        'DeviceID': r'USB\VID_0E8D&PID_0608&MI_00\7&330F77BF&0&0000',
        'Name': 'RZ608 Bluetooth(R) Adapter',
        'Status': 'OK',
        'ConfigManagerErrorCode': 0,
        'PNPClass': 'Bluetooth',
        'Service': 'BTHUSB',
      },
    ];

    test('collapses MI interfaces into one HONOR device with real serial', () {
      final entries = parseWindowsPnpListForTest(honorJson);
      final groups = UsbEnumerator.fromWindowsPnp(entries);
      // Two physical VID:PID devices: HONOR and the MediaTek BT composite.
      expect(groups, hasLength(2));
      final honor = groups.firstWhere((g) => g.vid == 0x339b);
      expect(honor.serial, 'AE3UVB6311002931');
      expect(honor.name, 'HONOR 600 Lite');
      expect(honor.hasAdbInterface, isTrue);
      expect(honor.problemCode, 0);
      expect(hintFor(honor), UsbHint.androidVendor);

      final bt = groups.firstWhere((g) => g.vid == 0x0e8d);
      expect(bt.serial, isNull, reason: 'dummy 000000000 serial is dropped');
      expect(
        hintFor(bt),
        UsbHint.none,
        reason: 'Bluetooth adapter is not a phone',
      );
    });

    test('code 45 phantom entries and driver code 28 are classified', () {
      final parsed = UsbEnumerator.parseWindowsPnpJson('''
        [
          {"DeviceID": "USB\\\\VID_12D1&PID_107E\\\\GHOST1", "Name": "Ghost", "ConfigManagerErrorCode": 45},
          {"DeviceID": "USB\\\\VID_339B&PID_107F\\\\SER123", "Name": "Phone", "ConfigManagerErrorCode": 0, "Service": "usbccgp"},
          {"DeviceID": "USB\\\\VID_339B&PID_107F&MI_02\\\\7&abc&0&0002", "Name": "ADB Interface", "ConfigManagerErrorCode": 28, "Service": "", "PNPClass": "Unknown"}
        ]
      ''')!;
      expect(parsed.where((e) => e.deviceId.contains('GHOST')), isEmpty);
      final groups = UsbEnumerator.fromWindowsPnp(parsed);
      expect(groups, hasLength(1));
      expect(groups.single.problemCode, 28);
      expect(hintFor(groups.single), UsbHint.androidVendor);
      expect(groups.single.instanceId, contains('MI_02'));
    });

    test('parsePowerShellPnp drops dummy serials and accepts JSON', () {
      final legacy = UsbEnumerator.parsePowerShellPnp(
        'USB\\VID_0E8D&PID_0608\\000000000',
      );
      expect(legacy.single.serial, isNull);
      final jsonResult = UsbEnumerator.parsePowerShellPnp(
        _encodeList(honorJson),
      );
      expect(jsonResult, hasLength(2));
    });

    test('maskInstanceId never leaves a full serial visible', () {
      final masked = AndroidConnectionDoctor.maskInstanceId(
        r'USB\VID_339B&PID_107F\AE3UVB6311002931',
      );
      expect(masked, isNot(contains('AE3UVB6311002931')));
      expect(masked, contains('AE3U'));
      expect(masked, contains('2931'));
    });
  });

  group('Detector state handling', () {
    test('authorizing maps to unauthorized hint, not ready', () {
      final d = DeviceDetector();
      d.rebuildForTest(
        adb: const [
          AdbDeviceLine(serial: 'AE3UVB6311002931', state: 'authorizing'),
        ],
      );
      expect(d.devices.single.issue, DeviceIssue.androidUnauthorized);
      expect(d.devices.single.state, 'authorizing');
    });

    test('case-mismatched USB serial does not duplicate an adb device', () {
      final d = DeviceDetector();
      d.rebuildForTest(
        adb: const [AdbDeviceLine(serial: 'ae3uvb6311002931', state: 'device')],
        usb: const [
          UsbDeviceInfo(vid: 0x339b, pid: 0x107f, serial: 'AE3UVB6311002931'),
        ],
      );
      expect(d.devices, hasLength(1));
      expect(d.devices.single.issue, isNull);
    });
  });

  group('Provider never spawns shell for non-ready candidates', () {
    const sources = [
      'getprop',
      'battery',
      'meminfo',
      'storage',
      'wifi',
      'uptime',
    ];
    test(
      'androidDebuggingDisabled / toolsMissing / authorizing skip adb',
      () async {
        final failing = _ThrowingRunner();
        final provider = AndroidDeviceProvider(
          runner: failing,
          adb: AdbBinaryResolver(
            bundleCandidates: const [],
            sdkRoot: null,
            home: null,
            runner: failing,
          ),
        );
        for (final issue in [
          DeviceIssue.androidDebuggingDisabled,
          DeviceIssue.toolsMissing,
        ]) {
          final stats = await provider.stats(
            DeviceIdentity(
              id: 'vid123:pid456',
              platform: DetectedPlatform.android,
              mode: DeviceMode.normal,
              connection: DeviceConnection.usb,
              issue: issue,
            ),
          );
          expect(stats, isNotNull);
          expect(stats!.manufacturer, isNull);
          for (final source in sources) {
            expect(stats.unavailable[source], isNotNull);
          }
        }
        final auth = await provider.stats(
          const DeviceIdentity(
            id: 'AE3UVB6311002931',
            platform: DetectedPlatform.android,
            mode: DeviceMode.normal,
            connection: DeviceConnection.usb,
            issue: DeviceIssue.androidUnauthorized,
            state: 'authorizing',
          ),
        );
        expect(auth!.unavailable.values.toSet(), {
          StatsUnavailableReason.notAuthorized,
        });
      },
    );
  });

  group('AndroidConnectionDoctor inspect & repair', () {
    late Directory tempDir;
    late String adbPath;

    setUp(() {
      tempDir = Directory.systemTemp.createTempSync('android_doctor_test');
      final adbFile = File('${tempDir.path}/adb.exe')
        ..writeAsStringSync('fake');
      adbPath = adbFile.path;
    });

    tearDown(() {
      if (tempDir.existsSync()) tempDir.deleteSync(recursive: true);
    });

    AndroidConnectionDoctor buildDoctor(
      _DoctorScript script, {
      String? windowsJson,
      List<String>? logs,
    }) {
      final runner = _DoctorFakeRunner(script, windowsJson: windowsJson);
      return AndroidConnectionDoctor(
        runner: runner,
        longRunner: runner,
        adbResolver: AdbBinaryResolver(
          bundleCandidates: [adbPath],
          sdkRoot: null,
          home: null,
          runner: runner,
        ),
        log: logs?.add,
      );
    }

    test('detects remote-host socket block and explains repair', () async {
      final script = _DoctorScript()
        ..devicesExit = 1
        ..devicesStderr =
            '* cannot start server on remote host\n'
            'adb.exe: cannot connect to daemon at tcp:127.0.0.1:5037';
      final logs = <String>[];
      final doctor = buildDoctor(script, logs: logs);
      final report = await doctor.inspect();
      expect(report.serverOk, isFalse);
      expect(report.serverFailure, AndroidServerFailure.remoteHostBlocked);
      expect(
        report.findings.map((f) => f.kind),
        contains(AndroidFindingKind.serverRemoteHostBlocked),
      );
      expect(report.healthy, isFalse);

      final events = <AndroidDoctorStepEvent>[];
      doctor.onProgress = events.add;
      final fixed = await doctor.repairServer();
      expect(fixed.status, DoctorActionStatus.success);
      expect(fixed.report.serverOk, isTrue);
      final stepNums = events.map((e) => e.stepIndex).toSet();
      expect(stepNums, containsAll([1, 2, 3, 4, 5]));
      expect(
        events.where((e) => e.status == AndroidDoctorStepStatus.running),
        hasLength(5),
      );
      expect(script.calls.any((c) => c.contains('kill-server')), isTrue);
      expect(script.calls.any((c) => c.contains('start-server')), isTrue);
      expect(logs.join('\n'), contains('ANDROID-DOCTOR'));
    });

    test('unauthorized report masks serials in summary and findings', () async {
      final script = _DoctorScript()
        ..devicesExit = 0
        ..adbList = 'AE3UVB6311002931\tunauthorized\nRF8N20ABCD1234\toffline\n';
      final doctor = buildDoctor(script);
      final report = await doctor.inspect();
      expect(
        report.findings.map((f) => f.kind),
        containsAll([
          AndroidFindingKind.unauthorized,
          AndroidFindingKind.offline,
        ]),
      );
      final text = buildAndroidDoctorReportText(report);
      expect(text, isNot(contains('AE3UVB6311002931')));
      expect(text, isNot(contains('RF8N20ABCD1234')));
      expect(text, contains('AE3U'));
    });

    test('healthy authorized device produces healthy finding', () async {
      final script = _DoctorScript()
        ..devicesExit = 0
        ..adbList = 'AE3UVB6311002931\tdevice product:LNA-NX1 model:LNA_NX1';
      final doctor = buildDoctor(script);
      final report = await doctor.inspect();
      expect(report.healthy, isTrue);
      expect(report.readyCount, 1);
      expect(report.findings.single.kind, AndroidFindingKind.healthy);
    });

    test('Windows driver problem code surfaces driver finding with instanceId', () async {
      if (!Platform.isWindows) return;
      final script = _DoctorScript()..devicesExit = 0;
      const windowsJson =
          '[{"DeviceID":"USB\\\\VID_339B&PID_107F\\\\SER12345",'
          '"Name":"Phone","ConfigManagerErrorCode":0,"Service":"usbccgp"},'
          '{"DeviceID":"USB\\\\VID_339B&PID_107F&MI_02\\\\7&abc&0&0002",'
          '"Name":"ADB Interface","ConfigManagerErrorCode":28,"Service":"WINUSB","PNPClass":"USBDevice"}]';
      final doctor = buildDoctor(script, windowsJson: windowsJson);
      final report = await doctor.inspect();
      final driverFindings = report.findings.where(
        (f) => f.kind == AndroidFindingKind.usbDriverProblem,
      );
      expect(driverFindings, hasLength(1));
      expect(driverFindings.single.problemCode, 28);
      expect(driverFindings.single.instanceId, isNotNull);
      expect(driverFindings.single.instanceLabel, isNot(contains('SER12345')));
      expect(report.hasRestartableUsbInterface, isTrue);
    });
  });
}

String _encodeList(List<Map<String, Object>> items) {
  return jsonEncode(items);
}

List<WindowsPnpEntry> parseWindowsPnpListForTest(
  List<Map<String, Object>> items,
) => UsbEnumerator.parseWindowsPnpJson(_encodeList(items))!;

class _ThrowingRunner implements ProcessRunner {
  @override
  void Function(ProcessRunRecord record)? get observer => null;
  @override
  Map<String, String> get environment => const {};
  @override
  Duration get timeout => const Duration(milliseconds: 50);

  Never _fail() => throw StateError('Unexpected process spawn');

  @override
  Future<String?> run(
    String executable,
    List<String> arguments, {
    void Function(Object error)? onError,
  }) async => _fail();

  @override
  Future<ProcessResultInfo?> runDetailed(
    String executable,
    List<String> arguments, {
    void Function(Object error)? onError,
  }) async => _fail();

  @override
  Future<ProcessRunRecord> runRecorded(
    String executable,
    List<String> arguments,
  ) async => _fail();
}

class _DoctorScript {
  bool serverRunning = false;
  bool autoStartWorks = true;
  int devicesExit = 0;
  String devicesStderr = '';
  String adbList = '';
  final List<String> calls = <String>[];
}

class _DoctorFakeRunner extends _ThrowingRunner {
  _DoctorFakeRunner(this.script, {this.windowsJson});

  final _DoctorScript script;
  final String? windowsJson;

  @override
  Future<String?> run(
    String executable,
    List<String> arguments, {
    void Function(Object error)? onError,
  }) async {
    final info = await runDetailed(executable, arguments);
    return info != null && info.exitCode == 0 ? info.stdout : null;
  }

  @override
  Future<ProcessResultInfo?> runDetailed(
    String executable,
    List<String> arguments, {
    void Function(Object error)? onError,
  }) async {
    final line = '$executable ${arguments.join(' ')}';
    script.calls.add(line);
    if (executable.toLowerCase().contains('powershell')) {
      return ProcessResultInfo(
        stdout: windowsJson ?? '[]',
        stderr: '',
        exitCode: 0,
      );
    }
    final first = arguments.isEmpty ? '' : arguments.first;
    switch (first) {
      case 'version':
        return const ProcessResultInfo(
          stdout: 'Android Debug Bridge version 1.0.41\nVersion 37.0.3-test\n',
          stderr: '',
          exitCode: 0,
        );
      case 'kill-server':
        script.serverRunning = false;
        return const ProcessResultInfo(stdout: '', stderr: '', exitCode: 0);
      case 'start-server':
        if (script.autoStartWorks) script.serverRunning = true;
        return ProcessResultInfo(
          stdout: '',
          stderr: script.autoStartWorks
              ? ''
              : '* cannot start server on remote host',
          exitCode: script.autoStartWorks ? 0 : 1,
        );
      case 'reconnect':
        return const ProcessResultInfo(
          stdout: 'reconnecting\n',
          stderr: '',
          exitCode: 0,
        );
      case 'devices':
        if (script.devicesExit == 0 || script.serverRunning) {
          return ProcessResultInfo(
            stdout: 'List of devices attached\n${script.adbList}\n',
            stderr: '',
            exitCode: 0,
          );
        }
        return ProcessResultInfo(
          stdout: '',
          stderr: script.devicesStderr,
          exitCode: 1,
        );
    }
    return const ProcessResultInfo(stdout: '', stderr: '', exitCode: 0);
  }

  @override
  Future<ProcessRunRecord> runRecorded(
    String executable,
    List<String> arguments,
  ) async {
    final info = await runDetailed(executable, arguments);
    return ProcessRunRecord(
      executable: executable,
      arguments: arguments,
      outcome: info == null || info.exitCode != 0
          ? ProcessOutcome.nonZeroExit
          : ProcessOutcome.ok,
      exitCode: info?.exitCode,
      durationMs: 1,
      stdout: info?.stdout,
    );
  }
}
