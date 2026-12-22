import '../../models/device.dart';
import 'binary_lookup.dart';
import 'device_provider.dart';
import 'process_runner.dart';

/// Desktop iPhone provider over the libimobiledevice tools (LGPL-2.1,
/// shipped as separate processes — see THIRD_PARTY.md).
///
/// Data sources, by availability tier (the spec: closed protocol — one
/// refused feature must not break the rest):
/// * lockdown `ideviceinfo` (default domain): ProductType, ProductVersion,
///   DeviceName, ModelNumber — the base identity, works on any iOS;
/// * lockdown domain `com.apple.mobile.battery`: BatteryCurrentCapacity;
/// * temperature, cycle count, RAM, storage, uptime are **not** exposed by
///   lockdown basics and are not tied to the iOS 17 developer tunnel —
///   they stay «недоступно» until an optional diagnostics tier is agreed.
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
    return DeviceStats(
      model: IosParsers.productTypeToModel(info.productType),
      manufacturer: 'Apple',
      osVersion: info.productVersion,
      batteryLevel: battery.level,
      capabilities: const ['info', 'stats', 'logs'],
    );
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
    );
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
}

class IosIdentity {
  const IosIdentity({
    this.productType,
    this.productVersion,
    this.deviceName,
    this.modelNumber,
    this.regionInfo,
  });

  final String? productType;
  final String? productVersion;
  final String? deviceName;
  final String? modelNumber;
  final String? regionInfo;

  bool get isEmpty =>
      productType == null &&
      productVersion == null &&
      deviceName == null &&
      modelNumber == null &&
      regionInfo == null;
}
