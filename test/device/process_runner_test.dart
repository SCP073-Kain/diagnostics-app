import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:phone_intake_flutter/services/device/process_runner.dart';

void main() {
  test(
    'observer receives a nonZeroExit record for /bin/sh -c exit 3',
    () async {
      final records = <ProcessRunRecord>[];
      final runner = ProcessRunner(observer: records.add);
      final record = await runner.runRecorded('/bin/sh', ['-c', 'exit 3']);
      expect(record.outcome, ProcessOutcome.nonZeroExit);
      expect(record.exitCode, 3);
      expect(records, hasLength(1));
      expect(records.single.outcome, ProcessOutcome.nonZeroExit);
    },
    skip: Platform.isWindows ? 'POSIX-only shell' : null,
  );

  test('observer receives an ok record for true', () async {
    final records = <ProcessRunRecord>[];
    final runner = ProcessRunner(observer: records.add);
    final record = await runner.runRecorded('true', const []);
    expect(record.outcome, ProcessOutcome.ok);
    expect(record.exitCode, 0);
    expect(records.single.executable, 'true');
  }, skip: Platform.isWindows ? 'POSIX-only shell' : null);

  test('timeout returns a timeout record, not null', () async {
    const runner = ProcessRunner(timeout: Duration(milliseconds: 200));
    final record = await runner.runRecorded('sleep', const ['5']);
    expect(record.outcome, ProcessOutcome.timeout);
    expect(record.exitCode, isNull);
    expect(record.stdout, isNull);
  }, skip: Platform.isWindows ? 'POSIX-only sleep' : null);

  test('startFailed record for a missing binary', () async {
    const runner = ProcessRunner();
    final record = await runner.runRecorded(
      'definitely-missing-binary-xyz',
      const [],
    );
    expect(record.outcome, ProcessOutcome.startFailed);
    expect(record.error, isNotNull);
  });

  test('run/runDetailed keep their legacy behavior', () async {
    const runner = ProcessRunner();
    expect(await runner.run('true', const []), '');
    expect(await runner.run('definitely-missing-binary-xyz', const []), isNull);
    final detailed = await runner.runDetailed('/bin/sh', ['-c', 'exit 3']);
    expect(detailed?.exitCode, 3);
  }, skip: Platform.isWindows ? 'POSIX-only shell' : null);

  test(
    'stdoutHead is truncated to 400 characters, full stdout preserved',
    () async {
      const runner = ProcessRunner();
      // awk, not /bin/sh brace expansion: {1..1000} is bash-only and CI's
      // /bin/sh is dash, which would print the literal word.
      final record = await runner.runRecorded('/bin/sh', [
        '-c',
        """awk 'BEGIN { for (i = 0; i < 1000; i++) printf "y" }'""",
      ]);
      expect(record.stdoutHead.length, 400);
      expect(record.stdout?.length, 1000);
    },
    skip: Platform.isWindows ? 'POSIX-only shell' : null,
  );

  test('extra environment reaches the spawned process', () async {
    const runner = ProcessRunner(environment: {'DIAG_TEST_ENV': 'yes-42'});
    final record = await runner.runRecorded(
      Platform.isWindows ? 'cmd.exe' : '/usr/bin/env',
      Platform.isWindows ? const ['/c', 'set'] : const [],
    );
    expect(record.outcome, ProcessOutcome.ok);
    expect(record.stdout, contains('DIAG_TEST_ENV=yes-42'));
  });
}
