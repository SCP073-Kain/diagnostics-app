import 'dart:io';

import 'package:flutter/services.dart';
import 'package:path/path.dart' as p;

import 'update_service.dart';

/// Android installer: verifies the APK signature, then opens the system
/// package installer.
///
/// Android forbids silent self-updates, so [supportsSilentInstall] is false and
/// the UI must explain that the user has to confirm the install (and allow
/// "install unknown apps" once).
class AndroidUpdateInstaller implements UpdateInstaller {
  AndroidUpdateInstaller({MethodChannel? channel})
    : _channel = channel ?? const MethodChannel('app.updater/installer');

  final MethodChannel _channel;

  @override
  bool get supportsSilentInstall => false;

  /// Whether the app already holds the "install unknown apps" permission.
  Future<bool> canRequestPackageInstalls() async {
    try {
      return await _channel.invokeMethod<bool>('canRequestPackageInstalls') ??
          false;
    } on PlatformException {
      return false;
    }
  }

  /// Opens the system screen where the user allows installs from this app.
  Future<void> openInstallPermissionSettings() async {
    try {
      await _channel.invokeMethod<void>('openInstallPermissionSettings');
    } on PlatformException {
      // Nothing else can be done programmatically.
    }
  }

  /// Copies [file] into app-private storage so the FileProvider can serve it.
  ///
  /// The updater downloads into the cache directory, which the provider only
  /// exposes under `updates/`; the copy keeps the exposed surface minimal.
  Future<File> _stage(File file) async {
    final target = File(p.join(file.parent.path, 'updates', p.basename(file.path)));
    if (file.path == target.path) return file;
    await target.parent.create(recursive: true);
    return file.copy(target.path);
  }

  @override
  Future<void> install(File file, UpdateInfo info) async {
    final staged = await _stage(file);
    try {
      await _channel.invokeMethod<void>('installApk', {'path': staged.path});
    } on PlatformException catch (error) {
      if (error.code == 'signature_mismatch') {
        throw UpdateException(
          UpdateErrorKind.signature,
          'APK подписан другим ключом, чем установленное приложение',
          error,
        );
      }
      throw UpdateException(
        UpdateErrorKind.install,
        error.message ?? 'Не удалось запустить установщик',
        error,
      );
    }
  }

  @override
  Future<bool> rollback() async => false;
}
