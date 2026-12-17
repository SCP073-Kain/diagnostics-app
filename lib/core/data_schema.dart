import 'package:shared_preferences/shared_preferences.dart';

/// Version of the persisted user data.
///
/// Old builds safely ignore preference keys they do not know, so data written
/// by a newer build never breaks them. A newer build migrates stored data
/// forward here; backward migrations are deliberately not provided — moving
/// to an older build goes through the channel-switch backup instead.
class DataSchema {
  DataSchema._();

  /// Current schema version.
  static const int current = 3;

  static const String _versionKey = 'data.schema_version';

  /// Schema version of the stored data; data written before the scheme reads
  /// as version 1.
  static int read(SharedPreferences preferences) =>
      preferences.getInt(_versionKey) ?? 1;

  /// Migrates stored data forward to [current].
  static Future<void> migrate(SharedPreferences preferences) async {
    var version = read(preferences);
    if (version < 3) {
      // 2 → 3: the theme gains the system-following mode. An explicit
      // light/dark choice moves to the new key regardless of the schema the
      // data was written under; data without an explicit choice keeps the
      // light default it always rendered with (fresh installs switch to the
      // system-following default).
      if (preferences.getString(_themeModeKey) == null) {
        final legacy = preferences.getBool(_legacyThemeKey);
        if (legacy != null) {
          await preferences.setString(
            _themeModeKey,
            legacy ? _themeModeDark : _themeModeLight,
          );
        } else if (version < 2) {
          // Fresh install (no schema marker, no explicit choice).
          await preferences.setString(_themeModeKey, _themeModeSystem);
        }
      }
      version = 3;
    }
    await preferences.setInt(_versionKey, current);
  }

  // Theme mode values shared with the app state (same storage semantics).
  static const String _themeModeKey = 'diag_theme_mode_v7';
  static const String _legacyThemeKey = 'diag_theme_v6';
  static const String _themeModeSystem = 'system';
  static const String _themeModeLight = 'light';
  static const String _themeModeDark = 'dark';
}
