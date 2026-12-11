import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:shared_preferences/shared_preferences.dart';

import '../../core/app_logger.dart';
import '../../core/semver.dart';
import 'android_update_installer.dart';
import 'desktop_update_installer.dart';
import 'github_update_service.dart';
import 'update_controller.dart';

/// SharedPreferences-backed [UpdateCacheStore] (ETag, skipped version).
class PreferencesUpdateCacheStore implements UpdateCacheStore {
  PreferencesUpdateCacheStore(this.preferences);

  final SharedPreferences preferences;

  @override
  Future<String?> read(String key) async => preferences.getString(key);

  @override
  Future<void> write(String key, String value) async {
    await preferences.setString(key, value);
  }

  @override
  Future<void> remove(String key) async {
    await preferences.remove(key);
  }
}

/// Builds the updater for the current platform.
///
/// The manifest URL and the optional read-only token come from build-time
/// defines so no secret is ever committed:
///
/// ```sh
/// flutter build apk --dart-define=UPDATE_MANIFEST_URL=https://…/latest.json
/// ```
class UpdateBootstrap {
  const UpdateBootstrap._();

  /// `latest.json` published with the GitHub release.
  static const String manifestUrl = String.fromEnvironment(
    'UPDATE_MANIFEST_URL',
    defaultValue:
        'https://github.com/OWNER/diagnostics-app/releases/latest/download/latest.json',
  );

  /// Version baked into the build by the release pipeline.
  static const String versionString = String.fromEnvironment(
    'APP_VERSION',
    defaultValue: '1.0.0',
  );

  /// Key used inside `platforms` in the manifest.
  static String platformKey() {
    if (Platform.isAndroid) {
      final abi = _androidAbi();
      return 'android-$abi';
    }
    if (Platform.isMacOS) {
      return _isArm64() ? 'macos-aarch64' : 'macos-x86_64';
    }
    if (Platform.isWindows) return 'windows-x86_64';
    if (Platform.isLinux) return 'linux-x86_64';
    return 'unknown';
  }

  /// Directory where installers are downloaded and later installed from.
  static Directory downloadDirectory() {
    final base = Platform.environment['HOME'] ??
        Platform.environment['USERPROFILE'] ??
        Directory.systemTemp.path;
    if (Platform.isAndroid) {
      // The FileProvider exposes <files>/updates/.
      return Directory(p.join(base, 'files', 'updates'));
    }
    return Directory(p.join(base, 'Library', 'Application Support',
        'diagnostics-app', 'updates'));
  }

  static AppLogger logger() => AppLogger(
    directory: Directory(
      p.join(downloadDirectory().parent.path, 'logs'),
    ),
  );

  static Future<UpdateController> create({
    required SharedPreferences preferences,
    String? manifestUrlOverride,
    String? versionOverride,
  }) async {
    final installer = Platform.isAndroid
        ? AndroidUpdateInstaller()
        : DesktopUpdateInstaller(
            currentExecutablePath: Platform.resolvedExecutable,
          );

    final service = GithubUpdateService(
      manifestUrl: manifestUrlOverride ?? manifestUrl,
      currentVersion:
          AppVersion.tryParse(versionOverride ?? versionString) ??
          AppVersion.parse('0.0.0'),
      platformKey: platformKey(),
      installer: installer,
      cache: PreferencesUpdateCacheStore(preferences),
      logger: logger(),
      downloadDirectory: downloadDirectory(),
    );

    return UpdateController(
      service: service,
      logger: logger(),
      autoCheck: preferences.getBool('updater.autoCheck') ?? true,
    )..channel = _channelFrom(preferences.getString('updater.channel'));
  }

  static UpdateChannel _channelFrom(String? name) =>
      name == UpdateChannel.beta.name ? UpdateChannel.beta : UpdateChannel.stable;

  static bool _isArm64() {
    final arch = Platform.environment['PROCESSOR_ARCHITECTURE'];
    return arch == null || !arch.contains('x86');
  }

  static String _androidAbi() {
    // Flutter ships a single universal APK by default; the manifest publishes
    // `android-arm64` for devices and `android-universal` for everything else.
    const abi = String.fromEnvironment('ANDROID_ABI', defaultValue: 'arm64');
    return abi;
  }
}
