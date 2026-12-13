import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_displaymode/flutter_displaymode.dart';

/// Preferred refresh rate policy.
enum RefreshPolicy {
  /// Let the system choose the rate the content needs.
  auto,

  /// Ask for the highest rate the panel supports.
  max,

  /// Always ask for 60 Hz, whatever the display can do.
  sixty;

  /// Reads a stored policy name.
  ///
  /// Older builds stored only the `display.force60` flag, so it is used as the
  /// fallback and never resets a valid choice.
  static RefreshPolicy fromName(String? name, {bool legacyForce60 = false}) {
    for (final policy in RefreshPolicy.values) {
      if (policy.name == name) return policy;
    }
    return legacyForce60 ? RefreshPolicy.sixty : RefreshPolicy.max;
  }
}

/// Applies the refresh-rate policy and reports what the display really does.
///
/// Android exposes display modes through `Display.getSupportedModes()`; the
/// plugin picks a mode with the same resolution and the highest refresh rate,
/// so asking for a higher rate never changes the resolution. Other platforms
/// already follow the display and only report their state here.
class DisplayModeController extends ChangeNotifier {
  DisplayModeController({this.policy = RefreshPolicy.max});

  RefreshPolicy policy;

  /// Refresh rates the panel can switch to, ascending, without the "auto"
  /// pseudo-mode the plugin adds.
  List<double> rates = const [];

  /// Rate the app asked the system for; null when the system decides.
  double? requestedHz;

  /// Rate the display actually runs at, as reported by the platform.
  double? currentHz;

  /// Highest rate the panel supports, in Hz.
  double? get maxHz => rates.isEmpty ? null : rates.last;

  /// True when the platform reports power-save mode.
  bool powerSave = false;

  /// True when the system runs the app below the rate it was asked for.
  bool get rateMismatch =>
      requestedHz != null &&
      currentHz != null &&
      requestedHz!.round() != currentHz!.round();

  bool get isSupported => Platform.isAndroid;

  /// Policies worth offering on this panel.
  ///
  /// "Max" is hidden when the panel cannot go above 60 Hz, and "60 Hz" is
  /// hidden when the panel has no such mode at all.
  List<RefreshPolicy> get policies => [
    RefreshPolicy.auto,
    if ((maxHz ?? 0) > 60) RefreshPolicy.max,
    if (rates.isEmpty || closestRate(rates, 60) == 60) RefreshPolicy.sixty,
  ];

  /// Index of [policy] in [policies]; 0 when the panel cannot honour it.
  int get policyIndex {
    final index = policies.indexOf(policy);
    return index < 0 ? 0 : index;
  }

  static const _powerChannel = MethodChannel('app.system/power');
  static const _frameRateChannel = MethodChannel('app.display/frame_rate');

  /// Votes for [rate] on the window surface; null clears the vote.
  ///
  /// Vendors that ignore the preferred display mode still route this vote to
  /// the display manager, so the panel keeps the rate without a touch.
  static Future<void> _requestFrameRate(double? rate) async {
    try {
      await _frameRateChannel.invokeMethod<bool>('setFrameRate', {
        'rate': rate ?? 0.0,
      });
    } on PlatformException {
      // Older Android versions have no per-surface vote.
    } on MissingPluginException {
      // Not an Android build.
    }
  }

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

  /// Rate to request for [policy]; null means "let the system decide".
  static double? targetRate({
    required RefreshPolicy policy,
    required List<double> rates,
    bool powerSave = false,
  }) {
    if (rates.isEmpty || policy == RefreshPolicy.auto) return null;
    if (powerSave || policy == RefreshPolicy.sixty) {
      return closestRate(rates, 60);
    }
    return rates.last;
  }

  /// Rate from [rates] closest to [target]; ties prefer the lower rate.
  static double closestRate(List<double> rates, double target) {
    var best = rates.first;
    var bestDelta = (best - target).abs();
    for (final rate in rates.skip(1)) {
      final delta = (rate - target).abs();
      if (delta < bestDelta || (delta == bestDelta && rate < best)) {
        best = rate;
        bestDelta = delta;
      }
    }
    return best;
  }

  /// Reads the display state, applies the policy and refreshes [currentHz].
  ///
  /// Safe to call on any platform and at any time: unsupported platforms keep
  /// their defaults and never throw.
  Future<void> apply({bool systemPowerSave = false}) async {
    powerSave = systemPowerSave;
    if (!isSupported) {
      // Desktop and iOS follow the display; there is nothing to report.
      currentHz = null;
      requestedHz = null;
      rates = const [];
      notifyListeners();
      return;
    }
    try {
      final modes = (await FlutterDisplayMode.supported)
          .where((mode) => mode.refreshRate > 0)
          .toList();
      rates = {for (final mode in modes) mode.refreshRate}.toList()..sort();
      final target = targetRate(
        policy: policy,
        rates: rates,
        powerSave: powerSave,
      );
      await FlutterDisplayMode.setPreferredMode(
        target == null ? DisplayMode.auto : _closestMode(modes, target),
      );
      await _requestFrameRate(target);
      requestedHz = target;
      final active = await FlutterDisplayMode.active;
      currentHz = active.refreshRate > 0 ? active.refreshRate : null;
    } on Object catch (error) {
      // The platform may refuse the request (thermal limit, user setting);
      // the app keeps running at whatever rate the system chooses.
      debugPrint('DisplayMode: $error');
    }
    notifyListeners();
  }

  /// Mode with the requested rate, or the closest one.
  DisplayMode _closestMode(List<DisplayMode> modes, double target) {
    final rate = closestRate([
      for (final mode in modes) mode.refreshRate,
    ], target);
    return modes.firstWhere((mode) => mode.refreshRate == rate);
  }
}
