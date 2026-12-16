import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// Regressions for the Honor 120 Hz refresh-rate fix (UI polish 2):
/// - the manifest must declare `android:appCategory` so the system does not
///   classify the app into the 60 Hz "normal" frame-rate category;
/// - `MainActivity.setFrameRate` must keep voting on the window surface:
///   Honor ignores `preferredDisplayModeId`, so the per-surface vote is the
///   only thing that lifts the panel above the MagicOS 60 Hz default.
void main() {
  test('manifest declares the productivity app category', () {
    final manifest = File('android/app/src/main/AndroidManifest.xml')
        .readAsStringSync();
    expect(manifest, contains('android:appCategory="productivity"'));
  });

  test('MainActivity keeps the surface frame-rate vote', () {
    final activity = File(
      'android/app/src/main/kotlin/com/example/phone_intake_flutter/'
      'MainActivity.kt',
    ).readAsStringSync();
    expect(activity, contains('setFrameRate'));
    expect(activity, contains('FRAME_RATE_COMPATIBILITY'));
  });
}
