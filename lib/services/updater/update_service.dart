import 'dart:io';

import '../../core/semver.dart';
import 'update_manifest.dart';

/// Which update channel the user follows.
enum UpdateChannel { stable, beta }

/// Persistent bits the updater needs between runs (ETag, skipped version, and
/// the last release payload so a `304 Not Modified` is not mistaken for
/// "no releases").
abstract class UpdateCacheStore {
  Future<String?> read(String key);
  Future<void> write(String key, String value);
  Future<void> remove(String key);
}

/// In-memory store used by tests and as a fallback.
class MemoryUpdateCacheStore implements UpdateCacheStore {
  final Map<String, String> _values = {};

  @override
  Future<String?> read(String key) async => _values[key];

  @override
  Future<void> write(String key, String value) async => _values[key] = value;

  @override
  Future<void> remove(String key) async => _values.remove(key);
}

/// Why an update check or download failed.
enum UpdateErrorKind {
  network,
  rateLimited,
  manifest,
  noArtifact,
  hashMismatch,
  signature,
  downgrade,
  noSpace,
  permission,
  install,
  cancelled,
  unknown,
}

class UpdateException implements Exception {
  UpdateException(this.kind, this.message, [this.cause]);

  final UpdateErrorKind kind;
  final String message;
  final Object? cause;

  /// Short, user-facing explanation.
  ///
  /// Kept in English for logs and crash reports; the UI shows a localized text
  /// derived from [kind] (see `updateErrorLabel`).
  String get userMessage => switch (kind) {
    UpdateErrorKind.network =>
      'Cannot reach the update server. Check the connection and retry.',
    UpdateErrorKind.rateLimited =>
      'The update server is rate limiting requests. Try again later.',
    UpdateErrorKind.manifest =>
      'Could not read the update description. Check the manifest URL and the '
          'release repository.',
    UpdateErrorKind.noArtifact =>
      'No update is published for this platform.',
    UpdateErrorKind.hashMismatch =>
      'The file checksum does not match. The download was cancelled.',
    UpdateErrorKind.signature =>
      'The file signature is invalid. Installation cancelled.',
    UpdateErrorKind.downgrade =>
      'The published version is not newer than the installed one.',
    UpdateErrorKind.noSpace =>
      'Not enough free space to download the update.',
    UpdateErrorKind.permission =>
      'Allow installs from this app: Settings -> Apps -> Intake diagnostics -> '
          'Install unknown apps.',
    UpdateErrorKind.install => 'Could not install the update.',
    UpdateErrorKind.cancelled => 'Download cancelled.',
    UpdateErrorKind.unknown => 'Unknown update error.',
  };

  @override
  String toString() => 'UpdateException(${kind.name}): $message';
}

/// Result of a successful check.
class UpdateInfo {
  const UpdateInfo({
    required this.manifest,
    required this.artifact,
    required this.platformKey,
  });

  final UpdateManifest manifest;
  final UpdateArtifact artifact;
  final String platformKey;

  AppVersion get version => manifest.version;
  String get notes => manifest.notes;
  String? get releaseUrl => manifest.releaseUrl;
}

/// Progress of an in-flight download.
class DownloadProgress {
  const DownloadProgress({
    required this.received,
    required this.total,
    this.bytesPerSecond = 0,
  });

  final int received;
  final int? total;
  final double bytesPerSecond;

  double? get fraction {
    final size = total;
    if (size == null || size <= 0) return null;
    return (received / size).clamp(0, 1);
  }
}

/// What switching to a channel means for the running build.
///
/// Decided by the monotonic build number (versionCode) when both the
/// installed build and the channel candidate publish one; otherwise falls
/// back to SemVer comparison.
enum ChannelMove {
  /// The channel has a build the system will accept over the running one.
  updateAvailable,

  /// The running build already matches or outranks the channel.
  alreadyNewest,

  /// The channel's newest build is older than the installed one: Android
  /// would reject it as `INSTALL_FAILED_VERSION_DOWNGRADE`. Returning to this
  /// channel requires a newer rollback release or the manual wizard.
  rollbackNeeded,
}

/// Outcome of inspecting one channel for the settings screen.
class ChannelStatus {
  const ChannelStatus({
    required this.channel,
    required this.move,
    this.candidateVersion,
    this.candidateBuildNumber,
  });

  final UpdateChannel channel;
  final ChannelMove move;

  /// Newest version the channel currently offers, when known.
  final AppVersion? candidateVersion;

  /// Its published build number, when the release metadata carries one.
  final int? candidateBuildNumber;
}

/// Platform-independent updater contract.
///
/// The UI talks to this interface only; platform code (Android installer,
/// macOS bundle swap) is injected as [UpdateInstaller].
abstract class UpdateService {
  /// Version of the running application.
  AppVersion get currentVersion;

  /// Fetches `latest.json` and reports a newer version when one exists.
  ///
  /// Returns `null` when the app is up to date. Sends `If-None-Match` with the
  /// stored ETag, so a repeat check costs no API quota when nothing changed.
  Future<UpdateInfo?> check({bool force = false});

  /// Downloads [info] to a temp file, resuming a previous partial download.
  ///
  /// [onProgress] fires while bytes arrive; [pause] and [cancel] are observed
  /// between chunks.
  Future<File> download(
    UpdateInfo info, {
    void Function(DownloadProgress progress)? onProgress,
  });

  /// Verifies size, SHA-256 and (where available) the detached signature.
  Future<bool> verify(File file, UpdateInfo info);

  /// Hands the verified file to the platform installer.
  Future<void> install(File file, UpdateInfo info);

  /// Rolls back to the previously installed version where the platform allows.
  Future<bool> rollback();
}

/// Platform installer abstraction.
abstract class UpdateInstaller {
  /// Whether this platform can install without user interaction.
  bool get supportsSilentInstall;

  /// Installs [file]. Throws [UpdateException] on failure.
  Future<void> install(File file, UpdateInfo info);

  /// Restores the previous version if one was kept.
  Future<bool> rollback();
}
