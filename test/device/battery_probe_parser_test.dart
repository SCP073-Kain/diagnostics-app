import 'package:flutter_test/flutter_test.dart';
import 'package:phone_intake_flutter/models/device.dart';
import 'package:phone_intake_flutter/services/device/battery_probe.dart';

const _fullJson = '{"probeVersion":"1.0.0","deviceSerial":"RF8N20ABCD",'
    '"capturedAtMs":1766395600000,'
    '"values":{"levelPct":83,"temperatureC":28.5,"voltageV":4.171,'
    '"status":2,"health":2,"plugged":2,"technology":"Li-poly",'
    '"cycleCount":356,"stateOfHealthPct":95,"manufacturingDateRaw":null,'
    '"chargeCounterUah":3886000,"capacityPct":83,"currentNowUa":-412000,'
    '"currentAverageUa":-380000,"energyCounterUwh":16200000,'
    '"estimatedFullChargeMah":4681},'
    '"estimates":["estimatedFullChargeMah"],'
    '"reasons":{"manufacturingDateRaw":"EXTRA_MISSING"}}';

void main() {
  group('BatteryProbeParser.parseJson', () {
    test('full report: values, estimates and reasons survive', () {
      final report = BatteryProbeParser.parseJson(_fullJson);
      expect(report, isNotNull);
      expect(report!.probeVersion, '1.0.0');
      expect(report.deviceSerial, 'RF8N20ABCD');
      expect(report.intValue('levelPct'), 83);
      expect(report.doubleValue('temperatureC'), 28.5);
      expect(report.doubleValue('voltageV'), 4.171);
      expect(report.intValue('status'), 2);
      expect(report.stringValue('technology'), 'Li-poly');
      expect(report.intValue('cycleCount'), 356);
      expect(report.intValue('stateOfHealthPct'), 95);
      expect(report.intValue('manufacturingDateRaw'), isNull);
      expect(report.intValue('chargeCounterUah'), 3886000);
      expect(report.intValue('currentNowUa'), -412000);
      expect(report.intValue('estimatedFullChargeMah'), 4681);
      expect(report.isEstimate('estimatedFullChargeMah'), isTrue);
      expect(report.isEstimate('levelPct'), isFalse);
      expect(report.reasons['manufacturingDateRaw'], 'EXTRA_MISSING');
    });

    test('missing fields stay null with their reasons (nothing invented)', () {
      const json = '{"probeVersion":"1.0.0","deviceSerial":null,'
          '"capturedAtMs":null,'
          '"values":{"levelPct":null,"temperatureC":null,"voltageV":null,'
          '"status":null,"health":null,"plugged":null,"technology":null,'
          '"cycleCount":null,"stateOfHealthPct":null,'
          '"manufacturingDateRaw":null,"chargeCounterUah":null,'
          '"capacityPct":null,"currentNowUa":null,"currentAverageUa":null,'
          '"energyCounterUwh":null,"estimatedFullChargeMah":null},'
          '"estimates":[],"reasons":{"currentNowUa":"PROPERTY_UNSUPPORTED",'
          '"cycleCount":"EXTRA_MISSING","stateOfHealthPct":'
          '"REFLECTION_UNAVAILABLE"}}';
      final report = BatteryProbeParser.parseJson(json);
      expect(report, isNotNull);
      expect(report!.intValue('levelPct'), isNull);
      expect(report.reasons['cycleCount'], 'EXTRA_MISSING');
      expect(report.reasons['currentNowUa'], 'PROPERTY_UNSUPPORTED');
      expect(report.reasons['stateOfHealthPct'], 'REFLECTION_UNAVAILABLE');
      expect(report.estimates, isEmpty);
    });

    test('garbage and non-JSON payloads return null', () {
      expect(BatteryProbeParser.parseJson(null), isNull);
      expect(BatteryProbeParser.parseJson(''), isNull);
      expect(
        BatteryProbeParser.parseJson('Not JSON at all'),
        isNull,
      );
      expect(BatteryProbeParser.parseJson('{"values": 42}'), isNull);
      expect(BatteryProbeParser.parseJson('[1,2,3]'), isNull);
      expect(
        BatteryProbeParser.parseJson('{"probeVersion":"1.0.0"}'),
        isNull, // no values object — not a report
      );
    });

    test('manufacturing date keeps raw long values', () {
      const json = '{"probeVersion":"1.0.0","deviceSerial":null,'
          '"capturedAtMs":null,"values":{"levelPct":50,"temperatureC":null,'
          '"voltageV":null,"status":null,"health":null,"plugged":null,'
          '"technology":null,"cycleCount":null,"stateOfHealthPct":null,'
          '"manufacturingDateRaw":1720000000000,"chargeCounterUah":null,'
          '"capacityPct":null,"currentNowUa":null,"currentAverageUa":null,'
          '"energyCounterUwh":null,"estimatedFullChargeMah":null},'
          '"estimates":[],"reasons":{}}';
      final report = BatteryProbeParser.parseJson(json)!;
      expect(report.intValue('manufacturingDateRaw'), 1720000000000);
    });
  });

  group('BatteryProbeParser.parseLogcat', () {
    const header = '12-22 14:00:00.123  1234  1234 I BATTERY_PROBE: ';

    test('single-line report with logcat header', () {
      final report = BatteryProbeParser.parseLogcat('$header$_fullJson');
      expect(report, isNotNull);
      expect(report!.intValue('cycleCount'), 356);
    });

    test('chunked report (#i/n#) reassembles in order', () {
      // Split the JSON into two payloads like the probe does.
      const payload = _fullJson;
      final cut = payload.indexOf('"estimates"');
      final line1 = '$header#1/2#${payload.substring(0, cut)}';
      final line2 = '$header#2/2#${payload.substring(cut)}';
      final report = BatteryProbeParser.parseLogcat('$line1\n$line2\n');
      expect(report, isNotNull);
      expect(report!.intValue('estimatedFullChargeMah'), 4681);
      expect(report.isEstimate('estimatedFullChargeMah'), isTrue);
    });

    test('noise and other tags are ignored', () {
      const stdout =
          '12-22 14:00:00.000  1  1 D OtherTag: hello\n'
          'Beginning of main buffer\n'
          '$header$_fullJson\n'
          '12-22 14:00:01.000  1  1 I BATTERY_PROBE: (noise without json)';
      final report = BatteryProbeParser.parseLogcat(stdout);
      expect(report, isNotNull);
      expect(report!.intValue('levelPct'), 83);
    });

    test('empty logcat yields null', () {
      expect(BatteryProbeParser.parseLogcat(''), isNull);
      expect(BatteryProbeParser.parseLogcat(null), isNull);
    });

    test('incomplete chunk set yields null (never merges half a report)', () {
      final cut = _fullJson.indexOf('"estimates"');
      final line1 = '$header#1/2#${_fullJson.substring(0, cut)}';
      expect(BatteryProbeParser.parseLogcat('$line1\n'), isNull);
    });
  });

  group('mergeProbeStats', () {
    const base = DeviceStats(
      manufacturer: 'HUAWEI',
      model: 'AE3UVB6311002931',
      batteryLevel: 80,
      batteryTemperatureC: 33.4,
      batteryVoltageMv: 4220,
      batteryCurrentMa: 300,
      batteryCycles: null,
      batteryFullChargeCapacityMah: 5100,
      batteryDesignCapacityMah: 5200,
      ramTotalKb: 7724780,
      storageTotalBytes: 1,
      provenance: {
        'batteryVoltageMv': FieldProvenance('dumpsys battery (лимит зарядки)'),
        'batteryCycles': FieldProvenance('sysfs cycle_count'),
      },
    );

    test('probe values override dumpsys/sysfs, sources stay for the rest', () {
      final report = BatteryProbeParser.parseJson(_fullJson)!;
      final merged = mergeProbeStats(base, report);
      expect(merged.batteryLevel, 83);
      expect(merged.batteryTemperatureC, 28.5);
      expect(merged.batteryVoltageMv, 4171);
      expect(merged.batteryCurrentMa, -412);
      expect(merged.batteryCycles, 356);
      expect(merged.batteryFullChargeCapacityMah, 4681);
      // Wear derives from the measured state-of-health: 100 − 95.
      expect(merged.batteryWearPercent, 5.0);
      expect(merged.charging, isTrue); // plugged: 2
      expect(merged.chargeStatus, 'charging');
      // Non-battery fields ride over untouched.
      expect(merged.manufacturer, 'HUAWEI');
      expect(merged.ramTotalKb, 7724780);
      expect(merged.batteryDesignCapacityMah, 5200);
    });

    test('provenance names the probe as the value source', () {
      final report = BatteryProbeParser.parseJson(_fullJson)!;
      final merged = mergeProbeStats(base, report);
      expect(
        merged.provenance['batteryLevel']?.source,
        'зонд батареи (BATTERY_PROBE)',
      );
      expect(
        merged.provenance['batteryVoltageMv']?.source,
        'зонд батареи (BATTERY_PROBE)',
      );
      expect(
        merged.provenance['batteryFullChargeCapacityMah']?.source,
        'зонд батареи (оценка)',
      );
      expect(
        merged.provenance['batteryWearPercent']?.source,
        'зонд батареи (BATTERY_PROBE)',
      );
    });

    test('null probe values never erase base values', () {
      const json = '{"probeVersion":"1.0.0","deviceSerial":null,'
          '"capturedAtMs":null,'
          '"values":{"levelPct":null,"temperatureC":null,"voltageV":null,'
          '"status":null,"health":null,"plugged":null,"technology":null,'
          '"cycleCount":null,"stateOfHealthPct":null,'
          '"manufacturingDateRaw":null,"chargeCounterUah":null,'
          '"capacityPct":null,"currentNowUa":null,"currentAverageUa":null,'
          '"energyCounterUwh":null,"estimatedFullChargeMah":null},'
          '"estimates":[],"reasons":{"levelPct":"EXTRA_MISSING"}}';
      final report = BatteryProbeParser.parseJson(json)!;
      final merged = mergeProbeStats(base, report);
      expect(merged.batteryLevel, 80);
      expect(merged.batteryTemperatureC, 33.4);
      expect(merged.batteryVoltageMv, 4220);
      expect(merged.batteryCycles, isNull);
      expect(merged.batteryWearPercent, isNull);
    });

    test('null base: the probe report alone builds a stats snapshot', () {
      final report = BatteryProbeParser.parseJson(_fullJson)!;
      final merged = mergeProbeStats(null, report);
      expect(merged.batteryLevel, 83);
      expect(merged.batteryFullChargeCapacityMah, 4681);
      expect(merged.batteryWearPercent, 5.0);
      expect(merged.provenance['batteryCycles'], isNotNull);
    });

    test('status/health names map from the BatteryManager indexes', () {
      const json = '{"probeVersion":"1.0.0","deviceSerial":null,'
          '"capturedAtMs":null,'
          '"values":{"levelPct":40,"temperatureC":null,"voltageV":null,'
          '"status":3,"health":3,"plugged":0,"technology":null,'
          '"cycleCount":null,"stateOfHealthPct":null,'
          '"manufacturingDateRaw":null,"chargeCounterUah":null,'
          '"capacityPct":null,"currentNowUa":null,"currentAverageUa":null,'
          '"energyCounterUwh":null,"estimatedFullChargeMah":null},'
          '"estimates":[],"reasons":{}}';
      final merged = mergeProbeStats(
        null,
        BatteryProbeParser.parseJson(json)!,
      );
      expect(merged.chargeStatus, 'discharging');
      expect(merged.batteryHealth, 'overheat');
      expect(merged.charging, isFalse);
    });
  });
}
