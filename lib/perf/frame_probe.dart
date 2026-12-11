import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/scheduler.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Compile-time switch for the on-device frame probe.
///
/// Enable it only for measurement builds:
///
/// ```sh
/// flutter build apk --profile --dart-define=PERF_PROBE=true
/// ```
///
/// The flag defaults to `false`, so release and store builds tree-shake the
/// whole probe away.
const bool kPerfProbeEnabled = bool.fromEnvironment('PERF_PROBE');

/// Records real [FrameTiming] values on the device and stores them in
/// `SharedPreferences`.
///
/// The probe exists because DevTools and `flutter run --profile` need the Dart
/// VM service, which some Android ROMs hide from `adb logcat`. Frame timings do
/// not need the VM service: the engine reports them to the app itself, so the
/// probe works on such devices and yields the same build/raster split that the
/// DevTools frame chart shows.
class FrameProbe {
  FrameProbe._();

  static const String storageKey = 'diag_perf_frames_v1';
  static const int _maxSamples = 30000;
  static const Duration _flushDelay = Duration(seconds: 2);

  static final List<Map<String, Object?>> _samples = [];
  static TimingsCallback? _callback;
  static Timer? _flushTimer;
  static bool _dirty = false;

  static bool get isRunning => _callback != null;

  /// Starts collecting frame timings. Safe to call more than once.
  static void start() {
    if (!kPerfProbeEnabled || isRunning) return;
    _callback = (List<FrameTiming> timings) {
      if (_samples.length >= _maxSamples) return;
      final stamp = DateTime.now().millisecondsSinceEpoch;
      for (final timing in timings) {
        _samples.add({
          't': stamp,
          'b': _microsToMs(timing.buildDuration),
          'r': _microsToMs(timing.rasterDuration),
          's': _microsToMs(timing.totalSpan),
        });
      }
      _dirty = true;
      _scheduleFlush();
    };
    SchedulerBinding.instance.addTimingsCallback(_callback!);
  }

  /// Stops collecting and flushes the report.
  static Future<void> stop() async {
    final callback = _callback;
    if (callback == null) return;
    SchedulerBinding.instance.removeTimingsCallback(callback);
    _callback = null;
    await flush();
  }

  /// Drops collected samples (used when starting a new measurement pass).
  static Future<void> reset() async {
    _samples.clear();
    _dirty = true;
    await flush();
  }

  /// Writes the collected samples to `SharedPreferences`.
  static Future<void> flush() async {
    _flushTimer?.cancel();
    _flushTimer = null;
    if (!_dirty) return;
    _dirty = false;
    try {
      final preferences = await SharedPreferences.getInstance();
      await preferences.setString(storageKey, jsonEncode(_samples));
    } on Object catch (error) {
      debugPrint('FrameProbe: не удалось сохранить отчёт ($error)');
    }
  }

  static void _scheduleFlush() {
    _flushTimer ??= Timer(_flushDelay, () {
      _flushTimer = null;
      unawaited(flush());
    });
  }

  static double _microsToMs(Duration value) =>
      (value.inMicroseconds / 100) / 10;
}
