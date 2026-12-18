import 'package:flutter/foundation.dart';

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
