import 'dart:async';

import 'package:flutter/foundation.dart';

import '../idevicerestore_client.dart';
import '../process_runner.dart';
import 'restore_models.dart';

/// Operational phases in restore order, so a late tool line can never
/// regress the stage (monotonic progression).
const List<RestorePhase> _operationOrder = [
  RestorePhase.preparing,
  RestorePhase.downloading,
  RestorePhase.verifying,
  RestorePhase.enteringRecovery,
  RestorePhase.extracting,
  RestorePhase.restoring,
  RestorePhase.updatingBaseband,
  RestorePhase.finishing,
];

/// State machine of one firmware restore, driven by the external
/// `idevicerestore` process. The UI renders strictly from this notifier:
/// stage, percent, expandable log tail, cancel availability (only on safe
/// stages) and the typed failure — never the raw tool output.
class RestoreController extends ChangeNotifier {
  RestoreController({required this.udid, ProcessRunner? runner})
    : _runner = runner ?? const ProcessRunner();

  final String? udid;
  final ProcessRunner _runner;

  RestorePhase _phase = RestorePhase.idle;
  int? _percent;
  final List<String> _log = [];
  FirmwareVersion? _latest;
  RestoreFailure? _failure;
  RestoreProcess? _process;
  StreamSubscription<String>? _lineSubscription;

  RestorePhase get phase => _phase;
  int? get percent => _percent;
  FirmwareVersion? get latest => _latest;
  RestoreFailure? get failure => _failure;

  /// Tail of the tool log for the expandable view (bounded).
  List<String> get log => List.unmodifiable(_log);
  bool get canCancel => _phase.canCancel && _process != null;
  bool get critical => _phase.critical;

  /// Spawner injection point: tests script the process stream.
  Future<RestoreProcess> Function({
    required String source,
    required RestoreMode mode,
  })?
  _spawner;

  @visibleForTesting
  void setSpawner(
    Future<RestoreProcess> Function({
      required String source,
      required RestoreMode mode,
    })?
    spawner,
  ) => _spawner = spawner;

  /// Test hook: skips the version query (which needs the real binary) and
  /// arms the state machine at the same point the UI confirms at.
  @visibleForTesting
  void debugArm() => _set(RestorePhase.awaitingConfirm);

  void _set(RestorePhase phase) {
    if (_phase == phase) return;
    _phase = phase;
    notifyListeners();
  }

  void _logLine(String line) {
    _log.add(line);
    if (_log.length > 200) _log.removeRange(0, _log.length - 200);
  }

  /// Queries the version Apple signs now (spec: show only signed ones).
  Future<void> loadLatest() async {
    if (_phase != RestorePhase.idle && !_phase.terminal) return;
    _failure = null;
    _set(RestorePhase.checkingVersion);
    final client = IdeviceRestoreClient(runner: _runner);
    final binary = await client.resolve();
    if (binary == null) {
      _failure = const RestoreFailure(
        RestoreErrorKind.generic,
        detail: 'idevicerestore missing',
      );
      _set(RestorePhase.failed);
      return;
    }
    _latest = await client.latest(udid: udid);
    if (_latest == null) {
      _failure = const RestoreFailure(RestoreErrorKind.networkError);
      _set(RestorePhase.failed);
      return;
    }
    _set(RestorePhase.awaitingConfirm);
  }

  /// Starts the restore after the UI has collected the mode and (for
  /// erase) an explicit confirmation.
  Future<void> start({
    required RestoreMode mode,
    required String source,
  }) async {
    if (_phase != RestorePhase.awaitingConfirm) return;
    _percent = null;
    _log.clear();
    _failure = null;
    _set(RestorePhase.preparing);
    // With an injected spawner (tests) there is no real binary to resolve.
    if (_spawner == null) {
      final client = IdeviceRestoreClient(runner: _runner);
      final binary = await client.resolve();
      if (binary == null) {
        _failure = const RestoreFailure(
          RestoreErrorKind.generic,
          detail: 'idevicerestore missing',
        );
        _set(RestorePhase.failed);
        return;
      }
    }
    final RestoreProcess process;
    try {
      process = _spawner != null
          ? await _spawner!(source: source, mode: mode)
          : await IdeviceRestoreClient(
              runner: _runner,
            ).start(source: source, mode: mode, udid: udid);
    } on Object catch (error) {
      _failure = RestoreFailure(
        RestoreErrorKind.generic,
        detail: error.toString(),
      );
      _set(RestorePhase.failed);
      return;
    }
    _process = process;
    // Only the process exit concludes the run; the stdout stream closing
    // (before/during baseband stages) is not a terminal event.
    _lineSubscription = process.lines.listen(_onLine);
    unawaited(
      process.exitCode.then(_onDone),
    );
  }

  void _onLine(String line) {
    _logLine(line);
    // Error classification runs on the live stream too: idevicerestore
    // sometimes fails while still streaming. Only recognized patterns set
    // a typed failure; unrecognized lines fall back to generic at exit.
    final classified = IdeviceRestoreClient.classifyFailure(line);
    if (classified != null && _failure == null) _failure = classified;
    final progress = IdeviceRestoreClient.parseProgress(line);
    if (progress != null) {
      final (phase, percent) = progress;
      if (percent != null) _percent = percent;
      final current = _operationOrder.indexOf(_phase);
      final next = _operationOrder.indexOf(phase);
      if (next > current) _set(phase);
    }
    notifyListeners();
  }

  void _onDone([int code = 0]) {
    _lineSubscription?.cancel();
    _lineSubscription = null;
    _process = null;
    if (_phase == RestorePhase.cancelled) {
      notifyListeners();
      return;
    }
    if (_failure != null && _phase != RestorePhase.done) {
      _set(RestorePhase.failed);
      return;
    }
    if (code == 0) {
      _percent = 100;
      _set(RestorePhase.done);
    } else {
      _failure ??= RestoreFailure(
          RestoreErrorKind.generic,
          detail: 'exit code $code',
      );
      _set(RestorePhase.failed);
    }
  }

  /// Cancels on safe stages only (spec); a critical stage refuses silently
  /// — the UI keeps the cancel control disabled there.
  bool cancel() {
    if (!canCancel) return false;
    _set(RestorePhase.cancelled);
    _process?.kill();
    return true;
  }

  /// Returns to the configurator after a terminal phase (UI gates this to
  /// done/cancelled/failed only).
  void reset() {
    _percent = null;
    _failure = null;
    _log.clear();
    _set(RestorePhase.idle);
  }

  @override
  void dispose() {
    unawaited(_lineSubscription?.cancel());
    _process?.kill();
    super.dispose();
  }
}
