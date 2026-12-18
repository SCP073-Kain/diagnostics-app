import 'dart:convert';
import 'dart:io';

import 'process_runner.dart';
import 'usb_ids.dart';

/// Lists USB devices through the per-OS command-line enumeration. Polling a
/// system tool is the *fallback* channel of the detector (the spec allows a
/// timer only as a fallback): the primary signals are the event streams
/// (adb track-devices, usbmuxd listen).
class UsbEnumerator {
  UsbEnumerator(this._runner);

  final ProcessRunner _runner;

  Future<List<UsbDeviceInfo>> list() async {
    switch (defaultTargetPlatformName()) {
      case 'macos':
        return parseSystemProfiler(
          await _runner.run('system_profiler', const [
            'SPUSBDataType',
            '-json',
          ]),
        );
      case 'linux':
        return parseLsusb(await _runner.run('lsusb', const []));
      case 'windows':
        return parsePowerShellPnp(
          await _runner.run('powershell', const [
            '-NoProfile',
            '-Command',
            'Get-CimInstance Win32_PnPEntity | '
                'Where-Object { \$_.DeviceID -match "VID_[0-9A-F]{4}&PID_[0-9A-F]{4}" } | '
                'Select-Object -ExpandProperty DeviceID',
          ]),
        );
      case 'android':
      default:
        // Phone → phone host mode arrives with stage G.
        return const [];
    }
  }

  /// macOS `system_profiler SPUSBDataType -json`: a tree of `_items`, each
  /// with decimal `id_vendor`/`id_product`… — actually the keys are
  /// `idVendor`/`idProduct` on modern systems; accept both spellings.
  static List<UsbDeviceInfo> parseSystemProfiler(String? stdout) {
    if (stdout == null || stdout.trim().isEmpty) return const [];
    try {
      final decoded = jsonDecode(stdout) as Map<String, dynamic>;
      final root = decoded['SPUSBDataType'];
      if (root is! List) return const [];
      final devices = <UsbDeviceInfo>[];
      void walk(List<dynamic> items) {
        for (final item in items) {
          if (item is! Map<String, dynamic>) continue;
          final vid = _firstInt(item, const ['idVendor', 'id_vendor']);
          final pid = _firstInt(item, const ['idProduct', 'id_product']);
          if (vid != null && pid != null) {
            devices.add(
              UsbDeviceInfo(
                vid: vid,
                pid: pid,
                serial: _asString(item['serial_num']),
                name: _asString(item['_name']),
              ),
            );
          }
          final children = item['_items'];
          if (children is List) walk(children);
        }
      }

      walk(root);
      return devices;
    } on FormatException {
      return const [];
    }
  }

  /// Linux `lsusb`: `Bus 001 Device 004: ID 18d1:4ee7 Google Inc.` —
  /// VID/PID are hex; serial numbers need a slow `lsusb -v`, so the
  /// enumerator leaves them off (matching happens by VID/PID presence).
  static List<UsbDeviceInfo> parseLsusb(String? stdout) {
    if (stdout == null) return const [];
    final devices = <UsbDeviceInfo>[];
    final pattern = RegExp(
      r'^Bus \d+ Device \d+: ID ([0-9a-fA-F]{4}):([0-9a-fA-F]{4})\s*(.*)$',
    );
    for (final line in stdout.split('\n')) {
      final match = pattern.firstMatch(line.trim());
      if (match == null) continue;
      devices.add(
        UsbDeviceInfo(
          vid: int.parse(match.group(1)!, radix: 16),
          pid: int.parse(match.group(2)!, radix: 16),
          name: match.group(3)?.trim().isEmpty ?? true
              ? null
              : match.group(3)!.trim(),
        ),
      );
    }
    return devices;
  }

  /// Windows PowerShell DeviceID strings like
  /// `USB\VID_18D1&PID_4EE7\SERIAL123` (locale-independent registry form).
  static List<UsbDeviceInfo> parsePowerShellPnp(String? stdout) {
    if (stdout == null) return const [];
    final devices = <UsbDeviceInfo>[];
    final pattern = RegExp(r'VID_([0-9A-Fa-f]{4})&PID_([0-9A-Fa-f]{4})');
    final serialPattern = RegExp(r'\\([^\\&]+)$');
    final seen = <String>{};
    for (final line in stdout.split('\n')) {
      final trimmed = line.trim();
      final match = pattern.firstMatch(trimmed);
      if (match == null) continue;
      final serial = serialPattern.firstMatch(trimmed)?.group(1)?.trim();
      final key = '${match.group(1)}:${match.group(2)}:${serial ?? ''}';
      // One physical device exposes several interfaces (composite device
      // with &MI_00 suffixes) — keep one entry per VID:PID:serial.
      if (!seen.add(key)) continue;
      devices.add(
        UsbDeviceInfo(
          vid: int.parse(match.group(1)!, radix: 16),
          pid: int.parse(match.group(2)!, radix: 16),
          serial: (serial == null || serial.isEmpty) ? null : serial,
        ),
      );
    }
    return devices;
  }

  static int? _firstInt(Map<String, dynamic> map, List<String> keys) {
    for (final key in keys) {
      final value = map[key];
      if (value is int) return value;
      if (value is num) return value.toInt();
      if (value is String) {
        final parsed = int.tryParse(value);
        if (parsed != null) return parsed;
      }
    }
    return null;
  }

  static String? _asString(Object? value) =>
      value is String && value.isNotEmpty ? value : null;
}

/// Name of the current desktop platform without Flutter imports, so the
/// service layer stays testable from pure Dart tests.
String defaultTargetPlatformName() {
  if (Platform.isMacOS) return 'macos';
  if (Platform.isLinux) return 'linux';
  if (Platform.isWindows) return 'windows';
  if (Platform.isAndroid) return 'android';
  if (Platform.isIOS) return 'ios';
  return 'unknown';
}
