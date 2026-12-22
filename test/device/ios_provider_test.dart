import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:phone_intake_flutter/models/device.dart';
import 'package:phone_intake_flutter/services/device/ios_provider.dart';
import 'package:phone_intake_flutter/services/device/process_runner.dart';

const _fixtures = 'test/device/fixtures';

String fixture(String name) => File('$_fixtures/$name').readAsStringSync();

Future<String?> _resolveOk(String _) async => 'ideviceinfo';
Future<String?> _resolveMissing(String _) async => null;

void main() {
  group('IosParsers on the ideviceinfo fixtures', () {
    final info = IosParsers.parseIdeviceinfo(fixture('ideviceinfo_iphone.txt'));
    final battery = IosParsers.parseBatteryDomain(
      fixture('ideviceinfo_battery.txt'),
    );

    test('lockdown identity keys', () {
      expect(info.productType, 'iPhone15,3');
      expect(info.productVersion, '17.5.1');
      expect(info.deviceName, 'iPhone');
      expect(info.regionInfo, 'LL/A');
    });

    test('battery domain percent', () {
      expect(battery.level, 87);
    });

    test('humanized model for ProductType', () {
      expect(IosParsers.productTypeToModel('iPhone15,3'), 'iPhone 14 Pro Max');
      expect(IosParsers.productTypeToModel('iPhone17,2'), 'iPhone 16 Pro Max');
      expect(IosParsers.productTypeToModel('iPhone99,9'), 'iPhone99,9');
      expect(IosParsers.productTypeToModel(null), isNull);
    });
  });

  group('IosDeviceProvider with a stubbed runner', () {
    test('fills stats from lockdown', () async {
      final provider = IosDeviceProvider(
        runner: _StubRunner(),
        resolveBinary: _resolveOk,
      );
      final stats = await provider.stats(
        const DeviceIdentity(
          id: '00008101-UDID',
          platform: DetectedPlatform.ios,
          mode: DeviceMode.normal,
          connection: DeviceConnection.usb,
        ),
      );
      expect(stats, isNotNull);
      expect(stats!.model, 'iPhone 14 Pro Max');
      expect(stats.manufacturer, 'Apple');
      expect(stats.osVersion, '17.5.1');
      expect(stats.batteryLevel, 87);
      expect(stats.capabilities, ['info', 'stats', 'logs']);
    });

    test('missing binary degrades to null stats', () async {
      final provider = IosDeviceProvider(
        runner: _MissingRunner(),
        resolveBinary: _resolveMissing,
      );
      final stats = await provider.stats(
        const DeviceIdentity(
          id: 'UDID',
          platform: DetectedPlatform.ios,
          mode: DeviceMode.normal,
          connection: DeviceConnection.usb,
        ),
      );
      expect(stats, isNull);
    });

    test('trust verdicts: exit 0 trusted, non-zero untrusted', () async {
      expect(
        await IosDeviceProvider(
          runner: _StubRunner(),
          resolveBinary: _resolveOk,
        ).trust('UDID'),
        TrustVerdict.trusted,
      );
      expect(
        await IosDeviceProvider(
          runner: _UntrustedRunner(),
          resolveBinary: _resolveOk,
        ).trust('UDID'),
        TrustVerdict.untrusted,
      );
    });

    test('a Wi-Fi device reads lockdown through the -n flag', () async {
      final runner = _RecordingRunner();
      final provider = IosDeviceProvider(
        runner: runner,
        resolveBinary: _resolveOk,
      );
      final stats = await provider.stats(
        const DeviceIdentity(
          id: '00008140-UDID',
          platform: DetectedPlatform.ios,
          mode: DeviceMode.normal,
          connection: DeviceConnection.wifi,
        ),
      );
      expect(stats, isNotNull);
      // Both lockdown calls (identity + battery) carry the network flag.
      expect(
        runner.commands
            .where((arguments) => arguments.contains('-q'))
            .every((arguments) => arguments.first == '-n'),
        isTrue,
      );
      expect(
        runner.commands.every((arguments) => arguments.contains('-n')),
        isTrue,
      );
      expect(
        await provider.trust('00008140-UDID', network: true),
        TrustVerdict.trusted,
      );
      expect(runner.commands.last.first, '-n');
    });

    test('a USB device keeps the plain -u invocation', () async {
      final runner = _RecordingRunner();
      final provider = IosDeviceProvider(
        runner: runner,
        resolveBinary: _resolveOk,
      );
      await provider.stats(
        const DeviceIdentity(
          id: '00008101-UDID',
          platform: DetectedPlatform.ios,
          mode: DeviceMode.normal,
          connection: DeviceConnection.usb,
        ),
      );
      expect(
        runner.commands.any((arguments) => arguments.contains('-n')),
        isFalse,
      );
    });
  });
}

/// Records the argument vector of every run; answers like [_StubRunner].
class _RecordingRunner implements ProcessRunner {
  final List<List<String>> commands = [];

  @override
  void Function(ProcessRunRecord record)? get observer => null;
  @override
  Map<String, String> get environment => const {};

  @override
  Future<ProcessRunRecord> runRecorded(
    String executable,
    List<String> arguments,
  ) => Future.error(StateError('runRecorded not expected in this test'));

  @override
  Duration get timeout => const Duration(seconds: 5);

  @override
  Future<String?> run(
    String executable,
    List<String> arguments, {
    void Function(Object error)? onError,
  }) async =>
      (await runDetailed(executable, arguments, onError: onError))?.stdout;

  @override
  Future<ProcessResultInfo?> runDetailed(
    String executable,
    List<String> arguments, {
    void Function(Object error)? onError,
  }) async {
    commands.add(List.of(arguments));
    if (arguments.contains('-q')) {
      return ProcessResultInfo(
        stdout: fixture('ideviceinfo_battery.txt'),
        stderr: '',
        exitCode: 0,
      );
    }
    return ProcessResultInfo(
      stdout: fixture('ideviceinfo_iphone.txt'),
      stderr: '',
      exitCode: 0,
    );
  }
}

class _StubRunner implements ProcessRunner {
  @override
  void Function(ProcessRunRecord record)? get observer => null;
  @override
  Map<String, String> get environment => const {};

  @override
  Future<ProcessRunRecord> runRecorded(
    String executable,
    List<String> arguments,
  ) => Future.error(StateError('runRecorded not expected in this test'));

  @override
  Duration get timeout => const Duration(seconds: 5);

  @override
  Future<String?> run(
    String executable,
    List<String> arguments, {
    void Function(Object error)? onError,
  }) async =>
      (await runDetailed(executable, arguments, onError: onError))?.stdout;

  @override
  Future<ProcessResultInfo?> runDetailed(
    String executable,
    List<String> arguments, {
    void Function(Object error)? onError,
  }) async {
    if (arguments.contains('-q')) {
      return ProcessResultInfo(
        stdout: fixture('ideviceinfo_battery.txt'),
        stderr: '',
        exitCode: 0,
      );
    }
    return ProcessResultInfo(
      stdout: fixture('ideviceinfo_iphone.txt'),
      stderr: '',
      exitCode: 0,
    );
  }
}

class _UntrustedRunner implements ProcessRunner {
  @override
  void Function(ProcessRunRecord record)? get observer => null;
  @override
  Map<String, String> get environment => const {};

  @override
  Future<ProcessRunRecord> runRecorded(
    String executable,
    List<String> arguments,
  ) => Future.error(StateError('runRecorded not expected in this test'));

  @override
  Duration get timeout => const Duration(seconds: 5);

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
  }) async => const ProcessResultInfo(
    stdout: '',
    stderr: 'ERROR: Could not connect to lockdownd, error code -8',
    exitCode: -8,
  );
}

class _MissingRunner implements ProcessRunner {
  @override
  void Function(ProcessRunRecord record)? get observer => null;
  @override
  Map<String, String> get environment => const {};

  @override
  Future<ProcessRunRecord> runRecorded(
    String executable,
    List<String> arguments,
  ) => Future.error(StateError('runRecorded not expected in this test'));

  @override
  Duration get timeout => const Duration(seconds: 5);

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
}
