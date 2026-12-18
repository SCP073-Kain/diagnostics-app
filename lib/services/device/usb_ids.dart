import 'package:flutter/foundation.dart';

import '../../models/device.dart';

/// USB VID/PID knowledge used to turn a raw USB enumeration into candidate
/// phones. Deliberately conservative:
///
/// * «не Apple» не значит «Android» — каждый вендор имеет свой VID;
/// * под Apple VID живут клавиатуры, трекпады и Mac в DFU — VID alone
///   никогда не делает устройство iPhone, нужно подтверждение протоколом
///   (usbmuxd / irecovery) или PID из recovery/DFU-набора.
abstract final class UsbIds {
  /// Apple Inc.
  static const int appleVid = 0x05ac;

  /// Apple DFU-mode PIDs (navigation spec: 0x1227 — DFU).
  static const Set<int> appleDfuPids = {0x1227};

  /// Apple recovery-mode PIDs (navigation spec: 0x1281 — Recovery; the
  /// sibling PIDs cover older hardware generations).
  static const Set<int> appleRecoveryPids = {0x1281, 0x1282, 0x1283};

  /// Android vendors (VID → human name). Extensible; absence here means the
  /// device is «не подтверждён», not that it is not Android.
  static const Map<int, String> androidVids = {
    0x18d1: 'Google',
    0x12d1: 'Huawei',
    0x22b8: 'Motorola',
    0x0b05: 'ASUS',
    0x0bb4: 'HTC',
    0x04e8: 'Samsung',
    0x2717: 'Xiaomi',
    0x2a70: 'OnePlus',
    0x1949: 'Amazon',
    0x1004: 'LG',
    0x0fce: 'Sony',
    0x19d2: 'ZTE',
    0x201e: 'HMD/Nokia',
    0x0e8d: 'MediaTek',
    0x2ae5: 'Realme',
    0x2d00: 'Google (generic ADB)',
    0x2a45: 'Meizu',
    0x2916: 'Honor',
  };

  /// Apple USB accessory PIDs that are definitely not phones (keyboards,
  /// trackpads, hubs). Used only to *suppress* false iPhone candidates.
  static const Set<int> appleAccessoryPids = {
    0x024f, // Apple keyboard
    0x0265, // Apple keyboard
    0x030d, // Apple mouse/trackpad family
    0x0264,
    0x0267,
  };
}

/// One raw USB device as seen by the OS enumeration (system_profiler,
/// lsusb, PowerShell). Platform-agnostic view.
@immutable
class UsbDeviceInfo {
  const UsbDeviceInfo({
    required this.vid,
    required this.pid,
    this.serial,
    this.name,
  });

  final int vid;
  final int pid;
  final String? serial;
  final String? name;

  String get key => '$vid:$pid:${serial ?? ''}';

  @override
  String toString() =>
      'UsbDevice(vid=${vid.toRadixString(16)} pid=${pid.toRadixString(16)} '
      'serial=${serial == null ? null : DeviceIdentity.maskId(serial!)})';
}

/// What the VID/PID (and optionally the protocol sources) suggest.
enum UsbHint {
  none,
  applePhoneCandidate,
  appleRecovery,
  appleDfu,
  androidVendor,
  appleAccessory,
}

UsbHint hintFor(UsbDeviceInfo device) {
  if (device.vid == UsbIds.appleVid) {
    if (UsbIds.appleDfuPids.contains(device.pid)) return UsbHint.appleDfu;
    if (UsbIds.appleRecoveryPids.contains(device.pid)) {
      return UsbHint.appleRecovery;
    }
    if (UsbIds.appleAccessoryPids.contains(device.pid)) {
      return UsbHint.appleAccessory;
    }
    return UsbHint.applePhoneCandidate;
  }
  if (UsbIds.androidVids.containsKey(device.vid)) return UsbHint.androidVendor;
  return UsbHint.none;
}
