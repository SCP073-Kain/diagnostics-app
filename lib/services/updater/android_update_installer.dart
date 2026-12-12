import 'dart:io';

import 'package:flutter/services.dart';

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

  @override
  Future<void> install(File file, UpdateInfo info) async {
    if (!await canRequestPackageInstalls()) {
      throw UpdateException(
        UpdateErrorKind.permission,
        'Нет разрешения на установку из этого источника',
      );
    }
    // The updater already downloads into <files>/updates/, which is exactly
    // what the FileProvider exposes.
    try {
      await _channel.invokeMethod<void>('installApk', {'path': file.path});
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
