import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_displaymode/flutter_displaymode.dart';

/// Preferred refresh rate policy.
enum RefreshPolicy {
  /// Use the highest mode the display supports.
  auto,

  /// Always ask for 60 Hz, whatever the display can do.
  sixty,
}

/// Keeps the app on the highest refresh rate the device supports, dropping to
/// 60 Hz in power-save mode.
///
/// Android exposes display modes through `Display.getSupportedModes()`; the
/// plugin picks a mode with the same resolution and the highest refresh rate,
/// so asking for a higher rate never changes the resolution. Other platforms
/// already follow the display and only report their state here.
class DisplayModeController extends ChangeNotifier {
  DisplayModeController({this.policy = RefreshPolicy.auto});

  RefreshPolicy policy;

  /// Refresh rate currently in effect, in Hz.
  double? currentHz;

  /// Highest rate the panel supports, in Hz.
  double? maxHz;

  /// True when the platform reports power-save mode.
  bool powerSave = false;

  bool get isSupported => Platform.isAndroid;

  static const _powerChannel = MethodChannel('app.system/power');

  /// Reads the system power-save flag (Android only; false elsewhere).
  static Future<bool> readPowerSave() async {
    if (!Platform.isAndroid) return false;
    try {
      return await _powerChannel.invokeMethod<bool>('isPowerSaveMode') ?? false;
    } on PlatformException {
      return false;
    } on MissingPluginException {
      return false;
    }
  }

  /// Reads the display state and applies the policy.
  ///
  /// Safe to call on any platform and at any time: unsupported platforms keep
  /// their defaults and never throw.
  Future<void> apply({bool systemPowerSave = false}) async {
    powerSave = systemPowerSave;
    if (!isSupported) {
      // Desktop and iOS follow the display; report what Flutter is running at.
      currentHz = null;
      maxHz = null;
      notifyListeners();
      return;
    }
    try {
      final modes = await FlutterDisplayMode.supported;
      if (modes.isNotEmpty) {
        maxHz = modes
            .map((mode) => mode.refreshRate)
            .reduce((a, b) => a > b ? a : b);
      }
      final target = policy == RefreshPolicy.sixty || powerSave
          ? 60.0
          : maxHz;
      if (target != null) {
        await FlutterDisplayMode.setPreferredMode(
          _closestMode(modes, target),
        );
        currentHz = target;
      }
    } on Object catch (error) {
      // The platform may refuse the request (thermal limit, user setting);
      // the app keeps running at whatever rate the system chooses.
      debugPrint('DisplayMode: $error');
    }
    notifyListeners();
  }

  /// Mode with the requested rate, or the closest one below it.
  DisplayMode _closestMode(List<DisplayMode> modes, double target) {
    final matching = modes.where((mode) => mode.refreshRate == target);
    if (matching.isNotEmpty) return matching.first;
    final sorted = [...modes]
      ..sort((a, b) => b.refreshRate.compareTo(a.refreshRate));
    for (final mode in sorted) {
      if (mode.refreshRate <= target) return mode;
    }
    return sorted.last;
  }
}
