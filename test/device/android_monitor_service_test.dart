import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:phone_intake_flutter/services/device/android_monitor_service.dart';

void main() {
  final statFixture = File('test/device/fixtures/proc_stat_honor.txt')
      .readAsStringSync();
  final curFreqFixture = File('test/device/fixtures/cpufreq_cur_honor.txt')
      .readAsStringSync();
  final maxFreqFixture = File('test/device/fixtures/cpufreq_max_honor.txt')
      .readAsStringSync();
  final batteryFixture = File('test/device/fixtures/dumpsys_battery_honor.txt')
      .readAsStringSync();

  String syntheticSecondStat(String raw) => raw
      .split('\n')
      .map((line) {
        if (!line.startsWith('cpu')) return line;
        final parts = line.trim().split(RegExp(r'\s+'));
        final label = parts.first;
        final nums = parts.skip(1).map(int.parse).toList(growable: true);
        // Add 30 busy jiffies and 70 idle jiffies per core → exactly 30%.
        nums[0] += 30;
        nums[3] += 70;
        return '$label ${nums.join(' ')}';
      })
      .join('\n');

  test('parses captured HONOR /proc/stat into 8 cores plus aggregate', () {
    final stat = AndroidMonitorParsers.parseProcStat(statFixture);
    expect(stat['cpu'], isNotNull);
    for (var i = 0; i < 8; i++) {
      expect(stat['cpu$i'], isNotNull, reason: 'cpu$i present');
      expect(stat['cpu$i']!.length, 10);
    }
    expect(stat.containsKey('intr'), isFalse);
  });

  test('parses full combined probe output from HONOR fixtures', () {
    final second = syntheticSecondStat(statFixture);
    final combined = [
      statFixture.trim(),
      '===STAT2===',
      second,
      '===FREQ===',
      curFreqFixture.trim(),
      '===MAX===',
      maxFreqFixture.trim(),
      '===MEM===',
      'MemTotal:        7724780 kB\nMemAvailable:    2380488 kB',
      '===BAT===',
      batteryFixture.trim(),
    ].join('\n');

    final sample = AndroidMonitorParsers.parseProbeOutput(
      combined,
      capturedAt: DateTime(2026, 12, 26, 10),
    );
    expect(sample.cpuPercent, closeTo(30, 0.01));
    expect(sample.perCorePercent, hasLength(8));
    for (final core in sample.perCorePercent) {
      expect(core, closeTo(30, 0.01));
    }
    expect(sample.freqMinMhz, 650);
    expect(sample.freqMaxMhz, 2400);
    expect(sample.ramTotalKb, 7724780);
    expect(sample.ramUsedKb, 7724780 - 2380488);
    expect(sample.batteryLevel, isNotNull);
    expect(sample.batteryVoltageMv, isNotNull);
  });

  test('tolerates null, empty, garbage and non-monotonic counters', () {
    for (final input in [null, '', 'hello\nworld\n===STAT2===\n???']) {
      final sample = AndroidMonitorParsers.parseProbeOutput(
        input,
        capturedAt: DateTime(2026),
      );
      expect(sample.cpuPercent, isNull);
      expect(sample.perCorePercent, isEmpty);
      expect(sample.ramUsedKb, isNull);
      expect(sample.batteryLevel, isNull);
      expect(sample.ramFraction, isNull);
    }
    expect(
      AndroidMonitorParsers.cpuBusyPercent([10, 2, 3, 100], [5, 2, 3, 10]),
      isNull,
    );
    expect(AndroidMonitorParsers.cpuBusyPercent(null, [1, 2, 3, 4]), isNull);
  });

  test('parseFreqsMhz accepts both kHz and Hz kernels', () {
    expect(
      AndroidMonitorParsers.parseFreqsMhz('650000\n1800000000\nabc\n0\n'),
      [650, 1800],
    );
  });

  test('parseThermalService uses live HAL block over cached values', () {
    final thermalFixture = File('test/device/fixtures/thermalservice_honor.txt')
        .readAsStringSync();
    final sensors = AndroidMonitorParsers.parseThermalService(thermalFixture);
    expect(sensors.length, greaterThanOrEqualTo(7));
    final byName = {for (final s in sensors) s.name: s};
    expect(byName.keys, containsAll(['CPU', 'GPU', 'BATTERY', 'SKIN']));
    // Live HAL block values must win over the cached block — compute the
    // expected BATTERY value straight from the HAL section of the fixture.
    final halSection = thermalFixture
        .split('Current temperatures from HAL:')
        .last;
    final halBatMatch = RegExp(r'mValue=([-0-9.]+)[^}]*mName=BATTERY,')
        .firstMatch(halSection)!;
    final halBat = double.parse(halBatMatch.group(1)!);
    expect(byName['BATTERY']!.celsius, closeTo(halBat, 0.001));
    for (final input in [null, '', 'not temperatures']) {
      expect(AndroidMonitorParsers.parseThermalService(input), isEmpty);
    }
  });

  test('parseThermalZones converts millidegrees and tolerates junk', () {
    final zones = AndroidMonitorParsers.parseThermalZones(
      'soc_thermal=45500\nbattery=32.4\ncpu7-thermal=48.1\nbroken-line\n',
    );
    expect(zones, hasLength(3));
    expect(zones[0].celsius, closeTo(45.5, 0.001));
    expect(zones[1].celsius, closeTo(32.4, 0.001));
    expect(AndroidMonitorParsers.parseThermalZones(null), isEmpty);
  });

  test('parseTopProcesses parses real HONOR top fixture sorted by CPU', () {
    final topFixture = File('test/device/fixtures/top_b1_honor.txt')
        .readAsStringSync();
    final procs = AndroidMonitorParsers.parseTopProcesses(topFixture);
    expect(procs, isNotEmpty);
    expect(procs.length, greaterThanOrEqualTo(20));
    expect(procs.first.cpuPercent, greaterThanOrEqualTo(procs.last.cpuPercent));
    expect(
      procs.any((p) => p.name == 'system_server' || p.name.startsWith('top ')),
      isTrue,
    );
    for (final p in procs) {
      expect(p.pid, greaterThan(0));
      expect(p.name, isNotEmpty);
    }
    expect(AndroidMonitorParsers.parseTopProcesses(null), isEmpty);
    expect(
      AndroidMonitorParsers.parseTopProcesses('garbage\n123 bad'),
      isEmpty,
    );
  });

  test('parseGpuSection parses Adreno gpubusy pairs and unavailable node', () {
    final adreno = AndroidMonitorParsers.parseGpuSection(
      'kgsl_present=1\ngpubusy=200 1000\ngpuclk=650000000\n',
    );
    expect(adreno.percent, closeTo(20, 0.01));
    expect(adreno.clockMhz, 650);

    final missing = AndroidMonitorParsers.parseGpuSection(
      'devfreq_node=/sys/class/devfreq/gpu\n',
    );
    expect(missing.percent, isNull);
    expect(missing.detail, isNotNull);
  });
}
