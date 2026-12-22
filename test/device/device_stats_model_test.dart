import 'package:flutter_test/flutter_test.dart';
import 'package:phone_intake_flutter/models/device.dart';

/// The extended stats model: provenance travels with values, wear is only
/// computed from two measured capacities, and reference values never produce
/// a wear number.
void main() {
  group('FieldProvenance', () {
    test('a measured value carries the source and the timestamp', () {
      final at = DateTime.utc(2026, 12, 22, 10, 30);
      final provenance = FieldProvenance(
        'ioreg AppleSmartBattery',
        measuredAt: at,
      );
      expect(provenance.source, 'ioreg AppleSmartBattery');
      expect(provenance.measuredAt, at);
      expect(provenance.reference, isFalse);
    });

    test('a reference value is marked as such, defaults are measured', () {
      const reference = FieldProvenance(
        'справочник ProductType',
        reference: true,
      );
      expect(reference.reference, isTrue);
      const measured = FieldProvenance('dumpsys battery');
      expect(measured.reference, isFalse);
    });
  });

  group('DeviceStats.wearPercent', () {
    test('computes from two measured capacities', () {
      expect(DeviceStats.wearPercent(4300, 4600), closeTo(93.5, 0.05));
      expect(DeviceStats.wearPercent(4600, 4600), 100.0);
    });

    test('never computes from missing or implausible values', () {
      expect(DeviceStats.wearPercent(null, 4600), isNull);
      expect(DeviceStats.wearPercent(4300, null), isNull);
      // A full-charge above the passport capacity is a broken reading, not
      // a negative wear.
      expect(DeviceStats.wearPercent(4700, 4600), isNull);
      expect(DeviceStats.wearPercent(0, 4600), isNull);
    });
  });

  group('DeviceStats copyWith', () {
    test('new extended fields copy without touching the others', () {
      const base = DeviceStats(
        model: 'Honor',
        batteryCycles: 12,
        provenance: {
          'batteryCycles': FieldProvenance('sysfs cycle_count'),
        },
      );
      final extended = base.copyWith(
        batteryVoltageMv: 4173,
        imei: '35••••',
        provenance: {
          'batteryVoltageMv': const FieldProvenance(
            'sysfs voltage_now',
            reference: false,
          ),
        },
      );
      expect(extended.batteryCycles, 12);
      expect(extended.batteryVoltageMv, 4173);
      expect(extended.imei, '35••••');
      // copyWith replaces the whole map (same semantics as `unavailable`):
      // callers merge explicitly when both sides matter.
      expect(extended.provenance.keys, ['batteryVoltageMv']);
      expect(
        extended.provenance['batteryVoltageMv']!.source,
        'sysfs voltage_now',
      );
    });
  });
}
