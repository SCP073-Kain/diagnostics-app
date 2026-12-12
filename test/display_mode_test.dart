import 'package:flutter_test/flutter_test.dart';
import 'package:phone_intake_flutter/services/display_mode_controller.dart';

/// Refresh-rate policy: the highest supported rate by default, 60 Hz in
/// battery saver or when the user limits it.
void main() {
  const panels = [60.0, 90.0, 120.0, 144.0, 165.0];

  group('rate selection', () {
    test('auto uses the panel maximum', () {
      for (final hz in panels) {
        expect(
          DisplayModeController.chooseRate(
            maxHz: hz,
            policy: RefreshPolicy.auto,
            powerSave: false,
          ),
          hz,
        );
      }
    });

    test('battery saver drops every panel to 60 Hz', () {
      for (final hz in panels) {
        expect(
          DisplayModeController.chooseRate(
            maxHz: hz,
            policy: RefreshPolicy.auto,
            powerSave: true,
          ),
          60,
          reason: '${hz.round()} Hz panel in power saving',
        );
      }
    });

    test('the 60 Hz policy also wins over auto', () {
      for (final hz in panels) {
        expect(
          DisplayModeController.chooseRate(
            maxHz: hz,
            policy: RefreshPolicy.sixty,
            powerSave: false,
          ),
          60,
        );
      }
    });

    test('a panel slower than 60 Hz keeps its own rate', () {
      expect(
        DisplayModeController.chooseRate(
          maxHz: 48,
          policy: RefreshPolicy.sixty,
          powerSave: true,
        ),
        48,
      );
    });
  });

  group('closest display mode', () {
    test('picks an exact match when the panel has it', () {
      expect(DisplayModeController.closestRate(panels, 120), 120);
    });

    test('never asks for more than the target', () {
      expect(DisplayModeController.closestRate([60, 90, 120], 60), 60);
      expect(DisplayModeController.closestRate([60, 90, 120], 100), 90);
      expect(DisplayModeController.closestRate([60, 90, 120], 165), 120);
    });

    test('falls back to the lowest mode when nothing is below the target', () {
      expect(DisplayModeController.closestRate([90, 120], 60), 90);
    });

    test('an empty list returns the target unchanged', () {
      expect(DisplayModeController.closestRate(const [], 120), 120);
    });
  });
}
