/// The Android battery probe: a throwaway APK the desktop installs over adb,
/// runs, reads a JSON report from and uninstalls right away (the probe never
/// stays on the customer's phone).
///
/// The probe logs one JSON object to logcat under the tag
/// `BATTERY_PROBE` (with a file fallback in its own external dir). This
/// file owns the contract: the [BatteryProbeReport] model, the logcat
/// parser and the merge into [DeviceStats] where probe values take
/// priority over dumpsys/sysfs.
library;

import 'dart:convert';

import '../../models/device.dart';

/// Package id of the probe APK (one source of truth for adb commands).
const String kBatteryProbePackage = 'com.diagnostics.batteryprobe';

/// logcat tag the probe prints its JSON report under.
const String kBatteryProbeLogTag = 'BATTERY_PROBE';

/// Probe version the desktop expects; a mismatch forces a reinstall.
const String kBatteryProbeVersion = '1.0.0';

/// Parsed probe JSON. Every sensor value is nullable — the probe reports
/// `null` plus a reason for anything the device would not give, and this
/// side never invents a number.
class BatteryProbeReport {
  const BatteryProbeReport({
    required this.probeVersion,
    required this.deviceSerial,
    required this.capturedAtMs,
    required this.values,
    required this.estimates,
    required this.reasons,
  });

  /// Probe build that produced the report (rejection when it does not match
  /// [kBatteryProbeVersion] — stale probe formats must not silently merge).
  final String probeVersion;

  /// Serial the probe could read from itself (null when the OS withheld
  /// it); desktop-side serial handling does not rely on this.
  final String? deviceSerial;

  /// Device-side capture timestamp (epoch ms).
  final int? capturedAtMs;

  /// Field name → value (int/double/String/bool/null), exactly the
  /// contract of the probe's `values` object.
  final Map<String, Object?> values;

  /// Value keys that are DERIVED ESTIMATES (e.g. full charge capacity from
  /// charge_counter / capacity). The UI must present them as «оценка».
  final Set<String> estimates;

  /// Value key → machine reason why the value is null
  /// (`EXTRA_MISSING`, `PROPERTY_UNSUPPORTED`, `REFLECTION_UNAVAILABLE`,
  /// `READ_FAILED`).
  final Map<String, String> reasons;

  Object? value(String key) => values[key];

  int? intValue(String key) {
    final v = values[key];
    return v is int ? v : (v is num ? v.toInt() : null);
  }

  double? doubleValue(String key) {
    final v = values[key];
    if (v is num) return v.toDouble();
    return null;
  }

  String? stringValue(String key) {
    final v = values[key];
    return v is String && v.isNotEmpty ? v : null;
  }

  /// True when [key] is a derived estimate AND carries a value.
  bool isEstimate(String key) =>
      estimates.contains(key) && values[key] != null;
}

/// Parses the probe output. Public for tests.
abstract final class BatteryProbeParser {
  /// Parses one JSON object exactly as the probe prints it. Returns null on
  /// anything that is not a well-formed report (garbage never merges).
  static BatteryProbeReport? parseJson(String? json) {
    if (json == null) return null;
    final trimmed = json.trim();
    if (!trimmed.startsWith('{') || !trimmed.endsWith('}')) return null;
    final Object? decoded;
    try {
      decoded = jsonDecode(trimmed);
    } on FormatException {
      return null;
    } on Object {
      return null;
    }
    if (decoded is! Map<String, Object?>) return null;
    final values = _mapOf(decoded['values']);
    if (values == null) return null;
    return BatteryProbeReport(
      probeVersion: decoded['probeVersion'] is String
          ? decoded['probeVersion'] as String
          : '',
      deviceSerial: decoded['deviceSerial'] is String
          ? decoded['deviceSerial'] as String
          : null,
      capturedAtMs: decoded['capturedAtMs'] is int
          ? decoded['capturedAtMs'] as int
          : null,
      values: values,
      estimates: {
        for (final entry in _listOf(decoded['estimates']))
          if (entry is String) entry,
      },
      reasons: _mapOf(decoded['reasons'])?.cast<String, String>() ?? const {},
    );
  }

  /// Reassembles the JSON from `adb logcat -d -s BATTERY_PROBE` output.
  ///
  /// Logcat prefixes every line with a header
  /// (`12-22 14:00:00.123  1234  1234 I BATTERY_PROBE: …`). A short report
  /// is a single line; a long one is split into chunks whose payload starts
  /// with `#i/n#` — consecutive chunk lines of the same total are joined in
  /// order. Returns null when no complete JSON is found.
  static BatteryProbeReport? parseLogcat(String? stdout) {
    if (stdout == null) return null;
    final payloads = <String>[];
    // Chunk assembly: index → parts by position.
    final chunkTotals = <int, Map<int, String>>{};
    for (final rawLine in stdout.split('\n')) {
      final payload = _payloadOf(rawLine);
      if (payload == null || payload.isEmpty) continue;
      final chunk = RegExp(r'^#(\d+)/(\d+)#').firstMatch(payload);
      if (chunk == null) {
        payloads.add(payload);
      } else {
        final total = int.tryParse(chunk.group(2)!);
        final index = int.tryParse(chunk.group(1)!);
        if (total == null || index == null || index < 1 || index > total) {
          continue;
        }
        chunkTotals
            .putIfAbsent(total, () => <int, String>{})[index] =
            payload.substring(chunk.end);
      }
    }
    for (final entry in chunkTotals.entries) {
      final total = entry.key;
      final parts = entry.value;
      if (parts.length != total) continue;
      payloads.add([for (var i = 1; i <= total; i++) parts[i]!].join());
    }
    for (final payload in payloads) {
      final report = parseJson(payload);
      if (report != null) return report;
    }
    return null;
  }

  /// Strips the logcat header, keeping the payload after
  /// `BATTERY_PROBE: `.
  static String? _payloadOf(String line) {
    final trimmed = line.trim();
    if (trimmed.isEmpty) return null;
    final tagIndex = trimmed.indexOf('$kBatteryProbeLogTag: ');
    if (tagIndex < 0) return null;
    return trimmed.substring(tagIndex + kBatteryProbeLogTag.length + 2);
  }

  static Map<String, Object?>? _mapOf(Object? value) =>
      value is Map<String, Object?> ? value : null;

  static List<Object?> _listOf(Object? value) =>
      value is List<Object?> ? value : const [];
}

/// Battery status names from the `BatteryManager` int indexes.
String? batteryStatusName(int? index) => switch (index) {
  1 => 'unknown',
  2 => 'charging',
  3 => 'discharging',
  4 => 'not charging',
  5 => 'full',
  _ => null,
};

/// Battery health names from the `BatteryManager` int indexes.
String? batteryHealthName(int? index) => switch (index) {
  1 => 'unknown',
  2 => 'good',
  3 => 'overheat',
  4 => 'dead',
  5 => 'overvoltage',
  6 => 'failure',
  7 => 'cold',
  _ => null,
};

/// Probe-first merge into a stats snapshot: every non-null probe battery
/// value REPLACES the dumpsys/sysfs one, provenance names the probe as the
/// source (the UI shows it in the value tooltip). Base sources stay as the
/// fallback for whatever the probe could not read (design capacity, RAM,
/// storage, network — the probe does not touch those).
DeviceStats mergeProbeStats(DeviceStats? base, BatteryProbeReport report) {
  final v = report.values;
  final estimates = report.estimates;
  int? intOf(String key) {
    final raw = v[key];
    if (raw is int) return raw;
    if (raw is num) return raw.toInt();
    return null;
  }

  double? doubleOf(String key) {
    final raw = v[key];
    return raw is num ? raw.toDouble() : null;
  }

  String probeSource(String key) => estimates.contains(key)
      ? 'зонд батареи (оценка)'
      : 'зонд батареи (BATTERY_PROBE)';

  final level = intOf('levelPct');
  final temperature = doubleOf('temperatureC');
  final voltageV = doubleOf('voltageV');
  final statusIndex = intOf('status');
  final healthIndex = intOf('health');
  final plugged = intOf('plugged');
  final cycleCount = intOf('cycleCount');
  final soh = intOf('stateOfHealthPct');
  final chargeCounter = intOf('chargeCounterUah');
  final estimatedFull = intOf('estimatedFullChargeMah');
  final currentNow = intOf('currentNowUa');

  // Wear: the probe's own state-of-health beats every derived estimate —
  // and unlike charge_full/charge_full_design it is a measured figure.
  final wear = soh == null ? base?.batteryWearPercent : 100 - soh;

  final provenance = <String, FieldProvenance>{...?base?.provenance};
  void overrideProvenance(String key, String source) =>
      provenance[key] = FieldProvenance(source);

  if (level != null) overrideProvenance('batteryLevel', probeSource('levelPct'));
  if (temperature != null) {
    overrideProvenance('batteryTemperatureC', probeSource('temperatureC'));
  }
  if (voltageV != null) {
    overrideProvenance('batteryVoltageMv', probeSource('voltageV'));
  }
  if (statusIndex != null) overrideProvenance('chargeStatus', probeSource('status'));
  if (healthIndex != null) overrideProvenance('batteryHealth', probeSource('health'));
  if (plugged != null) overrideProvenance('charging', probeSource('plugged'));
  if (cycleCount != null) {
    overrideProvenance('batteryCycles', probeSource('cycleCount'));
  }
  if (soh != null) {
    overrideProvenance('batteryWearPercent', probeSource('stateOfHealthPct'));
  }
  if (chargeCounter != null) {
    overrideProvenance('batteryCapacityMah', probeSource('chargeCounterUah'));
  }
  if (currentNow != null) {
    overrideProvenance('batteryCurrentMa', probeSource('currentNowUa'));
  }
  if (estimatedFull != null) {
    overrideProvenance(
      'batteryFullChargeCapacityMah',
      probeSource('estimatedFullChargeMah'),
    );
  }

  return DeviceStats(
    model: base?.model,
    manufacturer: base?.manufacturer,
    osVersion: base?.osVersion,
    osSdk: base?.osSdk,
    batteryLevel: level ?? base?.batteryLevel,
    batteryHealth:
        batteryHealthName(healthIndex) ?? base?.batteryHealth,
    batteryTemperatureC: temperature ?? base?.batteryTemperatureC,
    batteryCycles: cycleCount ?? base?.batteryCycles,
    // The counter is the CURRENT charge (µAh); the estimate of the FULL
    // capacity replaces charge_full only when the probe derived it.
    batteryCapacityMah: chargeCounter != null
        ? chargeCounter ~/ 1000
        : base?.batteryCapacityMah,
    charging: plugged == null ? base?.charging : plugged != 0,
    chargeStatus:
        batteryStatusName(statusIndex) ?? base?.chargeStatus,
    batteryVoltageMv: voltageV != null ? (voltageV * 1000).round()
        : base?.batteryVoltageMv,
    batteryCurrentMa: currentNow != null
        ? currentNow ~/ 1000
        : base?.batteryCurrentMa,
    batteryDesignCapacityMah: base?.batteryDesignCapacityMah,
    batteryFullChargeCapacityMah:
        estimatedFull ?? base?.batteryFullChargeCapacityMah,
    batteryWearPercent: wear?.toDouble(),
    imei: base?.imei,
    meid: base?.meid,
    wifiMac: base?.wifiMac,
    bluetoothMac: base?.bluetoothMac,
    deviceSerial: base?.deviceSerial,
    ramTotalKb: base?.ramTotalKb,
    ramAvailableKb: base?.ramAvailableKb,
    storageTotalBytes: base?.storageTotalBytes,
    storageFreeBytes: base?.storageFreeBytes,
    wifiEnabled: base?.wifiEnabled,
    wifiSsid: base?.wifiSsid,
    wifiIp: base?.wifiIp,
    uptimeSeconds: base?.uptimeSeconds,
    capabilities: base?.capabilities ?? const [],
    unavailable: base?.unavailable ?? const {},
    provenance: provenance,
  );
}
