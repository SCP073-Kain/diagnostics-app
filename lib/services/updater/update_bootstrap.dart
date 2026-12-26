import 'dart:async';
import 'dart:ffi' show Abi;
import 'dart:io';

import 'package:flutter/foundation.dart' show visibleForTesting;
import 'package:flutter/services.dart'
    show MissingPluginException, PlatformException;
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../core/app_logger.dart';
import '../../core/feature_flags.dart';
import '../../core/semver.dart';
import 'android_update_installer.dart';
import 'desktop_update_installer.dart';
import 'github_releases_client.dart';
import 'github_update_service.dart';
import 'update_controller.dart';
import 'update_service.dart';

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

  /// Public repository that hosts the releases. The updater reads it through
  /// the GitHub REST API. The legacy mirror
  /// (`diagnostics-app-releases`) is still checked by installed 1.1.x builds;
  /// new builds point here.
  static const String releasesOwner = String.fromEnvironment(
    'UPDATE_RELEASES_OWNER',
    defaultValue: 'SCP073-Kain',
  );

  static const String releasesRepo = String.fromEnvironment(
    'UPDATE_RELEASES_REPO',
    defaultValue: 'diagnostics-app',
  );

  /// Version baked into the build by the release pipeline.
  ///
  /// Used only where the platform cannot report the installed version; Android
  /// reads the real one from the package manager instead.
  static const String versionString = String.fromEnvironment(
    'APP_VERSION',
    defaultValue: '1.0.0',
  );

  /// Overrides the Android platform check in [displayVersion] for host tests.
  ///
  /// `null` uses the real host platform (`Platform.isAndroid`).
  @visibleForTesting
  static bool? isAndroidOverride;

  /// Version shown in the UI: what the system reports for the installed
  /// package on Android, or [versionString] when the platform has no answer.
  ///
  /// The build number is deliberately not appended. Channel errors degrade to
  /// the fallback instead of crashing startup.
  static Future<String> displayVersion({
    AndroidUpdateInstaller? androidInstaller,
  }) async {
    if (isAndroidOverride ?? Platform.isAndroid) {
      try {
        final installed = await (androidInstaller ?? AndroidUpdateInstaller())
            .installedVersion();
        if (installed != null) return installed.toString();
      } on PlatformException {
        // No package-manager answer; fall through to the compile-time default.
      } on MissingPluginException {
        // The installer plugin is not registered; use the compile-time default.
      }
    }
    return versionString;
  }

  /// Build number (versionCode) of the running app on Android; null elsewhere.
  ///
  /// [FeatureFlags] uses it to decide which features exist in this build.
  static Future<int?> installedBuildNumber() async {
    if (!Platform.isAndroid) return null;
    final version = await AndroidUpdateInstaller().installedVersion();
    return version?.buildNumber;
  }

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
    if (Platform.isLinux) {
      // The package format decides how the update is installed, so the key
      // must name the format the running build actually is.
      return linuxPlatformKey(
        appImage: (Platform.environment['APPIMAGE'] ?? '').trim().isNotEmpty,
        debInstall: Platform.resolvedExecutable.startsWith(
          '/opt/diagnostics-app/',
        ),
        arm64: isArm64Host(),
      );
    }
    return 'unknown';
  }

  /// Whether the running binary is an ARM64 build.
  ///
  /// `Abi.current()` reports the ABI of the compiled binary, which matches
  /// the architecture of the published packages.
  static bool isArm64Host() {
    final abi = Abi.current().toString();
    return abi.contains('arm64') || abi.contains('aarch64');
  }

  /// Format-specific Linux platform key: `linux-<arch>-<format>`.
  ///
  /// * `appimage` — the app runs from an `.AppImage` (`APPIMAGE` is set);
  /// * `deb` — the app is installed under `/opt/diagnostics-app/`;
  /// * `tar.gz` — anything else, which does not support auto-update.
  static String linuxPlatformKey({
    required bool appImage,
    required bool debInstall,
    required bool arm64,
  }) {
    final arch = arm64 ? 'aarch64' : 'x86_64';
    final format = appImage ? 'appimage' : (debInstall ? 'deb' : 'tar.gz');
    return 'linux-$arch-$format';
  }

  /// Directory where installers are downloaded and later installed from.
  ///
  /// Android uses the app support directory (`<app>/files`), which is exactly
  /// what the FileProvider exposes as `files/updates`, so the downloaded APK
  /// can be handed to the system installer without a copy.
  static Future<Directory> resolveDownloadDirectory() async {
    if (Platform.isAndroid) {
      final base = await getApplicationSupportDirectory();
      return Directory(p.join(base.path, 'updates'));
    }
    final base = await getApplicationSupportDirectory();
    return Directory(p.join(base.path, 'updates'));
  }

  static Future<AppLogger> resolveLogger() async {
    final dir = await resolveDownloadDirectory();
    return AppLogger(directory: Directory(p.join(dir.parent.path, 'logs')));
  }

  static Future<UpdateController> create({
    required SharedPreferences preferences,
    String? manifestUrlOverride,
    String? versionOverride,
  }) async {
    final androidInstaller = Platform.isAndroid
        ? AndroidUpdateInstaller()
        : null;
    final logger = await resolveLogger();
    final UpdateInstaller installer =
        androidInstaller ??
        DesktopUpdateInstaller(
          currentExecutablePath: Platform.resolvedExecutable,
          appImagePath: _appImagePath(),
          isDebInstall: Platform.resolvedExecutable.startsWith(
            '/opt/diagnostics-app/',
          ),
          // Install steps are best effort (quarantine stripping, volume
          // cleanup); their outcome must reach updater.log for diagnostics.
          onLog: (message) => unawaited(logger.info(message)),
        );

    final downloadDirectory = await resolveDownloadDirectory();

    // One store for the ETag, the skipped version and the cached release
    // payload, so a `304 Not Modified` can be resolved without a second request.
    final cache = PreferencesUpdateCacheStore(preferences);

    // The installed version comes from the platform: a build produced without
    // `--dart-define=APP_VERSION` would otherwise believe it is 1.0.0 and offer
    // a downgrade, which Android rejects as a corrupted package.
    final installedVersion = await androidInstaller?.installedVersion();

    final service = GithubUpdateService(
      manifestUrl: manifestUrlOverride ?? '',
      currentVersion:
          installedVersion ??
          AppVersion.tryParse(versionOverride ?? versionString) ??
          AppVersion.parse('0.0.0'),
      platformKey: platformKey(),
      installer: installer,
      cache: cache,
      logger: logger,
      downloadDirectory: downloadDirectory,
      releases: GithubReleasesClient(
        owner: releasesOwner,
        repo: releasesRepo,
        logger: logger,
        cache: cache,
      ),
    );

    final savedChannel = preferences.getString('updater.channel');
    final controller = UpdateController(
      service: service,
      logger: logger,
      // Check on launch, then at most every 12 hours.
      checkInterval: const Duration(hours: 12),
      autoCheck: preferences.getBool('updater.autoCheck') ?? true,
    )..channel = normalizeSavedChannel(savedChannel);

    // Public build: silently migrate a leftover beta preference to stable,
    // so the stored value matches the channel the checks actually follow.
    if (!FeatureFlags.privateBetaChannel &&
        savedChannel == UpdateChannel.beta.name) {
      await preferences.setString('updater.channel', UpdateChannel.stable.name);
      await logger.info(
        'The beta channel is not available in this build: the saved '
        'preference was migrated to stable.',
      );
    }
    return controller;
  }

  /// Maps a saved `updater.channel` to the channel this build follows.
  ///
  /// Public builds always follow stable: a leftover `beta` preference is
  /// dropped (the caller rewrites the stored value to `stable`). Private
  /// beta builds (`--dart-define=UPDATE_CHANNEL=beta`) keep the saved choice.
  static UpdateChannel normalizeSavedChannel(String? name) {
    if (!FeatureFlags.privateBetaChannel) return UpdateChannel.stable;
    return name == UpdateChannel.beta.name
        ? UpdateChannel.beta
        : UpdateChannel.stable;
  }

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

  /// Path of the running `.AppImage`, or null when the app was started
  /// without one (an extracted build, or a `.deb` install).
  static String? _appImagePath() {
    final value = Platform.environment['APPIMAGE']?.trim() ?? '';
    return value.isEmpty ? null : value;
  }
}
