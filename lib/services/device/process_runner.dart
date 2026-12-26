import 'dart:async';
import 'dart:convert';
import 'dart:io';

/// Injectable thin wrapper over blocking process calls, so every source is
/// testable without spawning real processes and every call carries a
/// timeout (the navigation spec: no blocking calls without a deadline).
class ProcessRunner {
  const ProcessRunner({
    this.timeout = const Duration(seconds: 5),
    this.observer,
    this.environment = const {},
  });

  final Duration timeout;

  /// Called with a [ProcessRunRecord] for every [runRecorded] invocation —
  /// the structured log tap (device command journal). Never throws into the
  /// caller: wrap observer errors at the call site.
  final void Function(ProcessRunRecord record)? observer;

  /// Extra environment variables merged over the parent environment for
  /// every spawned process. The adb client needs
  /// `ADB_SERVER_SOCKET=tcp:127.0.0.1:5037` under the macOS sandbox: the
  /// default `tcp:5037` resolves through `localhost`, which the sandbox
  /// refuses to resolve, so adb believes no server runs and tries (and
  /// fails) to fork its own.
  final Map<String, String> environment;

  bool _isAdb(String executable) =>
      executable.endsWith('adb.exe') ||
      executable == 'adb' ||
      executable.endsWith('/adb');

  /// Full child environment map. For adb calls `includeParentEnvironment`
  /// is false and `ADB_SERVER_SOCKET` is genuinely REMOVED from the map:
  /// adb checks `getenv(...) != nullptr`, so passing an empty string sets
  /// an empty socket spec («cannot connect to daemon at : unknown socket
  /// specification») instead of clearing it.
  Map<String, String>? _envFor(String executable, List<String> arguments) {
    if (!_isAdb(executable)) return environment;
    return buildAdbChildEnvironment(
      arguments,
      environment,
      Platform.environment,
      isMacOS: Platform.isMacOS,
    );
  }

  bool _includeParentEnv(String executable) => !_isAdb(executable);

  /// Runs [executable] with [arguments]; returns stdout, or null when the
  /// binary is missing, times out or exits non-zero. Failures are reported
  /// through [onError] instead of thrown — detection must degrade, not die.
  Future<String?> run(
    String executable,
    List<String> arguments, {
    void Function(Object error)? onError,
  }) async {
    final result = await runDetailed(executable, arguments, onError: onError);
    return result?.exitCode == 0 ? result?.stdout : null;
  }

  /// Full variant: exposes the exit code and stderr (e.g. pairing/trust
  /// failures of ideviceinfo come back as a non-zero exit with an error
  /// message instead of an empty stdout).
  Future<ProcessResultInfo?> runDetailed(
    String executable,
    List<String> arguments, {
    void Function(Object error)? onError,
  }) async {
    try {
      final result = await Process.run(
        executable,
        arguments,
        environment: _envFor(executable, arguments),
        includeParentEnvironment: _includeParentEnv(executable),
        stdoutEncoding: utf8,
        stderrEncoding: utf8,
      ).timeout(timeout);
      return ProcessResultInfo(
        stdout: result.stdout.toString(),
        stderr: result.stderr.toString(),
        exitCode: result.exitCode,
      );
    } on TimeoutException catch (error) {
      onError?.call(error);
      return null;
    } on ProcessException catch (error) {
      // Missing binary — the most common case (adb not installed etc.).
      onError?.call(error);
      return null;
    } on Object catch (error) {
      onError?.call(error);
      return null;
    }
  }

  /// Like [run] but never loses the reason: a timeout or a start failure
  /// still returns a [ProcessRunRecord] carrying the [ProcessOutcome].
  Future<ProcessRunRecord> runRecorded(
    String executable,
    List<String> arguments,
  ) async {
    final started = DateTime.now();
    ProcessRunRecord record;
    try {
      final result = await Process.run(
        executable,
        arguments,
        environment: _envFor(executable, arguments),
        includeParentEnvironment: _includeParentEnv(executable),
        stdoutEncoding: utf8,
        stderrEncoding: utf8,
      ).timeout(timeout);
      final durationMs = DateTime.now().difference(started).inMilliseconds;
      record = ProcessRunRecord(
        executable: executable,
        arguments: arguments,
        outcome: result.exitCode == 0
            ? ProcessOutcome.ok
            : ProcessOutcome.nonZeroExit,
        exitCode: result.exitCode,
        durationMs: durationMs,
        stdoutHead: _head(result.stdout.toString()),
        stderrHead: _head(result.stderr.toString()),
        stdout: result.stdout.toString(),
      );
    } on TimeoutException catch (error) {
      record = ProcessRunRecord(
        executable: executable,
        arguments: arguments,
        outcome: ProcessOutcome.timeout,
        durationMs: DateTime.now().difference(started).inMilliseconds,
        error: error.message == null || error.message!.isEmpty
            ? 'timeout'
            : error.message,
      );
    } on ProcessException catch (error) {
      record = ProcessRunRecord(
        executable: executable,
        arguments: arguments,
        outcome: ProcessOutcome.startFailed,
        durationMs: DateTime.now().difference(started).inMilliseconds,
        error: error.message,
      );
    } on Object catch (error) {
      record = ProcessRunRecord(
        executable: executable,
        arguments: arguments,
        outcome: ProcessOutcome.startFailed,
        durationMs: DateTime.now().difference(started).inMilliseconds,
        error: error.toString(),
      );
    }
    observer?.call(record);
    return record;
  }
}

/// Pure full-environment rule for spawning an adb client.
///
/// * Windows/Linux: `ADB_SERVER_SOCKET` is removed completely so adb uses
///   its native local `tcp:5037` default and can start the local daemon.
/// * macOS: non-lifecycle client calls keep the explicit numeric loopback
///   socket (`tcp:127.0.0.1:5037`, passed via [extraEnvironment]); lifecycle
///   verbs (`start-server`/`kill-server`) remove the key so the daemon starts
///   locally and is never mistaken for a remote host.
Map<String, String> buildAdbChildEnvironment(
  List<String> arguments,
  Map<String, String> extraEnvironment,
  Map<String, String> parentEnvironment, {
  required bool isMacOS,
}) {
  final env = <String, String>{...parentEnvironment, ...extraEnvironment};
  final first = arguments.isEmpty ? '' : arguments.first;
  final isLifecycle = first == 'start-server' || first == 'kill-server';
  if (isLifecycle || !isMacOS) {
    env.removeWhere((key, _) => key.toUpperCase() == 'ADB_SERVER_SOCKET');
  }
  return env;
}

String _head(String text) {
  final trimmed = text.trim();
  return trimmed.length <= ProcessRunRecord.headLength
      ? trimmed
      : trimmed.substring(0, ProcessRunRecord.headLength);
}

/// Why a recorded process run ended the way it did.
enum ProcessOutcome { ok, timeout, startFailed, nonZeroExit }

/// Structured outcome of one process run, with bounded stdout/stderr heads
/// (logs stay readable: the first 400 characters only).
class ProcessRunRecord {
  const ProcessRunRecord({
    required this.executable,
    required this.arguments,
    required this.outcome,
    this.exitCode,
    required this.durationMs,
    this.stdoutHead = '',
    this.stderrHead = '',
    this.error,
    this.stdout,
  });

  final String executable;
  final List<String> arguments;
  final ProcessOutcome outcome;
  final int? exitCode;
  final int durationMs;
  final String stdoutHead;
  final String stderrHead;
  final String? error;

  /// Full stdout when the process actually ran (null on timeout/start
  /// failure). [stdoutHead] is the 400-char log excerpt; consumers that
  /// parse the output (device providers) read this instead.
  final String? stdout;

  static const int headLength = 400;

  @override
  String toString() =>
      '$executable ${arguments.join(' ')} -> ${outcome.name}'
      '${exitCode == null ? '' : ' $exitCode'} ($durationMs ms)';
}

/// stdout/stderr/exitCode triple of a finished process.
class ProcessResultInfo {
  const ProcessResultInfo({
    required this.stdout,
    required this.stderr,
    required this.exitCode,
  });

  final String stdout;
  final String stderr;
  final int exitCode;
}

class ProcessFailure implements Exception {
  ProcessFailure(this.executable, this.exitCode, this.stderr);

  final String executable;
  final int exitCode;
  final String stderr;

  @override
  String toString() =>
      '$executable exited $exitCode: ${stderr.trim().substringSafe(200)}';
}

extension _SafeSubstring on String {
  String substringSafe(int max) =>
      length <= max ? this : '${substring(0, max)}…';
}
