import 'package:flutter/foundation.dart';

import 'gpu_load.dart';

/// Platform of a device attached over USB or Wi-Fi, as far as it could be
/// confirmed by a protocol-level source (adb, usbmuxd, irecovery). The USB
/// VID alone never sets this — Apple VID accessories are not iPhones.
enum DetectedPlatform { android, ios, unknown }

/// Device boot mode. Normal devices answer adb/lockdown; recovery and DFU
/// devices only answer libirecovery and are the firmware section's scope.
enum DeviceMode { normal, recovery, dfu }

/// How the device is attached, from the source that saw it.
enum DeviceConnection { usb, wifi }

/// The one state the UI must explain, per the navigation spec. Derived from
/// raw source states and cross-matching, never guessed from a single signal.
enum DeviceIssue {
  /// Android: `adb` reports `unauthorized`.
  androidUnauthorized,

  /// Linux: `adb` reports `no permissions` — udev rules needed.
  androidNoPermissions,

  /// Android phone is on USB but adb is silent — debugging is off.
  androidDebuggingDisabled,

  /// iPhone connected but lockdown pairing is not trusted yet.
  iosTrustRequired,

  /// adb/platform tools are not installed at all.
  toolsMissing,
}

/// One attached device in the unified model the whole app consumes. The UI
/// picks icons, colors and available sections strictly from this object.
@immutable
class DeviceIdentity {
  const DeviceIdentity({
    required this.id,
    required this.platform,
    required this.mode,
    required this.connection,
    this.issue,
    this.state,
    this.model,
    this.osVersion,
  });

  /// serial (Android), UDID (iPhone in normal mode) or ECID (recovery/DFU).
  /// Never null: an unconfirmed candidate keeps a synthetic id and is not
  /// shown as a phone without protocol-level confirmation.
  final String id;

  final DetectedPlatform platform;
  final DeviceMode mode;
  final DeviceConnection connection;

  /// The hint the card must show, or null for a fully working device.
  final DeviceIssue? issue;

  /// Raw source state that produced [issue] (`unauthorized`, `offline`,
  /// `no permissions`, …) for logs and the support export.
  final String? state;

  /// Marketing/commercial model when a protocol reported it
  /// (`SM-G960F`, `iPhone15,3`, `D221AP`); null marks «недоступно».
  final String? model;

  /// OS version (`14`, `17.5.1`); null marks «недоступно», never zero.
  final String? osVersion;

  DeviceIdentity copyWith({
    String? id,
    DetectedPlatform? platform,
    DeviceMode? mode,
    DeviceConnection? connection,
    DeviceIssue? issue,
    String? state,
    String? model,
    String? osVersion,
  }) => DeviceIdentity(
    id: id ?? this.id,
    platform: platform ?? this.platform,
    mode: mode ?? this.mode,
    connection: connection ?? this.connection,
    issue: issue ?? this.issue,
    state: state ?? this.state,
    model: model ?? this.model,
    osVersion: osVersion ?? this.osVersion,
  );

  /// Stable identity for diffing two snapshots: platform + id + mode. Two
  /// sources reporting the same physical phone must land on one key.
  String get key => '$platform:$mode:$id';

  @override
  bool operator ==(Object other) =>
      other is DeviceIdentity &&
      other.key == key &&
      other.issue == issue &&
      other.state == state &&
      other.model == model &&
      other.osVersion == osVersion &&
      other.connection == connection;

  @override
  int get hashCode =>
      Object.hash(key, issue, state, model, osVersion, connection);

  @override
  String toString() =>
      'DeviceIdentity(${platform.name}/${mode.name} id=${maskId(id)} '
      'model=$model os=$osVersion issue=${issue?.name} '
      'via=${connection.name})';

  /// Masks identifiers for logs: first 4 and last 4 characters only.
  static String maskId(String id) {
    if (id.length <= 8) return '••••';
    return '${id.substring(0, 4)}••••${id.substring(id.length - 4)}';
  }
}

/// Why one statistics source answered nothing (the UI explains the
/// «недоступно» marker instead of leaving it mute).
enum StatsUnavailableReason {
  /// The adb executable itself was not found (sandboxed bundle lookups too).
  adbNotFound,

  /// The device refuses commands: debugging not authorized yet.
  notAuthorized,

  /// The device state is offline.
  offline,

  /// The command ran into its timeout.
  timeout,

  /// The command exited non-zero.
  commandFailed,

  /// Exit 0 but the parser found nothing the field needs.
  notSupported,

  /// The command process could not be started at all.
  shellUnavailable,

  /// The platform deliberately withholds the value (Android 10+ MAC/IMEI
  /// privacy restrictions) — «ограничено Android 10+», not an error.
  restricted,
}

/// Where a single value came from and how fresh it is.
///
/// The iMazing-style UI shows the source next to the value («получено из
/// IORegistry», «справочное значение»), so provenance travels with the
/// number, never inferred at render time.
@immutable
class FieldProvenance {
  const FieldProvenance(this.source, {this.measuredAt, this.reference = false});

  /// Backend that produced the value, e.g. `ioreg AppleSmartBattery`,
  /// `dumpsys battery`, `sysfs`, `справочник ProductType`.
  final String source;

  /// When the device reported the value; null when unknown (the source does
  /// not carry a timestamp).
  final DateTime? measuredAt;

  /// True for reference values (паспортная ёмкость из справочника) — they
  /// must never be presented as, or used for, a measured wear calculation.
  final bool reference;
}

/// Numeric/statistics payload of one device, filled by a [DeviceProvider].
/// Every field is nullable: «недоступно» is null, never zero — the UI shows
/// the unavailable marker for missing fields (navigation spec).
@immutable
class DeviceStats {
  const DeviceStats({
    this.model,
    this.manufacturer,
    this.osVersion,
    this.osSdk,
    this.batteryLevel,
    this.batteryHealth,
    this.batteryTemperatureC,
    this.batteryCycles,
    this.batteryCapacityMah,
    this.charging,
    this.chargeStatus,
    this.ramTotalKb,
    this.ramAvailableKb,
    this.storageTotalBytes,
    this.storageFreeBytes,
    this.wifiEnabled,
    this.wifiSsid,
    this.wifiIp,
    this.uptimeSeconds,
    this.batteryVoltageMv,
    this.batteryCurrentMa,
    this.batteryDesignCapacityMah,
    this.batteryFullChargeCapacityMah,
    this.batteryWearPercent,
    this.imei,
    this.meid,
    this.wifiMac,
    this.bluetoothMac,
    this.deviceSerial,
    this.capabilities = const [],
    this.unavailable = const {},
    this.provenance = const {},
    this.gpuReading,
  });

  final String? model;
  final String? manufacturer;
  final String? osVersion;
  final String? osSdk;
  final int? batteryLevel;
  final String? batteryHealth;
  final double? batteryTemperatureC;
  final int? batteryCycles;
  final int? batteryCapacityMah;
  final bool? charging;
  final String? chargeStatus;
  final int? ramTotalKb;
  final int? ramAvailableKb;
  final int? storageTotalBytes;
  final int? storageFreeBytes;
  final bool? wifiEnabled;
  final String? wifiSsid;
  final String? wifiIp;
  final int? uptimeSeconds;

  /// Battery pack voltage in millivolts (sysfs voltage_now / ioreg
  /// AppleRawBatteryVoltage). null — «недоступно».
  final int? batteryVoltageMv;

  /// Instant battery current in milliamps, positive while charging
  /// (sysfs current_now / ioreg InstantAmperage). null — «недоступно».
  final int? batteryCurrentMa;

  /// Passport (design) capacity in mAh. Measured from the device when the
  /// platform exposes it; reference values from the ProductType table carry
  /// a `reference` provenance and are never used for wear calculations.
  final int? batteryDesignCapacityMah;

  /// Full-charge capacity in mAh (measured). iOS percentages never land
  /// here — a percent is not a capacity.
  final int? batteryFullChargeCapacityMah;

  /// Estimated wear = fullCharge / design, percent. Computed ONLY from two
  /// measured mAh values; null when either side is missing or reference.
  final double? batteryWearPercent;

  /// Lockdown/AT identification, when the device reports it.
  final String? imei;
  final String? meid;
  final String? wifiMac;
  final String? bluetoothMac;

  /// Serial number as the transport reported it (usbmuxd serial / adb
  /// serial); duplicated here so exports do not depend on DeviceIdentity.
  final String? deviceSerial;

  /// Feature flags the UI uses to enable sub-sections (firmware, logs).
  final List<String> capabilities;

  /// Per-source unavailability reasons, keyed by source name
  /// (`getprop`, `battery`, `meminfo`, `storage`, `wifi`, `uptime`).
  /// Empty when every field resolved.
  final Map<String, StatsUnavailableReason> unavailable;

  /// Provenance of the extended fields, keyed by field name
  /// (`batteryVoltageMv`, `batteryDesignCapacityMah`, `imei`, …). Fields
  /// absent here either have no value or come from a source that carries no
  /// extra metadata.
  final Map<String, FieldProvenance> provenance;
  final GpuLoadReading? gpuReading;

  /// Wear percent from two measured capacities, or null (reference or
  /// missing values never produce a wear number).
  static double? wearPercent(int? fullMah, int? designMah) {
    if (fullMah == null || designMah == null) return null;
    if (fullMah <= 0 || designMah <= 0 || fullMah > designMah) return null;
    return (fullMah * 100 / designMah).clamp(0, 100).toDouble();
  }

  DeviceStats copyWith({
    String? model,
    String? manufacturer,
    String? osVersion,
    String? osSdk,
    int? batteryLevel,
    String? batteryHealth,
    double? batteryTemperatureC,
    int? batteryCycles,
    int? batteryCapacityMah,
    bool? charging,
    String? chargeStatus,
    int? ramTotalKb,
    int? ramAvailableKb,
    int? storageTotalBytes,
    int? storageFreeBytes,
    bool? wifiEnabled,
    String? wifiSsid,
    String? wifiIp,
    int? uptimeSeconds,
    int? batteryVoltageMv,
    int? batteryCurrentMa,
    int? batteryDesignCapacityMah,
    int? batteryFullChargeCapacityMah,
    double? batteryWearPercent,
    String? imei,
    String? meid,
    String? wifiMac,
    String? bluetoothMac,
    String? deviceSerial,
    List<String>? capabilities,
    Map<String, StatsUnavailableReason>? unavailable,
    Map<String, FieldProvenance>? provenance,
    GpuLoadReading? gpuReading,
  }) => DeviceStats(
    model: model ?? this.model,
    manufacturer: manufacturer ?? this.manufacturer,
    osVersion: osVersion ?? this.osVersion,
    osSdk: osSdk ?? this.osSdk,
    batteryLevel: batteryLevel ?? this.batteryLevel,
    batteryHealth: batteryHealth ?? this.batteryHealth,
    batteryTemperatureC: batteryTemperatureC ?? this.batteryTemperatureC,
    batteryCycles: batteryCycles ?? this.batteryCycles,
    batteryCapacityMah: batteryCapacityMah ?? this.batteryCapacityMah,
    charging: charging ?? this.charging,
    chargeStatus: chargeStatus ?? this.chargeStatus,
    ramTotalKb: ramTotalKb ?? this.ramTotalKb,
    ramAvailableKb: ramAvailableKb ?? this.ramAvailableKb,
    storageTotalBytes: storageTotalBytes ?? this.storageTotalBytes,
    storageFreeBytes: storageFreeBytes ?? this.storageFreeBytes,
    wifiEnabled: wifiEnabled ?? this.wifiEnabled,
    wifiSsid: wifiSsid ?? this.wifiSsid,
    wifiIp: wifiIp ?? this.wifiIp,
    uptimeSeconds: uptimeSeconds ?? this.uptimeSeconds,
    batteryVoltageMv: batteryVoltageMv ?? this.batteryVoltageMv,
    batteryCurrentMa: batteryCurrentMa ?? this.batteryCurrentMa,
    batteryDesignCapacityMah:
        batteryDesignCapacityMah ?? this.batteryDesignCapacityMah,
    batteryFullChargeCapacityMah:
        batteryFullChargeCapacityMah ?? this.batteryFullChargeCapacityMah,
    batteryWearPercent: batteryWearPercent ?? this.batteryWearPercent,
    imei: imei ?? this.imei,
    meid: meid ?? this.meid,
    wifiMac: wifiMac ?? this.wifiMac,
    bluetoothMac: bluetoothMac ?? this.bluetoothMac,
    deviceSerial: deviceSerial ?? this.deviceSerial,
    capabilities: capabilities ?? this.capabilities,
    unavailable: unavailable ?? this.unavailable,
    provenance: provenance ?? this.provenance,
    gpuReading: gpuReading ?? this.gpuReading,
  );
}

/// Every scalar field of [DeviceStats] keyed by its canonical name. Used by
/// [mergeDeviceStats] to reason about which values a snapshot actually
/// carried and which sources they came from.
Map<String, Object?> _statsFieldValues(DeviceStats s) => <String, Object?>{
  'model': s.model,
  'manufacturer': s.manufacturer,
  'osVersion': s.osVersion,
  'osSdk': s.osSdk,
  'batteryLevel': s.batteryLevel,
  'batteryHealth': s.batteryHealth,
  'batteryTemperatureC': s.batteryTemperatureC,
  'batteryCycles': s.batteryCycles,
  'batteryCapacityMah': s.batteryCapacityMah,
  'charging': s.charging,
  'chargeStatus': s.chargeStatus,
  'ramTotalKb': s.ramTotalKb,
  'ramAvailableKb': s.ramAvailableKb,
  'storageTotalBytes': s.storageTotalBytes,
  'storageFreeBytes': s.storageFreeBytes,
  'wifiEnabled': s.wifiEnabled,
  'wifiSsid': s.wifiSsid,
  'wifiIp': s.wifiIp,
  'uptimeSeconds': s.uptimeSeconds,
  'batteryVoltageMv': s.batteryVoltageMv,
  'batteryCurrentMa': s.batteryCurrentMa,
  'batteryDesignCapacityMah': s.batteryDesignCapacityMah,
  'batteryFullChargeCapacityMah': s.batteryFullChargeCapacityMah,
  'batteryWearPercent': s.batteryWearPercent,
  'imei': s.imei,
  'meid': s.meid,
  'wifiMac': s.wifiMac,
  'bluetoothMac': s.bluetoothMac,
  'deviceSerial': s.deviceSerial,
};

/// Fields fed by each statistics source (the keys used in
/// [DeviceStats.unavailable]). A source that produced any of its fields is
/// not «unavailable» any more, even when a later snapshot arrives without
/// the value (the merged snapshot keeps the last known value).
const Map<String, List<String>> _fieldsBySource = <String, List<String>>{
  'getprop': ['model', 'manufacturer', 'osVersion', 'osSdk'],
  'battery': [
    'batteryLevel',
    'batteryHealth',
    'batteryTemperatureC',
    'batteryCycles',
    'batteryCapacityMah',
    'charging',
    'chargeStatus',
  ],
  'meminfo': ['ramTotalKb', 'ramAvailableKb'],
  'storage': ['storageTotalBytes', 'storageFreeBytes'],
  'wifi': ['wifiEnabled', 'wifiSsid', 'wifiIp'],
  'uptime': ['uptimeSeconds'],
  'sysfs': ['batteryVoltageMv', 'batteryCurrentMa', 'batteryTemperatureC'],
  'healthd': ['batteryCycles'],
  'ios-battery': [
    'batteryLevel',
    'batteryHealth',
    'batteryTemperatureC',
    'batteryVoltageMv',
    'batteryCurrentMa',
    'charging',
    'chargeStatus',
  ],
  'ios-mah': [
    'batteryDesignCapacityMah',
    'batteryFullChargeCapacityMah',
    'batteryCapacityMah',
  ],
  'ios-analytics': ['batteryWearPercent', 'batteryCycles'],
  'model': ['model', 'manufacturer'],
  'os': ['osVersion', 'osSdk'],
  'imei': ['imei'],
  'meid': ['meid'],
  'wifiMac': ['wifiMac'],
  'bluetoothMac': ['bluetoothMac'],
};

/// Merges two statistics snapshots of one device without ever losing a value
/// that was already known.
///
/// * A non-null (non-empty for strings) value in [next] wins — that is how a
///   real change (charge 80 → 95, a new temperature) reaches the screen.
/// * A `null` / empty value in [next] keeps the last valid value from
///   [previous]; a later snapshot can therefore never roll a cell back to
///   «—» after the value has been obtained.
/// * [DeviceStats.unavailable] and [DeviceStats.provenance] follow the merged
///   values: a source that has produced a value is not reported unavailable,
///   and a retained value keeps the provenance it was obtained with.
/// * A source reason that is still reported by [next] survives only while
///   the source has produced nothing — otherwise it is dropped even when
///   the previous snapshot never listed it (the first value clears it).
///
/// The result is a pure function: the same inputs always give the same
/// snapshot, so it is safe to call from the polling loop on every round.
DeviceStats mergeDeviceStats(DeviceStats? previous, DeviceStats? next) {
  if (previous == null) return next ?? const DeviceStats();
  if (next == null) return previous;

  String? text(String? a, String? b) {
    final nextText = a?.trim();
    if (nextText != null && nextText.isNotEmpty) return a;
    final prevText = b?.trim();
    if (prevText != null && prevText.isNotEmpty) return b;
    return null;
  }

  final merged = DeviceStats(
    model: text(next.model, previous.model),
    manufacturer: text(next.manufacturer, previous.manufacturer),
    osVersion: text(next.osVersion, previous.osVersion),
    osSdk: text(next.osSdk, previous.osSdk),
    batteryLevel: next.batteryLevel ?? previous.batteryLevel,
    batteryHealth: text(next.batteryHealth, previous.batteryHealth),
    batteryTemperatureC:
        next.batteryTemperatureC ?? previous.batteryTemperatureC,
    batteryCycles: next.batteryCycles ?? previous.batteryCycles,
    batteryCapacityMah: next.batteryCapacityMah ?? previous.batteryCapacityMah,
    charging: next.charging ?? previous.charging,
    chargeStatus: text(next.chargeStatus, previous.chargeStatus),
    ramTotalKb: next.ramTotalKb ?? previous.ramTotalKb,
    ramAvailableKb: next.ramAvailableKb ?? previous.ramAvailableKb,
    storageTotalBytes: next.storageTotalBytes ?? previous.storageTotalBytes,
    storageFreeBytes: next.storageFreeBytes ?? previous.storageFreeBytes,
    wifiEnabled: next.wifiEnabled ?? previous.wifiEnabled,
    wifiSsid: text(next.wifiSsid, previous.wifiSsid),
    wifiIp: text(next.wifiIp, previous.wifiIp),
    uptimeSeconds: next.uptimeSeconds ?? previous.uptimeSeconds,
    batteryVoltageMv: next.batteryVoltageMv ?? previous.batteryVoltageMv,
    batteryCurrentMa: next.batteryCurrentMa ?? previous.batteryCurrentMa,
    batteryDesignCapacityMah:
        next.batteryDesignCapacityMah ?? previous.batteryDesignCapacityMah,
    batteryFullChargeCapacityMah:
        next.batteryFullChargeCapacityMah ??
        previous.batteryFullChargeCapacityMah,
    batteryWearPercent: next.batteryWearPercent ?? previous.batteryWearPercent,
    imei: text(next.imei, previous.imei),
    meid: text(next.meid, previous.meid),
    wifiMac: text(next.wifiMac, previous.wifiMac),
    bluetoothMac: text(next.bluetoothMac, previous.bluetoothMac),
    deviceSerial: text(next.deviceSerial, previous.deviceSerial),
    capabilities: next.capabilities.isNotEmpty
        ? next.capabilities
        : previous.capabilities,
    gpuReading: next.gpuReading ?? previous.gpuReading,
  );

  final fields = _statsFieldValues(merged);
  final nextFields = _statsFieldValues(next);
  final unavailable = <String, StatsUnavailableReason>{};
  final keys = <String>{...previous.unavailable.keys, ...next.unavailable.keys};
  for (final key in keys) {
    final reason = next.unavailable[key] ?? previous.unavailable[key];
    if (reason == null) continue;
    final fed = _fieldsBySource[key] ?? <String>[key];
    final hasValue = fed.any((field) => fields[field] != null);
    if (!hasValue) unavailable[key] = reason;
  }
  // A source that just produced a value is not «unavailable» any more, even
  // when the previous snapshot never carried the reason (e.g. the first
  // snapshot had no data at all and only listed the reason in `next`).
  for (final entry in next.unavailable.entries) {
    final fed = _fieldsBySource[entry.key] ?? <String>[entry.key];
    if (fed.any((field) => nextFields[field] != null)) {
      unavailable.remove(entry.key);
    }
  }

  final provenance = <String, FieldProvenance>{};
  for (final entry in previous.provenance.entries) {
    // A value that survived from the previous snapshot keeps the provenance
    // it was obtained with; a value replaced by `next` uses `next`'s source.
    if (nextFields[entry.key] == null) provenance[entry.key] = entry.value;
  }
  for (final entry in next.provenance.entries) {
    if (nextFields[entry.key] != null) provenance[entry.key] = entry.value;
  }

  return DeviceStats(
    model: merged.model,
    manufacturer: merged.manufacturer,
    osVersion: merged.osVersion,
    osSdk: merged.osSdk,
    batteryLevel: merged.batteryLevel,
    batteryHealth: merged.batteryHealth,
    batteryTemperatureC: merged.batteryTemperatureC,
    batteryCycles: merged.batteryCycles,
    batteryCapacityMah: merged.batteryCapacityMah,
    charging: merged.charging,
    chargeStatus: merged.chargeStatus,
    ramTotalKb: merged.ramTotalKb,
    ramAvailableKb: merged.ramAvailableKb,
    storageTotalBytes: merged.storageTotalBytes,
    storageFreeBytes: merged.storageFreeBytes,
    wifiEnabled: merged.wifiEnabled,
    wifiSsid: merged.wifiSsid,
    wifiIp: merged.wifiIp,
    uptimeSeconds: merged.uptimeSeconds,
    batteryVoltageMv: merged.batteryVoltageMv,
    batteryCurrentMa: merged.batteryCurrentMa,
    batteryDesignCapacityMah: merged.batteryDesignCapacityMah,
    batteryFullChargeCapacityMah: merged.batteryFullChargeCapacityMah,
    batteryWearPercent: merged.batteryWearPercent,
    imei: merged.imei,
    meid: merged.meid,
    wifiMac: merged.wifiMac,
    bluetoothMac: merged.bluetoothMac,
    deviceSerial: merged.deviceSerial,
    capabilities: merged.capabilities,
    unavailable: unavailable,
    provenance: provenance,
    gpuReading: next.gpuReading ?? previous.gpuReading,
  );
}
