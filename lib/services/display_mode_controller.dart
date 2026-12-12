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

  /// Rate to request for a panel that can do [maxHz].
  ///
  /// Power saving and the explicit 60 Hz policy both drop to 60 Hz; a panel
  /// that cannot reach 60 Hz keeps its own maximum.
  static double chooseRate({
    required double maxHz,
    required RefreshPolicy policy,
    required bool powerSave,
  }) {
    if (policy == RefreshPolicy.sixty || powerSave) {
      return maxHz < 60 ? maxHz : 60;
    }
    return maxHz;
  }

  /// The rate from [rates] closest to [target] without exceeding it.
  static double closestRate(Iterable<double> rates, double target) {
    final sorted = rates.toList()..sort((a, b) => b.compareTo(a));
    if (sorted.isEmpty) return target;
    for (final rate in sorted) {
      if (rate <= target) return rate;
    }
    return sorted.last;
  }

  /// Reads the system power-save flag (Android and iOS; false elsewhere).
  static Future<bool> readPowerSave() async {
    if (!Platform.isAndroid && !Platform.isIOS) return false;
    try {
      return await _powerChannel.invokeMethod<bool>('isPowerSaveMode') ?? false;
    } on PlatformException {
      return false;
    } on MissingPluginException {
      return false;
    }
  }

  /// Calls [onChanged] when the system toggles power saving while the app runs.
  ///
  /// Android delivers this through the lifecycle resume; iOS posts
  /// `NSProcessInfoPowerStateDidChange`, forwarded by the runner.
  static void observePowerStateChanges(VoidCallback onChanged) {
    _powerChannel.setMethodCallHandler((call) async {
      if (call.method == 'powerStateChanged') onChanged();
      return null;
    });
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
      if (maxHz != null) {
        final target = chooseRate(
          maxHz: maxHz!,
          policy: policy,
          powerSave: powerSave,
        );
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
    final rate = closestRate(modes.map((mode) => mode.refreshRate), target);
    return modes.firstWhere(
      (mode) => mode.refreshRate == rate,
      orElse: () => modes.first,
    );
  }
}
