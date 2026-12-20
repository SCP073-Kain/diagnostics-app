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
}
