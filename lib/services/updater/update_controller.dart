import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';

import '../../core/app_logger.dart';
import '../../core/semver.dart';
import 'android_update_installer.dart';
import 'github_update_service.dart';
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
  UpdateChannel channel = UpdateChannel.stable;

  /// Notified when the channel changes, so the caller can persist it.
  void Function(UpdateChannel channel)? onChannelChanged;

  /// Latest stable version reported by the release repository.
  ///
  /// Used to warn that leaving the beta channel may be a downgrade.
  AppVersion? latestStable;

  UpdatePhase phase = UpdatePhase.idle;
  UpdateInfo? info;
  DownloadProgress? progress;
  UpdateException? error;
  DateTime? lastChecked;

  /// True once the platform installer took over (the macOS DMG is mounted).
  bool installHandedOff = false;

  Timer? _timer;
  bool _downloading = false;
  bool _cancelRequested = false;
  bool _disposed = false;

  AppVersion get currentVersion => service.currentVersion;

  /// Starts the periodic background check and runs the first one immediately.
  ///
  /// Never blocks the UI: the first check runs after the first frame so the
  /// window paints before any network work starts.
  void start() {
    _timer?.cancel();
    if (!autoCheck) return;
    _timer = Timer.periodic(checkInterval, (_) => unawaited(check()));
    unawaited(check());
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
      _notify();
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
