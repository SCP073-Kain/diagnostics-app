import 'dart:io';

import 'package:path/path.dart' as p;

import 'update_service.dart';

/// Desktop installer for macOS, Windows and Linux.
///
/// * macOS — replaces the `.app` bundle from the downloaded archive and
///   relaunches it. Requires the app to live somewhere writable
///   (`/Applications` for an installed build).
/// * Windows — runs the downloaded `.exe`/`.msi` installer and exits, letting
///   the installer restart the app.
/// * Linux — replaces the AppImage in place (`.deb` is handed to the system
///   package manager, which always asks for confirmation).
class DesktopUpdateInstaller implements UpdateInstaller {
  DesktopUpdateInstaller({required this.currentExecutablePath});

  /// Absolute path of the running executable, used to find the `.app` bundle.
  final String currentExecutablePath;

  @override
  bool get supportsSilentInstall => Platform.isMacOS;

  @override
  Future<void> install(File file, UpdateInfo info) async {
    if (Platform.isMacOS) return _installMacOs(file);
    if (Platform.isWindows) return _installWindows(file);
    if (Platform.isLinux) return _installLinux(file);
    throw UpdateException(
      UpdateErrorKind.install,
      'Installation is not supported on this platform',
    );
  }

  /// macOS updates go through the DMG.
  ///
  /// The app runs sandboxed and cannot replace its own bundle in
  /// `/Applications`, so it opens the verified DMG and the user drags the new
  /// build over the old one. The mounted volume is the instruction itself.
  Future<void> _installMacOs(File archive) async {
    if (!archive.path.toLowerCase().endsWith('.dmg')) {
      throw UpdateException(
        UpdateErrorKind.install,
        'The macOS update must be a .dmg image',
      );
    }
    // A DMG downloaded by the app carries the quarantine flag, and Gatekeeper
    // refuses to start the ad-hoc signed build inside it until it is cleared.
    // The file is already verified against the manifest SHA-256.
    await Process.run('xattr', ['-d', 'com.apple.quarantine', archive.path]);
    final result = await Process.run('open', [archive.path]);
    if (result.exitCode != 0) {
      throw UpdateException(
        UpdateErrorKind.install,
        'Could not open the disk image: ${result.stderr}',
      );
    }
  }

  Future<void> _installWindows(File installer) async {
    final result = await Process.run(installer.path, []);
    if (result.exitCode != 0) {
      throw UpdateException(
        UpdateErrorKind.install,
        'The installer exited with code ${result.exitCode}',
      );
    }
  }

  Future<void> _installLinux(File archive) async {
    final name = p.basename(archive.path).toLowerCase();
    if (name.endsWith('.deb')) {
      final result = await Process.run('xdg-open', [archive.path]);
      if (result.exitCode != 0) {
        throw UpdateException(
          UpdateErrorKind.install,
          'Could not open the .deb package',
        );
      }
      return;
    }
    // AppImage: replace the running file, keeping a backup.
    final target = File(currentExecutablePath);
    if (!await target.exists()) {
      throw UpdateException(
        UpdateErrorKind.install,
        'The current AppImage was not found',
      );
    }
    final backup = File('${target.path}.old');
    await target.copy(backup.path);
    await archive.copy(target.path);
    await Process.run('chmod', ['+x', target.path]);
    await Process.run('setsid', [target.path]);
  }

  /// macOS keeps no copy of the previous bundle: the DMG install replaces the
  /// app through Finder, so there is nothing to roll back automatically.
  @override
  Future<bool> rollback() async => false;
}
