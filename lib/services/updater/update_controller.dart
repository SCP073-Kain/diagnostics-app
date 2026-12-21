import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';

import '../../core/app_logger.dart';
import '../../core/feature_flags.dart';
import '../../core/semver.dart';
import 'android_update_installer.dart';
import 'github_releases_client.dart' show GithubRelease, ReleaseChannel;
import 'github_update_service.dart';
import 'update_manifest.dart';
import 'update_service.dart';

/// What the UI should show right now.
enum UpdatePhase {
  idle,
  checking,
  available,
  downloading,
  verifying,
  readyToInstall,
  installing,
  upToDate,
  failed,
}

/// Drives the updater and exposes it to the UI.
///
/// Owns the twelve-hour background check, the download lifecycle and the
/// user decisions (update now / later / skip). The UI listens to this object
/// and never talks to HTTP or the filesystem directly.
class UpdateController extends ChangeNotifier {
  UpdateController({
    required this.service,
    required this.logger,
    this.checkInterval = const Duration(hours: 12),
    this.autoCheck = true,
  });

  final GithubUpdateService service;
  final AppLogger logger;
  final Duration checkInterval;

  bool autoCheck;
  bool autoInstall = false;

  UpdateChannel _channel = UpdateChannel.stable;

  /// Channel the user follows.
  ///
  /// Assignments reach the service: the check itself runs there, and a
  /// channel that exists only on the controller would keep checking the
  /// stable endpoint while the settings say beta.
  UpdateChannel get channel => _channel;
  set channel(UpdateChannel value) {
    _channel = value;
    service.channel = value;
  }

  /// Notified when the channel changes, so the caller can persist it.
  void Function(UpdateChannel channel)? onChannelChanged;

  /// Latest stable version reported by the release repository.
  ///
  /// Used to warn that leaving the beta channel may be a downgrade.
  AppVersion? latestStable;

  /// Cached per-channel status shown on the settings screen.
  List<ChannelStatus>? channelStatuses;

  UpdatePhase phase = UpdatePhase.idle;
  UpdateInfo? info;
  DownloadProgress? progress;
  UpdateException? error;
  DateTime? lastChecked;

  /// True once the platform installer took over (the macOS DMG is mounted).
  bool installHandedOff = false;

  /// True when the handed-off install replaced the AppImage in place: the
  /// new build was started detached and this instance has to exit.
  bool installHandedOffAppImage = false;

  /// Host flag and exit hook for the Linux in-place restart; injectable so
  /// tests can drive the Linux path anywhere.
  bool isLinuxHost = Platform.isLinux;
  void Function(int code)? onExit;

  /// Grace period between the handoff notification and the exit, so the
  /// dialog can show the «restarting» state for a moment.
  Duration restartGrace = const Duration(seconds: 2);

  Timer? _timer;
  bool _downloading = false;
  bool _cancelRequested = false;
  bool _disposed = false;

  static const _handedOffKey = 'updater.handedoff';

  AppVersion get currentVersion => service.currentVersion;

  /// Starts the periodic background check and runs the first one immediately.
  ///
  /// Never blocks the UI: the first check runs after the first frame so the
  /// window paints before any network work starts.
  void start() {
    unawaited(reconcileHandedOff());
    _timer?.cancel();
    if (!autoCheck) return;
    _timer = Timer.periodic(checkInterval, (_) => unawaited(check()));
    unawaited(check());
  }

  /// Closes the DMG handoff bookkeeping.
  ///
  /// After the user handed a DMG off ([install] recorded the offered version
  /// in `updater.handedoff`), the next launch compares it with the running
  /// version: the same or newer means the update was applied, so the marker
  /// is cleared with an INFO log. An older running version means the update
  /// was not applied — the marker stays and a regular check offers the
  /// update again (the "skip version" choice is a separate decision).
  Future<void> reconcileHandedOff() async {
    final stored = await service.cache.read(_handedOffKey);
    if (stored == null || stored.isEmpty) return;
    final version = AppVersion.tryParse(stored);
    if (version == null) {
      // A broken marker must not stick around forever.
      await service.cache.remove(_handedOffKey);
      return;
    }
    if (version.isNewerThan(currentVersion)) return;
    await logger.info('Update to $version completed.');
    await service.cache.remove(_handedOffKey);
  }

  void stop() {
    _timer?.cancel();
    _timer = null;
  }

  /// Re-arms the timer after [autoCheck] or [checkInterval] changed.
  void restartSchedule() {
    stop();
    start();
  }

  Future<void> check({bool force = false}) async {
    if (phase == UpdatePhase.checking || _downloading) return;
    _setPhase(UpdatePhase.checking);
    try {
      final result = await service.check(force: force);
      lastChecked = DateTime.now();
      if (result == null) {
        info = null;
        _setPhase(UpdatePhase.upToDate);
        return;
      }
      info = result;
      _setPhase(UpdatePhase.available);
    } on UpdateException catch (exception) {
      error = exception;
      await logger.warn('Update check: ${exception.userMessage}');
      _setPhase(UpdatePhase.failed);
    }
  }

  /// Reads the latest stable version from the release repository.
  ///
  /// One request, cached for the session: the settings sheet calls it when the
  /// user switches back to the stable channel.
  Future<AppVersion?> resolveLatestStable() async {
    final cached = latestStable;
    if (cached != null) return cached;
    final api = service.releases;
    if (api == null) return null;
    try {
      final release = await api.latestStable();
      latestStable = release?.version;
      return latestStable;
    } on Object catch (exception) {
      await logger.warn('Could not read the latest stable version: $exception');
      return null;
    }
  }

  /// Whether installing the stable channel would be a downgrade.
  ///
  /// True when the running version is newer than the latest stable release,
  /// which happens after beta builds of a future version.
  Future<bool> isStableDowngrade() async {
    final stable = await resolveLatestStable();
    if (stable == null) return false;
    return currentVersion.isNewerThan(stable);
  }

  /// Build number (versionCode) of the running build, when known.
  int? get installedBuildNumber => currentVersion.buildNumber;

  /// Classifies the newest build of [next] against the running build.
  ///
  /// Used by the channel switch UI: [ChannelMove.updateAvailable] can be
  /// offered as a normal update, [ChannelMove.rollbackNeeded] means the
  /// system would refuse the install and the user gets an explanation (and
  /// the manual wizard) instead of a broken update.
  Future<ChannelStatus> previewChannelSwitch(UpdateChannel next) async {
    final api = service.releases;
    if (api == null) {
      return ChannelStatus(channel: next, move: ChannelMove.alreadyNewest);
    }
    try {
      final picked = await api.pick(
        channel: next == UpdateChannel.beta
            ? ReleaseChannel.beta
            : ReleaseChannel.release,
      );
      if (picked == null) {
        return _storeStatus(
          ChannelStatus(channel: next, move: ChannelMove.alreadyNewest),
        );
      }
      final move = await service.classifyCandidate(picked);
      final build = await service.resolveBuildNumber(picked);
      return _storeStatus(
        ChannelStatus(
          channel: next,
          move: move,
          candidateVersion: picked.version,
          candidateBuildNumber: build,
        ),
      );
    } on Object catch (exception) {
      await logger.warn('Channel preview failed: $exception');
      return _statusOf(next) ??
          ChannelStatus(channel: next, move: ChannelMove.alreadyNewest);
    }
  }

  /// Refreshes the cached status of both channels for the settings screen.
  Future<void> refreshChannelStatuses() async {
    channelStatuses = [
      await previewChannelSwitch(UpdateChannel.stable),
      // Public builds follow stable only: the beta picker is compiled out
      // and no beta status is requested (or shown).
      if (FeatureFlags.privateBetaChannel)
        await previewChannelSwitch(UpdateChannel.beta),
    ];
    _notify();
  }

  ChannelStatus? _statusOf(UpdateChannel channel) {
    for (final status in channelStatuses ?? const <ChannelStatus>[]) {
      if (status.channel == channel) return status;
    }
    return null;
  }

  ChannelStatus _storeStatus(ChannelStatus status) {
    final others = (channelStatuses ?? const <ChannelStatus>[])
        .where((item) => item.channel != status.channel)
        .toList();
    channelStatuses = [...others, status];
    _notify();
    return status;
  }

  /// Builds the downloadable description of an arbitrary release.
  ///
  /// The rollback wizard uses it to fetch the exact build the user picked,
  /// with the same checksum verification as a regular update.
  Future<UpdateInfo?> infoForRelease(GithubRelease release) async {
    final api = service.releases;
    if (api == null) return null;
    final asset = release.assetFor(service.platformKey);
    if (asset == null) return null;
    return UpdateInfo(
      manifest: UpdateManifest(
        version: release.version,
        artifacts: {
          service.platformKey: UpdateArtifact(
            url: asset.downloadUrl,
            sha256: asset.sha256 ?? '',
            size: asset.size,
          ),
        },
        notes: release.body,
        pubDate: release.publishedAt,
        releaseUrl:
            'https://github.com/${api.owner}/${api.repo}/releases/tag/${release.tagName}',
      ),
      artifact: UpdateArtifact(
        url: asset.downloadUrl,
        sha256: asset.sha256 ?? '',
        size: asset.size,
      ),
      platformKey: service.platformKey,
    );
  }

  /// Downloads a specific release and verifies its checksum.
  ///
  /// Unlike [downloadAndVerify] this never touches the update phases, so the
  /// regular update dialog does not open over the wizard.
  Future<File> fetchVerifiedArtifact(
    GithubRelease release, {
    void Function(DownloadProgress progress)? onProgress,
  }) async {
    final info = await infoForRelease(release);
    if (info == null) {
      throw UpdateException(
        UpdateErrorKind.noArtifact,
        'Release ${release.tagName} has no file for ${service.platformKey}',
      );
    }
    final file = await service.download(info, onProgress: onProgress);
    if (!await service.verify(file, info)) {
      throw UpdateException(
        UpdateErrorKind.hashMismatch,
        'Checksum mismatch for ${file.path}',
      );
    }
    return file;
  }

  /// Hands a verified file to the platform installer without touching the
  /// update phases (macOS opens the DMG; other desktops run their installer).
  Future<void> handArtifactToInstaller(File file, GithubRelease release) async {
    final info = await infoForRelease(release);
    if (info == null) {
      throw UpdateException(
        UpdateErrorKind.noArtifact,
        'Release ${release.tagName} has no file for ${service.platformKey}',
      );
    }
    await service.install(file, info);
  }

  /// All published, non-draft releases, newest first.
  Future<List<GithubRelease>> availableReleases() async {
    final api = service.releases;
    if (api == null) return const [];
    try {
      final releases = await api.list();
      final visible = releases.where((item) => !item.isDraft).toList()
        ..sort((a, b) => b.version.compareTo(a.version));
      return visible;
    } on Object catch (exception) {
      await logger.warn('Could not list releases: $exception');
      return const [];
    }
  }

  /// Downloads and verifies the pending update.
  Future<void> downloadAndVerify() async {
    final pending = info;
    if (pending == null || _downloading) return;
    _downloading = true;
    _cancelRequested = false;
    error = null;
    _setPhase(UpdatePhase.downloading);
    try {
      final file = await service.download(
        pending,
        onProgress: (value) {
          progress = value;
          _notify();
        },
      );
      if (_cancelRequested) {
        _setPhase(UpdatePhase.available);
        return;
      }
      _setPhase(UpdatePhase.verifying);
      await service.verify(file, pending);
      _setPhase(UpdatePhase.readyToInstall);
    } on UpdateException catch (exception) {
      error = exception;
      await logger.error('Update download', exception);
      _setPhase(UpdatePhase.failed);
    } finally {
      _downloading = false;
    }
  }

  /// Cancels an in-flight download; the partial file is kept for resuming.
  void cancelDownload() {
    _cancelRequested = true;
  }

  /// Opens the system screen where installs from this app are allowed.
  Future<void> openInstallPermissionSettings() async {
    final installer = service.installer;
    if (installer is AndroidUpdateInstaller) {
      await installer.openInstallPermissionSettings();
    }
  }

  /// Installs the already verified update.
  Future<void> install() async {
    final pending = info;
    if (pending == null) return;
    _setPhase(UpdatePhase.installing);
    try {
      final directory = service.downloadDirectory;
      final artifactName = Uri.parse(pending.artifact.url).pathSegments.last;
      final file = File('${directory.path}/$artifactName');
      await service.install(file, pending);
      installHandedOff = true;
      installHandedOffAppImage =
          isLinuxHost &&
          pending.artifact.url.toLowerCase().endsWith('.appimage');
      // Remember the offered version: the next launch decides from it whether
      // the handed-off update was actually applied.
      await service.cache.write(_handedOffKey, '${pending.version}');
      _notify();
      if (installHandedOffAppImage) {
        // The installer already started the new build detached; two copies
        // of the app must not run at once.
        await logger.info('AppImage replaced in place; restarting.');
        await Future<void>.delayed(restartGrace);
        (onExit ?? exit)(0);
      }
    } on UpdateException catch (exception) {
      error = exception;
      _setPhase(UpdatePhase.failed);
    }
  }

  /// Remembers that this version should not be offered again.
  Future<void> skip() async {
    final pending = info;
    if (pending == null) return;
    await service.skipVersion(pending.version);
    info = null;
    _setPhase(UpdatePhase.idle);
  }

  /// Hides the prompt without skipping the version.
  void later() => _setPhase(UpdatePhase.idle);

  void dismissError() {
    error = null;
    _setPhase(UpdatePhase.idle);
  }

  void _setPhase(UpdatePhase next) {
    phase = next;
    _notify();
  }

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    stop();
    super.dispose();
  }
}
