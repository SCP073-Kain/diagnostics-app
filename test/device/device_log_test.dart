import 'package:flutter_test/flutter_test.dart';
import 'package:phone_intake_flutter/services/device/device_log.dart';
import 'package:phone_intake_flutter/services/device/process_runner.dart';

void main() {
  ProcessRunRecord record({
    List<String> arguments = const [
      '-s',
      'AE3UVB6311002931',
      'shell',
      'getprop',
    ],
    ProcessOutcome outcome = ProcessOutcome.ok,
    int? exitCode = 0,
    String stdout = 'ro.product.manufacturer: HONOR',
    String stderr = '',
    String? error,
  }) => ProcessRunRecord(
    executable: 'adb',
    arguments: arguments,
    outcome: outcome,
    exitCode: exitCode,
    durationMs: 123,
    stdoutHead: stdout,
    stderrHead: stderr,
    error: error,
  );

  test('serial after -s is masked in the recorded line', () {
    final log = DeviceLog();
    log.record(record());
    final line = log.lines().single;
    expect(line, contains('-s AE3U••••2931'));
    expect(line, isNot(contains('AE3UVB6311002931')));
  });

  test('arguments not after -s are left unmasked', () {
    final log = DeviceLog();
    log.record(
      record(
        arguments: const [
          '-s',
          'AE3UVB6311002931',
          'shell',
          'dumpsysbatterykey',
        ],
      ),
    );
    final line = log.lines().single;
    expect(line, contains('dumpsysbatterykey'));
  });

  test('outcome verdicts: exit code, timeout, start failed', () {
    final log = DeviceLog();
    log.record(record());
    log.record(
      record(
        outcome: ProcessOutcome.nonZeroExit,
        exitCode: 7,
        stdout: '',
        stderr: 'denied',
      ),
    );
    log.record(
      record(outcome: ProcessOutcome.timeout, stdout: '', error: 'timeout'),
    );
    log.record(
      record(
        outcome: ProcessOutcome.startFailed,
        stdout: '',
        error: 'No such file',
      ),
    );
    final lines = log.lines(max: 10).reversed.toList();
    expect(lines[0], contains('exit 0 (123 ms)'));
    expect(lines[1], contains('exit 7'));
    expect(lines[1], contains('stderr: "denied"'));
    expect(lines[2], contains('timeout'));
    expect(lines[3], contains('start failed'));
  });

  test('ring buffer keeps at most maxLines entries', () {
    final log = DeviceLog(maxLines: 500);
    for (var i = 0; i < 520; i++) {
      log.record(record(stdout: 'run-$i'));
    }
    final lines = log.lines(max: 500);
    expect(lines.length, 500);
    // Newest first: run-519 present, run-0 dropped.
    expect(lines.first, contains('run-519'));
    expect(lines, everyElement(isNot(contains('run-0'))));
  });

  test('head is truncated to 400 characters in the log line', () {
    final log = DeviceLog();
    log.record(record(stdout: 'x' * 1000));
    final line = log.lines().single;
    expect(line.length, lessThan(1000));
    expect(line, contains('"${'x' * 400}"'));
    expect(line, isNot(contains('x' * 401)));
  });

  test('Wi-Fi SSID, MAC/BSSID, IPv4 and 15-digit IMEI are masked in log text', () {
    final log = DeviceLog();
    const rawOut =
        'mWifiInfo SSID: "Dio", BSSID: cc:d8:43:b6:21:53, MAC: ca:96:dc:1f:c2:14, IP: /192.168.10.161, IMEI 867123456789012';
    log.record(record(stdout: rawOut));
    final line = log.lines().single;
    expect(line, isNot(contains('Dio')));
    expect(line, isNot(contains('cc:d8:43:b6:21:53')));
    expect(line, isNot(contains('ca:96:dc:1f:c2:14')));
    expect(line, isNot(contains('192.168.10.161')));
    expect(line, isNot(contains('867123456789012')));
    expect(line, contains('SSID: "•••"'));
    expect(line, contains('cc:d8:••:••:••:••'));
    expect(line, contains('192.••.••'));
    expect(line, contains('•••••••••••9012'));
    // Original ProcessRunRecord payload is untouched for parsers/callers.
    expect(record(stdout: rawOut).stdoutHead, rawOut);
  });

  test('external sink receives every line', () {
    final log = DeviceLog();
    final received = <String>[];
    log.sink = received.add;
    log.record(record());
    log.record(record());
    expect(received.length, 2);
    expect(log.lines().length, 2);
  });
}
