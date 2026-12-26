import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:phone_intake_flutter/services/device/adb_binary.dart';
import 'package:phone_intake_flutter/services/device/process_runner.dart';

/// Base fake: every member fails loudly unless overridden.
class _FakeRunner implements ProcessRunner {
  @override
  void Function(ProcessRunRecord record)? get observer => null;
  @override
  Map<String, String> get environment => const {};

  @override
  Future<ProcessRunRecord> runRecorded(
    String executable,
    List<String> arguments,
  ) => Future.error(StateError('runRecorded not expected in this test'));

  const _FakeRunner();

  @override
  Duration get timeout => const Duration(seconds: 5);

  @override
  Future<String?> run(
    String executable,
    List<String> arguments, {
    void Function(Object error)? onError,
  }) => Future.error(StateError('PATH probe must not be called'));

  @override
  Future<ProcessResultInfo?> runDetailed(
    String executable,
    List<String> arguments, {
    void Function(Object error)? onError,
  }) => Future.error(StateError('PATH probe must not be called'));
}

/// Runner whose PATH probe always succeeds (`adb version` answers).
class _OkRunner extends _FakeRunner {
  const _OkRunner();

  @override
  Future<String?> run(
    String executable,
    List<String> arguments, {
    void Function(Object error)? onError,
  }) async => 'ok';

  @override
  Future<ProcessResultInfo?> runDetailed(
    String executable,
    List<String> arguments, {
    void Function(Object error)? onError,
  }) async => const ProcessResultInfo(stdout: 'ok', stderr: '', exitCode: 0);
}

/// Runner whose PATH probe always fails (binary missing).
class _FailingRunner extends _FakeRunner {
  const _FailingRunner();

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

void main() {
  test('bundle candidate wins and no PATH probe runs', () async {
    final dir = await Directory.systemTemp.createTemp('adb_binary_test');
    addTearDown(() => dir.delete(recursive: true));
    final adb = File('${dir.path}/adb')..writeAsStringSync('#!/bin/sh\n');
    final resolver = AdbBinaryResolver(
      bundleCandidates: [adb.path],
      runner: const _FakeRunner(),
    );
    expect(await resolver.resolve(), adb.path);
    expect(resolver.resolvedFrom, 'bundle');
    expect(resolver.lastPath, adb.path);
  });

  test('sdk candidate is used when the bundle is empty', () async {
    final dir = await Directory.systemTemp.createTemp('adb_binary_test');
    addTearDown(() => dir.delete(recursive: true));
    final name = Platform.isWindows ? 'adb.exe' : 'adb';
    final adb = File('${dir.path}/platform-tools/$name')
      ..parent.createSync(recursive: true)
      ..writeAsStringSync('#!/bin/sh\n');
    final resolver = AdbBinaryResolver(
      bundleCandidates: const [],
      sdkRoot: dir.path,
      runner: const _FakeRunner(),
    );
    expect(await resolver.resolve(), adb.path);
    expect(resolver.resolvedFrom, 'sdk');
  });

  test('PATH probe answers with the bare name', () async {
    final name = Platform.isWindows ? 'adb.exe' : 'adb';
    final resolver = AdbBinaryResolver(
      bundleCandidates: const [],
      sdkRoot: null,
      home: null,
      runner: const _OkRunner(),
    );
    expect(await resolver.resolve(), name);
    expect(resolver.resolvedFrom, 'path');
    expect(resolver.lastPath, name);
  });

  test('nothing found → null', () async {
    final resolver = AdbBinaryResolver(
      bundleCandidates: const [],
      sdkRoot: null,
      home: null,
      runner: const _FailingRunner(),
    );
    expect(await resolver.resolve(), isNull);
    expect(resolver.resolvedFrom, isNull);
  });

  test(
    'negative result is not cached: a later resolve() finds the tool',
    () async {
      final dir = await Directory.systemTemp.createTemp('adb_binary_test');
      addTearDown(() => dir.delete(recursive: true));
      final adb = File('${dir.path}/adb');
      final resolver = AdbBinaryResolver(
        bundleCandidates: [adb.path],
        sdkRoot: null,
        home: null,
        runner: const _FailingRunner(),
      );
      expect(await resolver.resolve(), isNull);
      adb.writeAsStringSync('#!/bin/sh\n');
      expect(await resolver.resolve(), adb.path);
    },
  );
}
