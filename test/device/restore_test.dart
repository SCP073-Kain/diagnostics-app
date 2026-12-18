import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:phone_intake_flutter/services/device/idevicerestore_client.dart';
import 'package:phone_intake_flutter/services/device/restore/restore_controller.dart';
import 'package:phone_intake_flutter/services/device/restore/restore_models.dart';

/// Scripted process: emits the given lines with delays, then the exit code.
class _FakeProcess implements RestoreProcess {
  _FakeProcess(List<String> lines, this._exitCode, {int delay = 10})
    : lines = _emit(lines, delay);

  final int _exitCode;
  bool _killed = false;

  @override
  late final Stream<String> lines;

  static Stream<String> _emit(List<String> lines, int delay) async* {
    for (final line in lines) {
      await Future<void>.delayed(Duration(milliseconds: delay));
      yield line;
    }
  }

  @override
  Future<int> get exitCode async {
    await Future<void>.delayed(const Duration(milliseconds: 250));
    return _killed ? 130 : _exitCode;
  }

  @override
  bool kill() => _killed = true;
}

void main() {
  group('IdeviceRestoreClient parsers', () {
    test('parseLatest', () {
      expect(
        IdeviceRestoreClient.parseLatest('Latest version: 18.1.0\n')!.version,
        '18.1.0',
      );
      expect(
        IdeviceRestoreClient.parseLatest('Latest version: 18.1 (22B83)')!.build,
        '22B83',
      );
      expect(IdeviceRestoreClient.parseLatest('garbage'), isNull);
    });

    test('parseProgress maps stages monotonically (controller guards)', () {
      final (phase, percent) = IdeviceRestoreClient.parseProgress(
        'Downloading Firmware (IPSW)... [======    ] 55%',
      )!;
      expect(phase, RestorePhase.downloading);
      expect(percent, 55);
      expect(
        IdeviceRestoreClient.parseProgress('Extracting Filesystem...')!.$1,
        RestorePhase.extracting,
      );
      expect(
        IdeviceRestoreClient.parseProgress(
          'Waiting for device to enter recovery mode...',
        )!.$1,
        RestorePhase.enteringRecovery,
      );
      expect(
        IdeviceRestoreClient.parseProgress('Updating baseband...')!.$1,
        RestorePhase.updatingBaseband,
      );
      expect(IdeviceRestoreClient.parseProgress('random log line'), isNull);
    });

    test('classifyFailure maps spec errors', () {
      expect(
        IdeviceRestoreClient.classifyFailure(
          'Unable to request SHSH certificates',
        )?.kind,
        RestoreErrorKind.signingRefused,
      );
      expect(
        IdeviceRestoreClient.classifyFailure('device disconnected')?.kind,
        RestoreErrorKind.usbLost,
      );
      expect(
        IdeviceRestoreClient.classifyFailure('Unable to download firmware')
            ?.kind,
        RestoreErrorKind.networkError,
      );
      // Unrecognized lines never produce a misleading typed error — the
      // controller falls back to generic at exit.
      expect(IdeviceRestoreClient.classifyFailure('mystery'), isNull);
    });
  });

  group('RestoreController (scripted streams)', () {
    test('happy path: download → restore → done with progress', () async {
      final controller = RestoreController(udid: 'UDID');
      controller.setSpawner(
        ({required source, required mode}) async => _FakeProcess([
          'Downloading Firmware (IPSW)... [====      ] 40%',
          'Extracting Filesystem...',
          'Restoring the device...',
          'Updating baseband...',
          'Done',
        ], 0),
      );
      controller.debugArm();
      controller.start(mode: RestoreMode.update, source: 'latest');
      await Future<void>.delayed(const Duration(milliseconds: 400));
      expect(controller.phase, RestorePhase.done);
      expect(controller.percent, 100);
      expect(controller.log, isNotEmpty);
      expect(controller.critical, isFalse);
    });

    test('cancel works on a safe stage, refused on a critical one', () async {
      final controller = RestoreController(udid: null);
      controller.setSpawner(
        ({required source, required mode}) async => _FakeProcess(
          const ['Downloading Firmware (IPSW)... 10%'],
          0,
          delay: 40,
        ),
      );
      controller.debugArm();
      controller.start(mode: RestoreMode.update, source: 'latest');
      await Future<void>.delayed(const Duration(milliseconds: 60));
      expect(controller.canCancel, isTrue);
      expect(controller.cancel(), isTrue);
      expect(controller.phase, RestorePhase.cancelled);
      await Future<void>.delayed(const Duration(milliseconds: 80));
      expect(controller.phase, RestorePhase.cancelled);

      // Now a critical stage: cancel must be refused.
      final controller2 = RestoreController(udid: null);
      controller2.setSpawner(
        ({required source, required mode}) async => _FakeProcess([
          'Extracting Filesystem...',
          'Restoring the device...',
        ], 0),
      );
      controller2.debugArm();
      controller2.start(mode: RestoreMode.erase, source: 'file.ipsw');
      await Future<void>.delayed(const Duration(milliseconds: 50));
      expect(controller2.phase, RestorePhase.restoring);
      expect(controller2.canCancel, isFalse);
      expect(controller2.cancel(), isFalse);
      expect(controller2.phase, RestorePhase.restoring);
    });

    test('signing refusal maps to a typed failure', () async {
      final controller = RestoreController(udid: null);
      controller.setSpawner(
        ({required source, required mode}) async =>
            _FakeProcess(['Unable to request SHSH certificates from Apple'], 1),
      );
      controller.debugArm();
      controller.start(mode: RestoreMode.update, source: 'latest');
      await Future<void>.delayed(const Duration(milliseconds: 400));
      expect(controller.phase, RestorePhase.failed);
      expect(controller.failure?.kind, RestoreErrorKind.signingRefused);
    });
  });
}
