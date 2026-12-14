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
  static const int current = 2;

  static const String _versionKey = 'data.schema_version';

  /// Schema version of the stored data; data written before the scheme reads
  /// as version 1.
  static int read(SharedPreferences preferences) =>
      preferences.getInt(_versionKey) ?? 1;

  /// Migrates stored data forward to [current].
  static Future<void> migrate(SharedPreferences preferences) async {
    var version = read(preferences);
    if (version < 2) {
      // 1 → 2: first schema-aware build. Nothing to transform — every store
      // key keeps its format — the marker only tells later migrations which
      // steps this data has already passed.
      version = 2;
    }
    await preferences.setInt(_versionKey, current);
  }
}
