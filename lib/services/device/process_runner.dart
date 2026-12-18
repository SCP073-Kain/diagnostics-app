import 'dart:async';
import 'dart:io';

/// Injectable thin wrapper over blocking process calls, so every source is
/// testable without spawning real processes and every call carries a
/// timeout (the navigation spec: no blocking calls without a deadline).
class ProcessRunner {
  const ProcessRunner({this.timeout = const Duration(seconds: 5)});

  final Duration timeout;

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
      final result = await Process.run(executable, arguments).timeout(timeout);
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
