/// Full backup of user data used by the channel-switch rollback wizard.
///
/// The `journal` list keeps exactly the record format of the regular journal
/// export, so the existing import path validates and merges it unchanged; the
/// extra `settings` map carries the whitelisted preference keys. Unknown
/// entries are preserved on import, which is what makes returning to a beta
/// lossless.
class DataBackup {
  DataBackup._();

  static const int version = 2;
  static const String kind = 'channel-switch-backup';

  /// Builds the backup payload from already-validated parts.
  static Map<String, Object?> build({
    required List<Object?> journal,
    required Map<String, Object?> settings,
    required String appVersion,
  }) => {
    'kind': kind,
    'schema': version,
    'app_version': appVersion,
    'journal': journal,
    'settings': settings,
  };

  /// Splits a decoded backup into journal records and settings.
  ///
  /// Returns null when [decoded] is not a backup document (a plain journal
  /// list stays on the regular import path).
  static (List<Object?>, Map<String, Object?>)? parse(Object? decoded) {
    if (decoded is! Map) return null;
    if (decoded['kind'] != kind) return null;
    final journal = decoded['journal'];
    final settings = decoded['settings'];
    if (journal is! List) return null;
    return (
      journal,
      settings is Map
          ? Map<String, Object?>.from(settings)
          : <String, Object?>{},
    );
  }
}
