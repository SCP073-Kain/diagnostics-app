import 'package:flutter/foundation.dart' show defaultTargetPlatform;
import 'package:material_ui/material_ui.dart' show TargetPlatform;

/// Single registry of features that exist only in some builds.
///
/// Screens and services consult these flags instead of checking versions in
/// place: a stable rollback build simply reports `false` for everything
/// introduced after its build number, and the features come back untouched
/// when the user returns to a newer beta (their data is never deleted).
class FeatureFlags {
  FeatureFlags._();

  /// Build number of the running app; set once at startup.
  ///
  /// Null means "unknown" (e.g. a build made without the release pipeline) —
  /// every flag then stays enabled so nothing disappears unexpectedly.
  static int? installedBuild;

  /// Build that introduced the channel switch and the rollback wizard.
  static const int channelSwitchSinceBuild = 13;

  /// Build-time update channel define (`--dart-define=UPDATE_CHANNEL=beta`).
  ///
  /// Public builds leave it unset: they follow stable only, the channel
  /// picker is compiled out of the UI and a leftover `beta` preference is
  /// silently migrated to stable. Private beta builds set `beta` to restore
  /// the channel switch and the beta-aware update check.
  static const String updateChannelDefine = String.fromEnvironment(
    'UPDATE_CHANNEL',
  );

  /// Whether this build was compiled with the private beta channel enabled.
  ///
  /// A `const` so the compiler tree-shakes the whole beta surface (the
  /// channel picker, the beta preview statuses) out of public builds.
  static const bool privateBetaChannel = updateChannelDefine == 'beta';

  /// Whether the running build knows how to switch update channels.
  static bool get channelSwitching => _since(channelSwitchSinceBuild);

  /// Whether the manual rollback wizard (backup → download → uninstall) can
  /// run on this platform: Android drives its package manager, macOS opens a
  /// DMG the user installs by hand. Other desktops only get the explanation.
  static bool get rollbackWizard =>
      _since(channelSwitchSinceBuild) &&
      (defaultTargetPlatform == TargetPlatform.android ||
          defaultTargetPlatform == TargetPlatform.macOS);

  static bool _since(int build) {
    final installed = installedBuild;
    return installed == null || installed >= build;
  }
}
