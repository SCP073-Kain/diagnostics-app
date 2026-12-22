import 'dart:convert';

import '../../models/device.dart';
import 'device_log.dart';

/// Plain-text diagnostics report (no UI, no JSON): app version, platform,
/// the resolved adb path and its source, the device list with masked ids,
/// the per-source unavailability reasons and the last N log lines. The
/// serials/UDIDs never appear unmasked.
abstract final class DiagnosticsReport {
  /// Builds the report. [statsOf] resolves the stats of one device (the
  /// caller keeps ownership of providers); [log] contributes the journal.
  static String build({
    required String appVersion,
    required String platform,
    required String? adbPath,
    required String? adbSource,
    required List<DeviceIdentity> devices,
    required DeviceStats? Function(DeviceIdentity) statsOf,
    required DeviceLog log,
    int maxLogLines = 200,
  }) {
    final b = StringBuffer();
    b.writeln('=== Diagnostics report ===');
    b.writeln('App version: $appVersion');
    b.writeln('Platform: $platform');
    b.writeln(
      'adb: ${adbPath ?? 'not found'}'
      '${adbSource == null ? '' : ' (source: $adbSource)'}',
    );
    b.writeln();
    b.writeln('Devices: ${devices.length}');
    for (final device in devices) {
      b.writeln(
        '- ${device.platform.name}/${device.mode.name}'
        ' id=${DeviceIdentity.maskId(device.id)}'
        '${device.state == null ? '' : ' state=${device.state}'}'
        '${device.model == null ? '' : ' model=${device.model}'}',
      );
      final stats = statsOf(device);
      if (stats == null) {
        b.writeln('  stats: not collected');
        continue;
      }
      if (stats.unavailable.isEmpty) {
        b.writeln('  stats: all fields collected');
        continue;
      }
      b.writeln('  stats: unavailable fields:');
      for (final entry in stats.unavailable.entries) {
        b.writeln('    ${entry.key}: ${entry.value.name}');
      }
    }
    b.writeln();
    b.writeln('Command log (last $maxLogLines):');
    for (final line in log.lines(max: maxLogLines).reversed) {
      b.writeln(line);
    }
    return b.toString();
  }

  /// The iMazing-style JSON export: full device info with every extended
  /// field, its provenance (source/measuredAt/reference) and the
  /// unavailability reasons. Unlike the support report above, the export is
  /// the user's own data and keeps serials/IMEI unmasked — they exported it
  /// on purpose. TODO(maintainer): add a masking toggle before shipping the
  /// JSON export to shared/attended machines.
  static String buildJson({
    required String appVersion,
    required String platform,
    required List<DeviceIdentity> devices,
    required DeviceStats? Function(DeviceIdentity) statsOf,
  }) {
    final payload = <String, Object?>{
      'app_version': appVersion,
      'host_platform': platform,
      'exported_at': DateTime.now().toUtc().toIso8601String(),
      'devices': [
        for (final device in devices) _deviceJson(device, statsOf(device)),
      ],
    };
    return const JsonEncoder.withIndent('  ').convert(payload);
  }

  static Map<String, Object?> _deviceJson(
    DeviceIdentity device,
    DeviceStats? stats,
  ) => {
    'platform': device.platform.name,
    'mode': device.mode.name,
    'connection': device.connection.name,
    'serial': device.id,
    if (device.model != null) 'model': device.model,
    if (device.osVersion != null) 'os_version': device.osVersion,
    if (device.state != null) 'state': device.state,
    if (stats == null)
      'stats': null
    else ...{
      'general': {
        if (stats.model != null) 'model': stats.model,
        if (stats.manufacturer != null) 'manufacturer': stats.manufacturer,
        if (stats.osVersion != null) 'os_version': stats.osVersion,
        if (stats.osSdk != null) 'os_sdk': stats.osSdk,
        if (stats.deviceSerial != null) 'serial': stats.deviceSerial,
        if (stats.imei != null) 'imei': stats.imei,
        if (stats.meid != null) 'meid': stats.meid,
        if (stats.wifiMac != null) 'wifi_mac': stats.wifiMac,
        if (stats.bluetoothMac != null) 'bluetooth_mac': stats.bluetoothMac,
        'connection': device.connection.name,
      },
      'battery': {
        if (stats.batteryLevel != null) 'level_percent': stats.batteryLevel,
        if (stats.batteryHealth != null) 'health': stats.batteryHealth,
        if (stats.batteryCycles != null) 'cycle_count': stats.batteryCycles,
        if (stats.batteryCapacityMah != null)
          'charge_counter_mah': stats.batteryCapacityMah,
        if (stats.batteryDesignCapacityMah != null)
          'design_capacity_mah': stats.batteryDesignCapacityMah,
        if (stats.batteryFullChargeCapacityMah != null)
          'full_charge_capacity_mah': stats.batteryFullChargeCapacityMah,
        if (stats.batteryWearPercent != null)
          'wear_percent': stats.batteryWearPercent,
        if (stats.batteryTemperatureC != null)
          'temperature_c': stats.batteryTemperatureC,
        if (stats.batteryVoltageMv != null)
          'voltage_mv': stats.batteryVoltageMv,
        if (stats.batteryCurrentMa != null)
          'current_ma': stats.batteryCurrentMa,
        if (stats.charging != null) 'charging': stats.charging,
        if (stats.chargeStatus != null) 'charge_status': stats.chargeStatus,
      },
      'memory': {
        if (stats.ramTotalKb != null) 'ram_total_kb': stats.ramTotalKb,
        if (stats.ramAvailableKb != null)
          'ram_available_kb': stats.ramAvailableKb,
        if (stats.storageTotalBytes != null)
          'storage_total_bytes': stats.storageTotalBytes,
        if (stats.storageFreeBytes != null)
          'storage_free_bytes': stats.storageFreeBytes,
      },
      'network': {
        if (stats.wifiEnabled != null) 'wifi_enabled': stats.wifiEnabled,
        if (stats.wifiSsid != null) 'wifi_ssid': stats.wifiSsid,
        if (stats.wifiIp != null) 'wifi_ip': stats.wifiIp,
        if (stats.uptimeSeconds != null) 'uptime_seconds': stats.uptimeSeconds,
      },
      'provenance': {
        for (final entry in stats.provenance.entries)
          entry.key: {
            'source': entry.value.source,
            if (entry.value.measuredAt != null)
              'measured_at': entry.value.measuredAt!.toUtc().toIso8601String(),
            'reference': entry.value.reference,
          },
      },
      'unavailable': {
        for (final entry in stats.unavailable.entries)
          entry.key: entry.value.name,
      },
    },
  };
}
