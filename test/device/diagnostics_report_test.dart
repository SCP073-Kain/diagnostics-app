import 'package:flutter_test/flutter_test.dart';
import 'package:phone_intake_flutter/models/device.dart';
import 'package:phone_intake_flutter/services/device/device_log.dart';
import 'package:phone_intake_flutter/services/device/diagnostics_report.dart';
import 'package:phone_intake_flutter/services/device/process_runner.dart';

void main() {
  const device = DeviceIdentity(
    id: 'AE3UVB6311002931',
    platform: DetectedPlatform.android,
    mode: DeviceMode.normal,
    connection: DeviceConnection.usb,
    state: 'unauthorized',
    model: 'HONOR',
  );

  DeviceLog filledLog(int count) {
    final log = DeviceLog();
    for (var i = 0; i < count; i++) {
      log.record(
        ProcessRunRecord(
          executable: 'adb',
          arguments: const ['-s', 'AE3UVB6311002931', 'shell', 'getprop'],
          outcome: ProcessOutcome.ok,
          exitCode: 0,
          durationMs: i,
          stdoutHead: 'ro.product.manufacturer: HONOR',
        ),
      );
    }
    return log;
  }

  test('serial never appears unmasked in the report', () {
    final report = DiagnosticsReport.build(
      appVersion: '2.3.0',
      platform: 'macos-aarch64',
      adbPath: '/Applications/App.app/Contents/Resources/bin/adb',
      adbSource: 'bundle',
      devices: const [device],
      statsOf: (_) => const DeviceStats(
        unavailable: {'battery': StatsUnavailableReason.notAuthorized},
      ),
      log: filledLog(3),
    );
    expect(report, isNot(contains('AE3UVB6311002931')));
    expect(report, contains('AE3U••••2931'));
  });

  test('header carries version, platform and adb source', () {
    final report = DiagnosticsReport.build(
      appVersion: '2.3.0',
      platform: 'macos-aarch64',
      adbPath: null,
      adbSource: null,
      devices: const [device],
      statsOf: (_) => null,
      log: filledLog(1),
    );
    expect(report, contains('App version: 2.3.0'));
    expect(report, contains('Platform: macos-aarch64'));
    expect(report, contains('adb: not found'));
    expect(report, contains('state=unauthorized'));
    expect(report, contains('stats: not collected'));
  });

  test('unavailable reasons are listed per source', () {
    final report = DiagnosticsReport.build(
      appVersion: '2.3.0',
      platform: 'macos-aarch64',
      adbPath: 'adb',
      adbSource: 'path',
      devices: const [device],
      statsOf: (_) => const DeviceStats(
        unavailable: {
          'battery': StatsUnavailableReason.timeout,
          'storage': StatsUnavailableReason.notSupported,
        },
      ),
      log: filledLog(1),
    );
    expect(report, contains('battery: timeout'));
    expect(report, contains('storage: notSupported'));
  });

  test('log is truncated to maxLogLines lines', () {
    final log = filledLog(500);
    final report = DiagnosticsReport.build(
      appVersion: '2.3.0',
      platform: 'macos-aarch64',
      adbPath: 'adb',
      adbSource: 'path',
      devices: const [device],
      statsOf: (_) => const DeviceStats(),
      log: log,
      maxLogLines: 200,
    );
    final logSection = report.split('Command log (last 200):').last;
    final lines = logSection.trim().split('\n');
    expect(lines.length, 200);
    // Chronological: oldest (300) first, newest (499) last.
    expect(lines.first, contains('300 ms'));
    expect(lines.last, contains('499 ms'));
  });
}
