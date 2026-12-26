import 'package:flutter/foundation.dart';

/// What a GPU reading actually measures. Frequency is never disguised as load.
enum GpuLoadKind { utilization, frequency, frameStats, unavailable }

extension GpuLoadKindWire on GpuLoadKind {
  /// Spec wire spelling (`frame_stats`).
  String get wireName => switch (this) {
    GpuLoadKind.utilization => 'utilization',
    GpuLoadKind.frequency => 'frequency',
    GpuLoadKind.frameStats => 'frame_stats',
    GpuLoadKind.unavailable => 'unavailable',
  };
}

/// One GPU reading from the modular source chain:
/// [value] is % for [GpuLoadKind.utilization], MHz for [GpuLoadKind.frequency],
/// and janky-frame % for [GpuLoadKind.frameStats] (null for unavailable).
@immutable
class GpuLoadReading {
  const GpuLoadReading({
    required this.kind,
    required this.value,
    required this.source,
    required this.timestamp,
    this.reason,
    this.extra = const {},
  });

  final double? value;
  final GpuLoadKind kind;

  /// Which source produced (or attempted) the reading — e.g.
  /// `sysfs:adreno:gpubusy`, `perfetto:power/gpu_frequency`, `gfxinfo:<pkg>`,
  /// prefixed `root:` only when root was used as an extra source.
  final String source;

  /// Reason when unavailable — or the note explaining non-utilization kinds
  /// («нагрузка недоступна» for frequency, frame-stats caveat, etc.).
  final String? reason;
  final DateTime timestamp;

  /// Supplementary numbers (frame percentiles in ms, missed vsync, etc.).
  final Map<String, num> extra;

  GpuLoadReading copyWith({
    GpuLoadKind? kind,
    double? value,
    String? source,
    String? reason,
    DateTime? timestamp,
    Map<String, num>? extra,
  }) => GpuLoadReading(
    kind: kind ?? this.kind,
    value: value ?? this.value,
    source: source ?? this.source,
    reason: reason ?? this.reason,
    timestamp: timestamp ?? this.timestamp,
    extra: extra ?? this.extra,
  );

  @override
  bool operator ==(Object other) =>
      other is GpuLoadReading &&
      other.kind == kind &&
      other.value == value &&
      other.source == source &&
      other.reason == reason &&
      other.timestamp == timestamp;

  @override
  int get hashCode => Object.hash(kind, value, source, reason, timestamp);

  @override
  String toString() =>
      'GpuLoadReading(kind=${kind.wireName}, value=$value, source=$source'
      '${reason != null ? ', reason=$reason' : ''})';
}
