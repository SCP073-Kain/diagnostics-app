import 'dart:io';

import 'package:flutter/services.dart';

import '../../core/semver.dart';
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

  /// Opens the system dialog that uninstalls this app.
  ///
  /// Used only by the rollback wizard, after the user explicitly confirmed
  /// and a data backup has been taken.
  Future<void> requestUninstall() async {
    try {
      await _channel.invokeMethod<void>('requestUninstall');
    } on PlatformException {
      // The dialog cannot open; the user falls back to manual uninstall.
    }
  }

  /// Copies a verified file into the public Downloads folder (Android 10+).
  ///
  /// Returns the content URI, or null when the platform has no MediaStore
  /// Downloads (older Androids) or the copy failed.
  Future<String?> copyToDownloads({
    required String path,
    required String displayName,
    required String mimeType,
  }) async {
    try {
      return await _channel.invokeMethod<String>('copyToDownloads', {
        'path': path,
        'displayName': displayName,
        'mimeType': mimeType,
      });
    } on PlatformException {
      return null;
    }
  }

  /// Version the system reports for the installed package, or null.
  ///
  /// Reading it from the platform keeps the updater honest for builds made
  /// without the release script, which used to compare against a stale
  /// compile-time default and offer a downgrade.
  Future<AppVersion?> installedVersion() async {
    try {
      final value = await _channel.invokeMapMethod<String, Object?>(
        'installedVersion',
      );
      final name = value?['name']?.toString() ?? '';
      final code = value?['code']?.toString() ?? '';
      return AppVersion.tryParse(code.isEmpty ? name : '$name+$code');
    } on PlatformException {
      return null;
    }
  }

  @override
  Future<void> install(File file, UpdateInfo info) async {
    if (!await canRequestPackageInstalls()) {
      throw UpdateException(
        UpdateErrorKind.permission,
        'No permission to install from this source',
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
          'The APK is signed with a different key than the installed app',
          error,
        );
      }
      if (error.code == 'version_downgrade') {
        throw UpdateException(
          UpdateErrorKind.downgrade,
          error.message ?? 'The APK is not newer than the installed app',
          error,
        );
      }
      throw UpdateException(
        UpdateErrorKind.install,
        error.message ?? 'Could not start the installer',
        error,
      );
    }
  }

  @override
  Future<bool> rollback() async => false;
}
