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
        final entries = await queryWindowsPnp();
        if (entries == null) return const [];
        return fromWindowsPnp(entries);
      case 'android':
      default:
        // Phone → phone host mode arrives with stage G.
        return const [];
    }
  }

  /// Queries Windows PnP entries for `USB\VID_...` devices as UTF-8 JSON.
  ///
  /// Returns null when enumeration itself failed (PowerShell missing,
  /// timeout, broken JSON). Primary source is CIM (`Win32_PnPEntity`, which
  /// carries `ConfigManagerErrorCode` driver problem codes); when CIM is
  /// denied (WMI permissions / service issue) PowerShell falls back to the
  /// `HKLM\SYSTEM\CurrentControlSet\Enum\USB` registry hive so USB detection
  /// still works on machines with a broken WMI namespace.
  Future<List<WindowsPnpEntry>?> queryWindowsPnp() async {
    final stdout = await _runner.run('powershell', const [
      '-NoProfile',
      '-ExecutionPolicy',
      'Bypass',
      '-Command',
      windowsPnpScript,
    ]);
    return parseWindowsPnpJson(stdout);
  }

  /// Single-line PowerShell script used by [queryWindowsPnp] and the
  /// in-app Android connection doctor.
  static const String windowsPnpScript =
      r"[Console]::OutputEncoding=[System.Text.Encoding]::UTF8; "
      r"try { "
      r"$items = @(Get-CimInstance Win32_PnPEntity -ErrorAction Stop | "
      r"Where-Object { $_.DeviceID -like 'USB\VID_*' } | "
      r"Select-Object DeviceID,Name,Status,ConfigManagerErrorCode,PNPClass,Service); "
      r"if ($items.Count -eq 0) { '[]' } else { ConvertTo-Json -InputObject $items -Compress -Depth 2 } "
      r"} catch { "
      r"$items = @(); "
      r"Get-ChildItem 'HKLM:\SYSTEM\CurrentControlSet\Enum\USB' -ErrorAction SilentlyContinue | ForEach-Object { "
      r"Get-ChildItem $_.PSPath -ErrorAction SilentlyContinue | ForEach-Object { "
      r"$p = Get-ItemProperty $_.PSPath -ErrorAction SilentlyContinue; "
      r"$id = ($_.Name -replace '^.*\\Enum\\', ''); "
      r"if ($id -notmatch '&MI_' -and $id -like 'USB\VID_*') { "
      r"$items += [PSCustomObject]@{ DeviceID = $id; Name = $(if ($p.FriendlyName) { $p.FriendlyName } else { $p.DeviceDesc }); Status = 'OK'; ConfigManagerErrorCode = $null; PNPClass = $p.Class; Service = $p.Service } "
      r"} } }; "
      r"if ($items.Count -eq 0) { '[]' } else { ConvertTo-Json -InputObject $items -Compress -Depth 2 } "
      r"}";

  /// Parses the JSON array (or single JSON object from ConvertTo-Json)
  /// emitted by [windowsPnpScript]. Null/garbage returns null (unknown).
  static List<WindowsPnpEntry>? parseWindowsPnpJson(String? stdout) {
    if (stdout == null || stdout.trim().isEmpty) {
      return stdout == null ? null : const [];
    }
    try {
      final decoded = jsonDecode(stdout.trim());
      final list = decoded is List
          ? decoded
          : decoded is Map<String, dynamic>
          ? [decoded]
          : null;
      if (list == null) return null;
      final out = <WindowsPnpEntry>[];
      for (final item in list) {
        if (item is! Map) continue;
        final map = item.cast<String, dynamic>();
        final id = map['DeviceID']?.toString();
        if (id == null || id.isEmpty) continue;
        final problem = switch (map['ConfigManagerErrorCode']) {
          int v => v,
          num v => v.toInt(),
          String v => int.tryParse(v),
          _ => null,
        };
        // Code 45 = device is not currently connected (phantom record).
        if (problem == 45) continue;
        out.add(
          WindowsPnpEntry(
            deviceId: id,
            name: map['Name']?.toString(),
            status: map['Status']?.toString(),
            problemCode: problem,
            pnpClass: map['PNPClass']?.toString(),
            service: map['Service']?.toString(),
          ),
        );
      }
      return out;
    } on FormatException {
      return null;
    }
  }

  static final RegExp _miInterfaceRe = RegExp(
    r'&MI_[0-9A-F]{2}',
    caseSensitive: false,
  );

  static bool _isGenericUsbName(String? name) {
    final n = name?.trim().toLowerCase() ?? '';
    if (n.isEmpty) return true;
    return n == 'usb composite device' ||
        n == 'составное usb устройство' ||
        n == 'usb device' ||
        n == 'unknown usb device' ||
        n == 'usb mass storage device' ||
        n == 'запоминающее устройство для usb';
  }

  /// Turns Windows PnP entries into physical [UsbDeviceInfo] devices:
  /// `&MI_XX` composite interfaces merge into their parent VID:PID device
  /// (never producing fake serials like `0000` or `7&1ca9...`), interface
  /// friendly names like `HONOR 600 Lite` win over generic parent names, and
  /// dummy serials (`000000000`) become null.
  static List<UsbDeviceInfo> fromWindowsPnp(List<WindowsPnpEntry> entries) {
    final groups = <String, List<WindowsPnpEntry>>{};
    for (final entry in entries) {
      final m = RegExp(r'VID_([0-9A-Fa-f]{4})&PID_([0-9A-Fa-f]{4})')
          .firstMatch(entry.deviceId);
      if (m == null) continue;
      final vid = int.parse(m.group(1)!, radix: 16);
      final pid = int.parse(m.group(2)!, radix: 16);
      groups.putIfAbsent('$vid:$pid', () => []).add(entry);
    }
    final result = <UsbDeviceInfo>[];
    for (final group in groups.values) {
      WindowsPnpEntry? parent;
      for (final e in group) {
        if (!_miInterfaceRe.hasMatch(e.deviceId)) {
          parent ??= e;
        }
      }
      final anchor = parent ?? group.first;
      final m = RegExp(r'VID_([0-9A-Fa-f]{4})&PID_([0-9A-Fa-f]{4})')
          .firstMatch(anchor.deviceId)!;
      final vid = int.parse(m.group(1)!, radix: 16);
      final pid = int.parse(m.group(2)!, radix: 16);

      String? serial;
      if (parent != null) {
        final slash = parent.deviceId.lastIndexOf('\\');
        if (slash >= 0 && slash + 1 < parent.deviceId.length) {
          final candidate = parent.deviceId.substring(slash + 1).trim();
          if (!isDummyUsbSerial(candidate)) serial = candidate;
        }
      }

      WindowsPnpEntry? adbIface;
      String? friendlyName = _isGenericUsbName(anchor.name)
          ? null
          : anchor.name;
      int? problemCode;
      for (final e in group) {
        final n = e.name?.toLowerCase() ?? '';
        final svc = e.service?.toLowerCase() ?? '';
        if (adbIface == null &&
            (n.contains('adb') ||
                svc == 'androidwinusb' ||
                (svc == 'winusb' &&
                    (e.pnpClass?.toLowerCase() == 'usbdevice')))) {
          adbIface = e;
        }
        if (friendlyName == null && !_isGenericUsbName(e.name)) {
          friendlyName = e.name;
        }
        final pc = e.problemCode;
        if (pc != null && pc != 0) {
          if (problemCode == null || pc > problemCode) problemCode = pc;
        }
      }

      result.add(
        UsbDeviceInfo(
          vid: vid,
          pid: pid,
          serial: serial,
          name: friendlyName ?? anchor.name,
          service: (adbIface ?? anchor).service,
          pnpClass: (adbIface ?? anchor).pnpClass,
          problemCode: problemCode ?? anchor.problemCode,
          instanceId: (adbIface ?? anchor).deviceId,
          hasAdbInterface: adbIface != null,
        ),
      );
    }
    return result;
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
    final trimmed = stdout.trimLeft();
    if (trimmed.startsWith('{') || trimmed.startsWith('[')) {
      final parsed = parseWindowsPnpJson(stdout);
      return parsed == null ? const [] : fromWindowsPnp(parsed);
    }
    final devices = <UsbDeviceInfo>[];
    final pattern = RegExp(r'VID_([0-9A-Fa-f]{4})&PID_([0-9A-Fa-f]{4})');
    final serialPattern = RegExp(r'\\([^\\&]+)$');
    final seen = <String>{};
    for (final line in stdout.split('\n')) {
      final trimmed = line.trim();
      final match = pattern.firstMatch(trimmed);
      if (match == null) continue;
      final serial = serialPattern.firstMatch(trimmed)?.group(1)?.trim();
      final cleanSerial = isDummyUsbSerial(serial) ? null : serial;
      final key = '${match.group(1)}:${match.group(2)}:${serial ?? ''}';
      // One physical device exposes several interfaces (composite device
      // with &MI_00 suffixes) — keep one entry per VID:PID:serial.
      if (!seen.add(key)) continue;
      devices.add(
        UsbDeviceInfo(
          vid: int.parse(match.group(1)!, radix: 16),
          pid: int.parse(match.group(2)!, radix: 16),
          serial: cleanSerial,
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

/// One Windows PnP entry (`Win32_PnPEntity` row) for `USB\VID_...`.
class WindowsPnpEntry {
  const WindowsPnpEntry({
    required this.deviceId,
    this.name,
    this.status,
    this.problemCode,
    this.pnpClass,
    this.service,
  });

  final String deviceId;
  final String? name;
  final String? status;
  final int? problemCode;
  final String? pnpClass;
  final String? service;

  bool get isInterface =>
      RegExp(r'&MI_[0-9A-F]{2}', caseSensitive: false).hasMatch(deviceId);

  bool get isAdbLike {
    final n = name?.toLowerCase() ?? '';
    final s = service?.toLowerCase() ?? '';
    return n.contains('adb') ||
        s == 'androidwinusb' ||
        (s == 'winusb' && pnpClass?.toLowerCase() == 'usbdevice');
  }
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
