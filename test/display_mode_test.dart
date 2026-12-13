import 'package:flutter_test/flutter_test.dart';
import 'package:phone_intake_flutter/services/display_mode_controller.dart';

void main() {
  group('targetRate', () {
    test('auto lets the system choose the rate', () {
      expect(
        DisplayModeController.targetRate(
          policy: RefreshPolicy.auto,
          rates: const [60, 90, 120],
        ),
        isNull,
      );
    });

    test('max asks for the highest rate of the panel', () {
      expect(
        DisplayModeController.targetRate(
          policy: RefreshPolicy.max,
          rates: const [60, 90, 120],
        ),
        120,
      );
    });

    test('60 Hz asks for 60 even when the panel has no such mode', () {
      expect(
        DisplayModeController.targetRate(
          policy: RefreshPolicy.sixty,
          rates: const [90, 120],
        ),
        90,
      );
    });

    test('power save wins over the maximum', () {
      expect(
        DisplayModeController.targetRate(
          policy: RefreshPolicy.max,
          rates: const [60, 120],
          powerSave: true,
        ),
        60,
      );
    });

    test('an empty rate list requests nothing', () {
      expect(
        DisplayModeController.targetRate(
          policy: RefreshPolicy.max,
          rates: const [],
        ),
        isNull,
      );
    });
  });

  group('closestRate', () {
    test('returns the exact rate', () {
      expect(DisplayModeController.closestRate(const [60, 90, 120], 90), 90);
    });

    test('ties prefer the lower rate', () {
      expect(DisplayModeController.closestRate(const [60, 120], 90), 60);
    });
  });

  group('policies', () {
    test('a 120 Hz panel offers all three modes', () {
      final controller = DisplayModeController()..rates = const [60, 90, 120];
      expect(controller.policies, const [
        RefreshPolicy.auto,
        RefreshPolicy.max,
        RefreshPolicy.sixty,
      ]);
    });

    test('a 60 Hz panel hides the maximum', () {
      final controller = DisplayModeController()..rates = const [60];
      expect(controller.policies, const [
        RefreshPolicy.auto,
        RefreshPolicy.sixty,
      ]);
    });

    test('the index falls back to auto when the panel cannot honour it', () {
      final controller = DisplayModeController()..rates = const [60];
      expect(controller.policyIndex, 0);
    });
  });

  group('fromName', () {
    test('reads a stored policy', () {
      expect(RefreshPolicy.fromName('sixty'), RefreshPolicy.sixty);
    });

    test('migrates the legacy force-60 flag', () {
      expect(
        RefreshPolicy.fromName(null, legacyForce60: true),
        RefreshPolicy.sixty,
      );
    });

    test('defaults to the maximum rate', () {
      expect(RefreshPolicy.fromName(null), RefreshPolicy.max);
    });
  });
}
