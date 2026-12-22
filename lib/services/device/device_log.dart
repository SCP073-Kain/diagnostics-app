import 'dart:async';

import 'package:flutter/foundation.dart';

import '../../core/app_logger.dart';
import 'adb_source.dart';
import 'process_runner.dart';

/// Ring-buffer journal of the device commands the app runs (adb shell,
/// ideviceinfo, …), one masked line per invocation. Feeds the diagnostics
/// report; an attached [AppLogger] duplicates entries into a file.
class DeviceLog {
  DeviceLog({this.maxLines = 500, this.sink});

  static final DeviceLog instance = DeviceLog();

  /// Maximum buffered lines (oldest are dropped).
  final int maxLines;

  /// Optional external destination for every recorded line.
  void Function(String line)? sink;

  final List<String> _lines = [];
  AppLogger? _logger;

  /// Duplicates every entry into `<directory>/<fileName>` via [AppLogger]
  /// (rotating file writer). Failures inside the logger are swallowed
  /// there — logging stays best-effort.
  void attach(AppLogger logger) => _logger = logger;

  /// One masked line per run:
  /// `2026-12-20T21:00:00.000 adb -s AE3U••••2931 shell dumpsys battery
  /// -> exit 0 (123 ms) stdout: "…" stderr: "…"`
  void record(ProcessRunRecord r) {
    // Defensive re-clip: records built by hand (tests) may exceed the head.
    final stdout = _clip(r.stdoutHead);
    final stderr = _clip(r.stderrHead);
    final line =
        '${DateTime.now().toIso8601String()} '
        '${_maskArguments(r.executable, r.arguments)} '
        '-> ${_verdict(r)} (${r.durationMs} ms)'
        '${stdout.isEmpty ? '' : ' stdout: "$stdout"'}'
        '${stderr.isEmpty ? '' : ' stderr: "$stderr"'}'
        '${r.error == null ? '' : ' error: "${r.error}"'}';
    _lines.add(line);
    while (_lines.length > maxLines) {
      _lines.removeAt(0);
    }
    final target = sink;
    if (target != null) target(line);
    unawaited(_logger?.info(line));
  }

  /// A structured, non-command event (probe install/uninstall lifecycle,
  /// residue detection). Same masking rules do not apply — callers keep
  /// serials out of the message themselves.
  void event(String message) {
    final line = '${DateTime.now().toIso8601String()} $message';
    _lines.add(line);
    while (_lines.length > maxLines) {
      _lines.removeAt(0);
    }
    final target = sink;
    if (target != null) target(line);
    unawaited(_logger?.info(line));
  }

  /// Newest-first snapshot of the buffered lines, capped at [max].
  List<String> lines({int max = 500}) {
    final count = max < _lines.length ? max : _lines.length;
    return List.of(_lines.reversed.take(count));
  }

  @visibleForTesting
  void clear() => _lines.clear();

  static String _clip(String text) => text.length <= ProcessRunRecord.headLength
      ? text
      : text.substring(0, ProcessRunRecord.headLength);

  String _verdict(ProcessRunRecord r) => switch (r.outcome) {
    ProcessOutcome.ok => 'exit 0',
    ProcessOutcome.nonZeroExit => 'exit ${r.exitCode ?? '?'}',
    ProcessOutcome.timeout => 'timeout',
    ProcessOutcome.startFailed =>
      'start failed'
          '${r.error == null ? '' : ': ${r.error}'}',
  };

  /// Masks serials: any argument that follows `-s` directly is treated as a
  /// device serial and masked like [AdbDeviceLine.maskSerial].
  String _maskArguments(String executable, List<String> arguments) {
    final masked = <String>[];
    for (var i = 0; i < arguments.length; i++) {
      masked.add(
        i > 0 && arguments[i - 1] == '-s'
            ? AdbDeviceLine.maskSerial(arguments[i])
            : arguments[i],
      );
    }
    return [executable, ...masked].join(' ');
  }
}
