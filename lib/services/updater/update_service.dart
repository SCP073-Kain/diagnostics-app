import 'dart:io';

import '../../core/semver.dart';
import 'update_manifest.dart';

/// Why an update check or download failed.
enum UpdateErrorKind {
  network,
  rateLimited,
  manifest,
  noArtifact,
  hashMismatch,
  signature,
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

  /// Short, user-facing Russian explanation.
  String get userMessage => switch (kind) {
    UpdateErrorKind.network =>
      'Нет связи с сервером обновлений. Проверьте интернет и повторите.',
    UpdateErrorKind.rateLimited =>
      'Сервер обновлений временно ограничил запросы. Попробуйте позже.',
    UpdateErrorKind.manifest =>
      'Не удалось получить описание обновления. Проверьте адрес манифеста '
          'и доступность репозитория релизов.',
    UpdateErrorKind.noArtifact =>
      'Для этой платформы обновление не опубликовано.',
    UpdateErrorKind.hashMismatch =>
      'Контрольная сумма файла не совпала. Загрузка отменена.',
    UpdateErrorKind.signature =>
      'Подпись файла недействительна. Установка отменена.',
    UpdateErrorKind.noSpace =>
      'Недостаточно свободного места для загрузки обновления.',
    UpdateErrorKind.permission =>
      'Разрешите установку из этого приложения: Настройки → Приложения → '
          'Диагностика приёмки → Установка неизвестных приложений.',
    UpdateErrorKind.install => 'Не удалось установить обновление.',
    UpdateErrorKind.cancelled => 'Загрузка отменена.',
    UpdateErrorKind.unknown => 'Неизвестная ошибка обновления.',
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
