import 'dart:async';
import 'dart:convert';
import 'dart:io';

import '../../models/device.dart';
import 'binary_lookup.dart';
import 'bplist.dart';
import 'device_provider.dart';
import 'process_runner.dart';

/// Desktop iPhone provider over the libimobiledevice tools (LGPL-2.1,
/// shipped as separate processes — see THIRD_PARTY.md).
///
/// Data sources, by availability tier (the spec: closed protocol — one
/// refused feature must not break the rest):
/// * lockdown `ideviceinfo` (default domain): ProductType, ProductVersion,
///   DeviceName, ModelNumber, IMEI, BluetoothAddress, WiFiAddress — the base
///   identity, works on any iOS;
/// * lockdown domain `com.apple.mobile.battery`: BatteryCurrentCapacity;
/// * `idevicediagnostics ioregentry AppleSmartBattery`: CycleCount, voltage,
///   current, charging state (verified on iOS 27.3);
/// * `idevicediagnostics diagnostics GasGauge`: CycleCount, FullChargeCapacity
///   (a percent, never mAh);
/// * mAh capacity chain (plan decision 3): ioreg mAh keys → Analytics logs
///   (`idevicecrashreport -k`, read-only) → reference table by ProductType;
/// * RAM/storage/uptime are not exposed by these tiers — «недоступно».
class IosDeviceProvider implements DeviceProvider {
  IosDeviceProvider({
    ProcessRunner? runner,
    Future<String?> Function(String binary)? resolveBinary,
  }) : _runner = runner ?? const ProcessRunner(),
       _resolveBinary =
           resolveBinary ??
           ((binary) => BinaryLookup.resolve(
             binary,
             probeArguments: const ['-h'],
             runner: runner ?? const ProcessRunner(),
           ));

  final ProcessRunner _runner;
  final Future<String?> Function(String binary) _resolveBinary;

  @override
  Future<DeviceStats?> stats(DeviceIdentity device) async {
    final ideviceinfo = await _resolveBinary('ideviceinfo');
    if (ideviceinfo == null) return null;
    if (device.mode != DeviceMode.normal) return null;
    final udid = device.id;
    // A Wi-Fi-paired iPhone never answers a plain `-u` (usbmuxd USB list);
    // `-n` resolves it through mDNS and a direct TCP lockdown connection.
    final network = device.connection == DeviceConnection.wifi
        ? const ['-n']
        : const <String>[];

    final info = IosParsers.parseIdeviceinfo(
      (await _run(ideviceinfo, [...network, '-u', udid]))?.stdout,
    );
    final battery = IosParsers.parseBatteryDomain(
      (await _run(ideviceinfo, [
        ...network,
        '-u',
        udid,
        '-q',
        'com.apple.mobile.battery',
      ]))?.stdout,
    );

    if (info.isEmpty) return null;

    // The battery diagnostics tier: ioreg + GasGauge through the bundled
    // idevicediagnostics. Refusals degrade to «недоступно» per field.
    final idevicediagnostics = await _resolveBinary('idevicediagnostics');
    IoregBattery ioreg = const IoregBattery();
    GasGauge gasGauge = const GasGauge();
    if (idevicediagnostics != null) {
      final ioregXml = await _run(idevicediagnostics, [
        ...network,
        '-u',
        udid,
        'ioregentry',
        'AppleSmartBattery',
      ]);
      ioreg = IosDiagnosticsParsers.parseIoregBattery(ioregXml?.stdout);
      final gasXml = await _run(idevicediagnostics, [
        ...network,
        '-u',
        udid,
        'diagnostics',
        'GasGauge',
      ]);
      gasGauge = IosDiagnosticsParsers.parseGasGauge(gasXml?.stdout);
    }

    // Storage via the lockdown com.apple.disk_usage domain (TotalDiskCapacity
    // / TotalDataAvailable, bytes).
    final diskUsage = IosParsers.parseDiskUsage(
      (await _run(ideviceinfo, [
        ...network,
        '-u',
        udid,
        '-q',
        'com.apple.disk_usage',
      ]))?.stdout,
    );

    // mAh chain, step 2 of 3: the Analytics aggregate logs carry Apple's own
    // maximumCapacityPercent (and occasionally mAh keys). Read-only pull
    // (-k keeps the files on the device), bounded time, temp dir cleaned up.
    AnalyticsBattery analytics = const AnalyticsBattery();
    if (udid.length > 8) {
      analytics = await _pullAnalytics(udid, network.isNotEmpty);
    }

    // mAh chain, step 3 of 3: the reference passport capacity by ProductType.
    // It is a REFERENCE value — never a wear input.
    final referenceDesignMah = IosParsers.referenceDesignCapacityMah(
      info.productType,
    );
    // Wear: measured full-charge mAh over measured design mAh only. On
    // current iOS neither side reports mAh, so the wear number comes from
    // Apple's own analytics estimate instead.
    final measuredWear = DeviceStats.wearPercent(
      ioreg.fullChargeCapacityMah,
      ioreg.designCapacityMah,
    );
    // RAM: Apple never exposes memory size through lockdown — the reference
    // table by ProductType is a REFERENCE value, marked as such.
    final referenceRamKb = IosParsers.referenceRamKb(info.productType);
    final now = DateTime.now();
    final provenance = <String, FieldProvenance>{
      if (ioreg.cycleCount != null)
        'batteryCycles': FieldProvenance(
          'ioreg AppleSmartBattery',
          measuredAt: now,
        )
      else if (gasGauge.cycleCount != null)
        'batteryCycles': FieldProvenance('GasGauge', measuredAt: now),
      if (ioreg.voltageMv != null)
        'batteryVoltageMv': FieldProvenance(
          'ioreg AppleRawBatteryVoltage',
          measuredAt: now,
        ),
      if (ioreg.currentMa != null)
        'batteryCurrentMa': FieldProvenance(
          'ioreg InstantAmperage',
          measuredAt: now,
        ),
      if (analytics.wearPercent != null)
        'batteryWearPercent': FieldProvenance(
          'analytics maximumCapacityPercent (оценка Apple)',
          measuredAt: analytics.measuredAt,
        ),
      if (measuredWear != null)
        'batteryWearPercent': const FieldProvenance('ioreg mAh (full/design)'),
      if (referenceDesignMah != null)
        'batteryDesignCapacityMah': const FieldProvenance(
          'справочник ProductType',
          reference: true,
        ),
      'imei': const FieldProvenance('lockdown ideviceinfo'),
      if (info.wifiAddress != null)
        'wifiMac': const FieldProvenance('lockdown ideviceinfo'),
      if (info.bluetoothAddress != null)
        'bluetoothMac': const FieldProvenance('lockdown ideviceinfo'),
      if (info.serialNumber != null)
        'deviceSerial': const FieldProvenance('lockdown ideviceinfo'),
      if (ioreg.temperatureC != null)
        'batteryTemperatureC': FieldProvenance(
          'ioreg AppleSmartBattery Temperature',
          measuredAt: now,
        ),
      if (referenceRamKb != null)
        'ramTotalKb': const FieldProvenance(
          'справочник ProductType',
          reference: true,
        ),
      if (diskUsage.totalBytes != null)
        'storageTotalBytes': const FieldProvenance(
          'lockdown com.apple.disk_usage',
        ),
      if (diskUsage.freeBytes != null)
        'storageFreeBytes': const FieldProvenance(
          'lockdown com.apple.disk_usage',
        ),
    };

    return DeviceStats(
      model: IosParsers.productTypeToModel(info.productType),
      manufacturer: 'Apple',
      osVersion: info.productVersion,
      batteryLevel: battery.level ?? ioreg.currentCapacityPercent,
      batteryCycles: ioreg.cycleCount ?? gasGauge.cycleCount,
      charging: ioreg.isCharging,
      batteryVoltageMv: ioreg.voltageMv,
      batteryCurrentMa: ioreg.currentMa,
      batteryDesignCapacityMah: referenceDesignMah,
      batteryWearPercent: measuredWear ?? analytics.wearPercent,
      batteryTemperatureC: ioreg.temperatureC,
      ramTotalKb: referenceRamKb,
      storageTotalBytes: diskUsage.totalBytes,
      storageFreeBytes: diskUsage.freeBytes,
      imei: info.imei,
      meid: info.meid,
      wifiMac: info.wifiAddress,
      bluetoothMac: info.bluetoothAddress,
      deviceSerial: info.serialNumber ?? device.id,
      capabilities: const ['info', 'stats', 'logs'],
      unavailable: {
        if (idevicediagnostics == null)
          'ios-battery': StatsUnavailableReason.shellUnavailable
        else if (ioreg.isEmpty && gasGauge.isEmpty)
          'ios-battery': StatsUnavailableReason.notSupported,
        // Apple stopped exposing mAh capacities through diagnostics on
        // modern iOS; the reference passport value is shown instead.
        if (ioreg.designCapacityMah == null &&
            ioreg.nominalChargeCapacityMah == null)
          'ios-mah': StatsUnavailableReason.notSupported,
        if (!analytics.sawFiles)
          'ios-analytics': StatsUnavailableReason.commandFailed,
      },
      provenance: provenance,
    );
  }

  /// Reads the Analytics aggregate logs through `idevicecrashreport -k`
  /// (copy, never remove on the device — the source stays read-only).
  Future<AnalyticsBattery> _pullAnalytics(String udid, bool network) async {
    final idevicecrashreport = await _resolveBinary('idevicecrashreport');
    if (idevicecrashreport == null) return const AnalyticsBattery();
    final temp = await Directory.systemTemp.createTemp('ios-analytics-');
    try {
      final result = await _runner.runDetailed(idevicecrashreport, [
        '-k',
        if (network) '-n',
        '-u',
        udid,
        '-f',
        'Analytics',
        temp.path,
      ]);
      if (result == null || result.exitCode != 0) {
        return const AnalyticsBattery();
      }
      // Scan the pulled files: they are text JSON documents (one per line
      // possible), so a tolerant key scan covers gzip-less .ips.ca payloads.
      AnalyticsBattery best = const AnalyticsBattery();
      await for (final entity in temp.list(
        recursive: true,
        followLinks: false,
      )) {
        if (entity is! File) continue;
        if (!entity.path.contains('Analytics')) continue;
        try {
          final bytes = await entity.readAsBytes();
          final text = utf8.decode(bytes, allowMalformed: true);
          final parsed = IosDiagnosticsParsers.parseAnalyticsBattery(
            text,
            measuredAt: (await entity.stat()).modified,
          );
          if (parsed.wearPercent != null || parsed.cycleCount != null) {
            best = parsed;
          }
        } on Object {
          // A binary or unreadable file is skipped, not fatal.
        }
      }
      return best;
    } on Object {
      return const AnalyticsBattery();
    } finally {
      unawaited(temp.delete(recursive: true));
    }
  }

  /// Distinct result for the pairing/trust probe: exit code + stderr.
  ///
  /// [network] must match the connection the detector saw: a Wi-Fi device
  /// is invisible to the USB lookup and vice versa.
  Future<TrustVerdict> trust(String udid, {bool network = false}) async {
    final ideviceinfo = await _resolveBinary('ideviceinfo');
    if (ideviceinfo == null) return TrustVerdict.unknown;
    final result = await _run(ideviceinfo, [if (network) '-n', '-u', udid]);
    if (result == null) return TrustVerdict.unknown; // binary vanished
    if (result.exitCode == 0) return TrustVerdict.trusted;
    return TrustVerdict.untrusted;
  }

  Future<ProcessResultInfo?> _run(String binary, List<String> arguments) =>
      _runner.runDetailed(binary, arguments);
}

enum TrustVerdict { trusted, untrusted, unknown }

abstract final class IosParsers {
  /// `ideviceinfo` prints `Key: Value` lines (the lockdown plist dump).
  static IosIdentity parseIdeviceinfo(String? stdout) {
    if (stdout == null) return const IosIdentity();
    final values = <String, String>{};
    for (final line in stdout.split('\n')) {
      final colon = line.indexOf(':');
      if (colon <= 0) continue;
      values[line.substring(0, colon).trim()] = line
          .substring(colon + 1)
          .trim();
    }
    String? pick(String key) {
      final value = values[key];
      return value == null || value.isEmpty ? null : value;
    }

    return IosIdentity(
      productType: pick('ProductType'),
      productVersion: pick('ProductVersion'),
      deviceName: pick('DeviceName'),
      modelNumber: pick('ModelNumber'),
      regionInfo: pick('RegionInfo'),
      serialNumber: pick('SerialNumber'),
      imei: pick('InternationalMobileEquipmentIdentity'),
      meid: pick('InternationalMobileEquipmentIdentity2'),
      wifiAddress: _macOrNull(pick('WiFiAddress')),
      bluetoothAddress: _macOrNull(pick('BluetoothAddress')),
    );
  }

  /// MAC-like `aa:bb:…`, or null for placeholders/empties.
  static String? _macOrNull(String? value) {
    if (value == null) return null;
    final mac = value.trim().toLowerCase();
    return RegExp(r'^[0-9a-f]{2}(:[0-9a-f]{2}){5}$').hasMatch(mac) ? mac : null;
  }

  /// Domain `com.apple.mobile.battery`: `BatteryCurrentCapacity: 87`.
  static ({int? level}) parseBatteryDomain(String? stdout) {
    if (stdout == null) return (level: null);
    final match = RegExp(r'BatteryCurrentCapacity:\s*(\d+)').firstMatch(stdout);
    return (level: match == null ? null : int.parse(match.group(1)!));
  }

  /// ProductType (`iPhone15,3`) → commercial model. Compact map for the
  /// current generations; unknown identifiers pass through unchanged
  /// (a refused mapping must not hide the device).
  static String? productTypeToModel(String? productType) =>
      switch (productType) {
        'iPhone17,2' => 'iPhone 16 Pro Max',
        'iPhone17,1' => 'iPhone 16 Pro',
        'iPhone16,2' => 'iPhone 15 Pro Max',
        'iPhone16,1' => 'iPhone 15 Pro',
        'iPhone15,5' => 'iPhone 15 Plus',
        'iPhone15,4' => 'iPhone 15',
        'iPhone15,3' => 'iPhone 14 Pro Max',
        'iPhone15,2' => 'iPhone 14 Pro',
        'iPhone14,8' => 'iPhone 14 Plus',
        'iPhone14,7' => 'iPhone 14',
        'iPhone14,6' => 'iPhone SE (3rd gen)',
        'iPhone14,3' => 'iPhone 13 Pro Max',
        'iPhone14,2' => 'iPhone 13 Pro',
        'iPhone14,5' => 'iPhone 13',
        'iPhone13,4' => 'iPhone 12 Pro Max',
        'iPhone13,3' => 'iPhone 12 Pro',
        'iPhone13,2' => 'iPhone 12',
        'iPhone13,1' => 'iPhone 12 mini',
        'iPhone12,8' => 'iPhone SE (2nd gen)',
        'iPhone12,5' => 'iPhone 11 Pro Max',
        'iPhone12,3' => 'iPhone 11 Pro',
        'iPhone12,1' => 'iPhone 11',
        _ => productType,
      };

  /// `com.apple.disk_usage` lockdown domain: byte counts as `Key: value`.
  static ({int? totalBytes, int? freeBytes}) parseDiskUsage(String? stdout) {
    if (stdout == null) return (totalBytes: null, freeBytes: null);
    int? total;
    int? free;
    for (final line in stdout.split('\n')) {
      final colon = line.indexOf(':');
      if (colon <= 0) continue;
      final key = line.substring(0, colon).trim();
      final value = int.tryParse(line.substring(colon + 1).trim());
      if (value == null || value <= 0) continue;
      switch (key) {
        case 'TotalDiskCapacity':
          total ??= value;
        case 'TotalDataAvailable' || 'TotalDataFreeSpace':
          free ??= value;
      }
    }
    return (totalBytes: total, freeBytes: free);
  }

  /// Reference RAM size (KiB) by ProductType — public teardown figures,
  /// REFERENCE values (Apple does not expose RAM over lockdown).
  /// TODO(maintainer): extend as new ProductTypes appear.
  static int? referenceRamKb(String? productType) {
    const gigabytes = <String, int>{
      'iPhone17,2': 8, // iPhone 16 Pro Max
      'iPhone17,1': 8, // iPhone 16 Pro
      'iPhone16,2': 8, // iPhone 15 Pro Max
      'iPhone16,1': 8, // iPhone 15 Pro
      'iPhone15,5': 6, // iPhone 15 Plus
      'iPhone15,4': 6, // iPhone 15
      'iPhone15,3': 6, // iPhone 14 Pro Max
      'iPhone15,2': 6, // iPhone 14 Pro
      'iPhone14,8': 6, // iPhone 14 Plus
      'iPhone14,7': 6, // iPhone 14
      'iPhone14,6': 4, // iPhone SE (3rd gen)
      'iPhone14,3': 6, // iPhone 13 Pro Max
      'iPhone14,2': 6, // iPhone 13 Pro
      'iPhone14,5': 4, // iPhone 13
      'iPhone13,4': 6, // iPhone 12 Pro Max
      'iPhone13,3': 6, // iPhone 12 Pro
      'iPhone13,2': 4, // iPhone 12
      'iPhone13,1': 4, // iPhone 12 mini
      'iPhone12,8': 4, // iPhone SE (2nd gen)
      'iPhone12,5': 4, // iPhone 11 Pro Max
      'iPhone12,3': 4, // iPhone 11 Pro
      'iPhone12,1': 4, // iPhone 11
    };
    final gb = gigabytes[productType];
    return gb == null ? null : gb * 1024 * 1024;
  }

  /// Passport (design) battery capacity in mAh by ProductType — public
  /// regulatory figures, marked REFERENCE in the provenance. Never an input
  /// to a wear calculation (plan decision 3): wear comes either from two
  /// measured capacities or from Apple's own analytics estimate.
  /// TODO(maintainer): extend as new ProductTypes appear.
  static int? referenceDesignCapacityMah(String? productType) =>
      switch (productType) {
        'iPhone17,2' => 4685, // iPhone 16 Pro Max
        'iPhone17,1' => 3577, // iPhone 16 Pro
        'iPhone16,2' => 4441, // iPhone 15 Pro Max
        'iPhone16,1' => 3274, // iPhone 15 Pro
        'iPhone15,5' => 4383, // iPhone 15 Plus
        'iPhone15,4' => 3349, // iPhone 15
        'iPhone15,3' => 4323, // iPhone 14 Pro Max
        'iPhone15,2' => 3200, // iPhone 14 Pro
        'iPhone14,8' => 4325, // iPhone 14 Plus
        'iPhone14,7' => 3279, // iPhone 14
        'iPhone14,6' => 2018, // iPhone SE (3rd gen)
        'iPhone14,3' => 4352, // iPhone 13 Pro Max
        'iPhone14,2' => 3125, // iPhone 13 Pro
        'iPhone14,5' => 3227, // iPhone 13
        'iPhone13,4' => 3687, // iPhone 12 Pro Max
        'iPhone13,3' => 2815, // iPhone 12 Pro
        'iPhone13,2' => 3110, // iPhone 12
        'iPhone13,1' => 2406, // iPhone 12 mini
        'iPhone12,8' => 1821, // iPhone SE (2nd gen)
        'iPhone12,5' => 3969, // iPhone 11 Pro Max
        'iPhone12,3' => 3046, // iPhone 11 Pro
        'iPhone12,1' => 3110, // iPhone 11
        _ => null,
      };
}

class IosIdentity {
  const IosIdentity({
    this.productType,
    this.productVersion,
    this.deviceName,
    this.modelNumber,
    this.regionInfo,
    this.serialNumber,
    this.imei,
    this.meid,
    this.wifiAddress,
    this.bluetoothAddress,
  });

  final String? productType;
  final String? productVersion;
  final String? deviceName;
  final String? modelNumber;
  final String? regionInfo;
  final String? serialNumber;
  final String? imei;
  final String? meid;
  final String? wifiAddress;
  final String? bluetoothAddress;

  bool get isEmpty =>
      productType == null &&
      productVersion == null &&
      deviceName == null &&
      modelNumber == null &&
      regionInfo == null &&
      serialNumber == null;
}

/// `idevicediagnostics ioregentry AppleSmartBattery` (XML plist).
class IoregBattery {
  const IoregBattery({
    this.cycleCount,
    this.currentCapacityPercent,
    this.maxCapacityPercent,
    this.voltageMv,
    this.currentMa,
    this.isCharging,
    this.temperatureC,
    this.designCapacityMah,
    this.nominalChargeCapacityMah,
    this.fullChargeCapacityMah,
  });

  final int? cycleCount;
  final int? currentCapacityPercent;
  final int? maxCapacityPercent;
  final int? voltageMv;
  final int? currentMa;
  final bool? isCharging;

  /// Battery temperature in °C. The raw ioreg key `Temperature` arrives in
  /// centi-degrees on the devices that expose it (e.g. 2850 → 28.5 °C);
  /// several modern models omit the key entirely.
  final double? temperatureC;

  /// mAh keys Apple exposes on older iOS builds; absent on iOS 17+ (each
  /// checked explicitly — verified on a live iPhone 16 Pro Max, iOS 27.3).
  final int? designCapacityMah;
  final int? nominalChargeCapacityMah;
  final int? fullChargeCapacityMah;

  bool get isEmpty => cycleCount == null && voltageMv == null;
}

/// `idevicediagnostics diagnostics GasGauge` (XML plist).
class GasGauge {
  const GasGauge({this.cycleCount, this.fullChargePercent});

  final int? cycleCount;

  /// FullChargeCapacity as reported by GasGauge — a PERCENT on current iOS,
  /// never mAh; it must not land in any capacity-mAh field.
  final int? fullChargePercent;

  bool get isEmpty => cycleCount == null;
}

/// What the Analytics aggregate logs expose about the battery.
class AnalyticsBattery {
  const AnalyticsBattery({
    this.wearPercent,
    this.cycleCount,
    this.fullChargeCapacityMah,
    this.measuredAt,
    this.sawFiles = false,
  });

  /// maximumCapacityPercent — Apple's own «Состояние аккумулятора» estimate.
  final double? wearPercent;
  final int? cycleCount;

  /// mAh-scale full-charge capacity when the log carries it (older iOS).
  final int? fullChargeCapacityMah;

  /// Modification time of the newest analytics file that carried the value.
  final DateTime? measuredAt;
  final bool sawFiles;
}

abstract final class IosDiagnosticsParsers {
  /// Decodes the XML plist body of `idevicediagnostics` output. The output
  /// is a text XML plist, so the shared decoder covers both dialects.
  static Map<String, Object?>? parsePlist(String? stdout) {
    if (stdout == null) return null;
    try {
      final decoded = BinaryPlist.decode(utf8.encode(stdout));
      return decoded is Map<String, Object?> ? decoded : null;
    } on Object {
      return null;
    }
  }

  static IoregBattery parseIoregBattery(String? stdout) {
    final root = parsePlist(stdout);
    if (root == null) return const IoregBattery();
    final ioreg = root['IORegistry'];
    if (ioreg is! Map<String, Object?>) return const IoregBattery();
    int? m(String key) {
      final value = ioreg[key];
      return value is num ? value.toInt() : null;
    }

    return IoregBattery(
      cycleCount: m('CycleCount'),
      currentCapacityPercent: m('CurrentCapacity'),
      maxCapacityPercent: m('MaxCapacity'),
      voltageMv: m('AppleRawBatteryVoltage') ?? m('Voltage'),
      currentMa: m('InstantAmperage') ?? m('Amperage'),
      isCharging: ioreg['IsCharging'] is bool
          ? ioreg['IsCharging'] as bool
          : null,
      designCapacityMah: m('DesignCapacity'),
      nominalChargeCapacityMah: m('NominalChargeCapacity'),
      fullChargeCapacityMah: m('AppleRawMaxCapacity'),
    );
  }

  static GasGauge parseGasGauge(String? stdout) {
    final root = parsePlist(stdout);
    if (root == null) return const GasGauge();
    final gauge = root['GasGauge'];
    if (gauge is! Map<String, Object?>) return const GasGauge();
    int? m(String key) {
      final value = gauge[key];
      return value is num ? value.toInt() : null;
    }

    return GasGauge(
      cycleCount: m('CycleCount'),
      fullChargePercent: m('FullChargeCapacity'),
    );
  }

  /// Tolerant key scan of an Analytics aggregate file (text JSON, sometimes
  /// several documents concatenated). Recognised keys: the documented
  /// MaximumFCC family plus maximumCapacityPercent as shipped on iOS 27.
  static AnalyticsBattery parseAnalyticsBattery(
    String text, {
    DateTime? measuredAt,
  }) {
    double? wear;
    int? cycles;
    int? fullChargeMah;
    final keys = RegExp(
      r'"(maximumCapacityPercent|MaximumFCCPercent|MaximumFCC|'
      r'NominalChargeCapacity|AppleRawMaxCapacity|CycleCount)"\s*:\s*'
      r'"?(\d+)"?',
    );
    for (final match in keys.allMatches(text)) {
      final key = match.group(1)!;
      final value = int.tryParse(match.group(2)!);
      if (value == null) continue;
      switch (key) {
        case 'maximumCapacityPercent' || 'MaximumFCCPercent':
          // A percent-scale battery-health estimate (0…100).
          if (value >= 0 && value <= 100) wear ??= value.toDouble();
        case 'CycleCount':
          cycles ??= value;
        case 'MaximumFCC' || 'NominalChargeCapacity' || 'AppleRawMaxCapacity':
          // mAh-scale full-charge capacity; used only when plausible.
          if (value >= 1000) fullChargeMah ??= value;
      }
    }
    return AnalyticsBattery(
      wearPercent: wear,
      cycleCount: cycles,
      fullChargeCapacityMah: fullChargeMah,
      measuredAt: measuredAt,
      sawFiles: true,
    );
  }
}
