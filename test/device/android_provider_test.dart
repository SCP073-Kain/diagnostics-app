import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:phone_intake_flutter/models/device.dart';
import 'package:phone_intake_flutter/services/device/android_provider.dart';

const _fixtures = 'test/device/fixtures';

String fixture(String name) => File('$_fixtures/$name').readAsStringSync();

void main() {
  group('AndroidParsers on the captured Honor fixture', () {
    final getprop = AndroidParsers.parseGetprop(
      fixture('getprop_honor.txt'),
    );
    final battery = AndroidParsers.parseBattery(
      fixture('dumpsys_battery_honor.txt'),
    );
    final mem = AndroidParsers.parseMeminfo(fixture('meminfo_honor.txt'));
    final storage = AndroidParsers.parseDf(fixture('df_honor.txt'));
    final wifi = AndroidParsers.parseWifi(fixture('dumpsys_wifi_honor.txt'));
    final uptime = AndroidParsers.parseUptime(fixture('uptime_honor.txt'));

    test('getprop keys resolve across Honor/MagicOS naming', () {
      expect(getprop.manufacturer, isNotNull);
      expect(getprop.release, isNotNull);
      expect(getprop.sdk, isNotNull);
    });

    test('battery: level, health, temperature, charge counter', () {
      expect(battery.level, 80);
      expect(battery.health, 'good');
      expect(battery.temperatureC, 33.4);
      expect(battery.capacityMah, 5216); // charge counter µAh → mAh
      expect(battery.charging, isTrue); // USB powered
      expect(battery.status, 'discharging'); // status: 3
      // This ROM does not report cycle count — stays «недоступно».
      expect(battery.cycles, isNull);
    });

    test('meminfo: total and available kB', () {
      expect(mem.totalKb, 7724780);
      expect(mem.availableKb, 2510952);
    });

    test('df -h: user data mounts parsed into bytes', () {
      expect(storage.totalBytes, isNotNull);
      expect(storage.freeBytes, isNotNull);
      expect(storage.freeBytes! < storage.totalBytes!, isTrue);
    });

    test('wifi: enabled, SSID and IP from mWifiInfo', () {
      expect(wifi.enabled, isTrue);
      expect(wifi.ssid, 'Pedant');
      expect(wifi.ip, '192.168.1.89');
    });

    test('uptime seconds', () {
      expect(uptime, 19439);
    });
  });

  group('AndroidParsers vendor tolerance (synthetic variants)', () {
    test('Pixel-style battery dump', () {
      const pixel = '''
Current Battery Service state:
  AC powered: false
  USB powered: false
  status: 5
  health: 2
  present: true
  level: 97
  scale: 100
  Cycle count: 213
  Charge counter: 4321000
  temperature: 250
''';
      final battery = AndroidParsers.parseBattery(pixel);
      expect(battery.level, 97);
      expect(battery.charging, isFalse);
      expect(battery.status, 'full');
      expect(battery.cycles, 213);
      expect(battery.capacityMah, 4321);
      expect(battery.temperatureC, 25.0);
    });

    test('level is normalized against a non-100 scale', () {
      const scaled = 'level: 50\nscale: 200\nstatus: 2\n';
      expect(AndroidParsers.parseBattery(scaled).level, 25);
    });

    test('df without user-data mounts degrades to null', () {
      const fixture = '''
Filesystem        Size Used Avail Use% Mounted on
/dev/block/dm-23  2.4G 2.4G     0 100% /
tmpfs             3.6G 4.3M  3.6G   1% /dev
''';
      final storage = AndroidParsers.parseDf(fixture);
      expect(storage.totalBytes, isNull);
      expect(storage.freeBytes, isNull);
    });

    test('wifi disabled and hidden ssid', () {
      const fixture = '''
Wi-Fi is disabled
mWifiInfo SSID: <unknown ssid>, IP: /0.0.0.0
''';
      final wifi = AndroidParsers.parseWifi(fixture);
      expect(wifi.enabled, isFalse);
      expect(wifi.ssid, isNull);
      expect(wifi.ip, isNull); // 0.0.0.0 filtered as no network
    });

    test('null and garbage inputs never throw', () {
      expect(AndroidParsers.parseGetprop(null).release, isNull);
      expect(AndroidParsers.parseBattery('garbage').level, isNull);
      expect(AndroidParsers.parseMeminfo('junk').totalKb, isNull);
      expect(AndroidParsers.parseWifi('').enabled, isNull);
      expect(AndroidParsers.parseWifi('junk').ssid, isNull);
      expect(AndroidParsers.parseDf(null).totalBytes, isNull);
      expect(AndroidParsers.parseUptime('junk'), isNull);
    });
  });

  group('DeviceStats contract', () {
    test('copyWith keeps nulls («недоступно»), capabilities default empty', () {
      const stats = DeviceStats();
      expect(stats.batteryLevel, isNull);
      expect(stats.capabilities, isEmpty);
      expect(stats.copyWith(manufacturer: 'HONOR').manufacturer, 'HONOR');
      expect(
        stats.copyWith(manufacturer: 'HONOR').batteryLevel,
        isNull,
        reason: 'copyWith must not invent zeros for missing fields',
      );
    });
  });
}
