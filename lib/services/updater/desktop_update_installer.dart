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

  Future<void> _installMacOs(File archive) async {
    final appBundle = _appBundlePath();
    if (appBundle == null) {
      throw UpdateException(
        UpdateErrorKind.install,
        'Could not determine the .app path',
      );
    }

    final work = await Directory.systemTemp.createTemp('app-update');
    try {
      final result = await Process.run('ditto', [
        '-x',
        '-k',
        archive.path,
        work.path,
      ]);
      if (result.exitCode != 0) {
        throw UpdateException(
          UpdateErrorKind.install,
          'Archive extraction failed: ${result.stderr}',
        );
      }

      final extracted = await _findApp(work);
      if (extracted == null) {
        throw UpdateException(
          UpdateErrorKind.install,
          'The archive contains no .app',
        );
      }

      // Refuse before touching the installed bundle when its folder is not
      // writable (for example a sandboxed app in /Applications): otherwise the
      // old bundle is moved away and the user is left without the app.
      final parent = Directory(p.dirname(appBundle));
      final probe = File(p.join(parent.path, '.diagnostics-update-probe'));
      try {
        await probe.writeAsString('ok');
        await probe.delete();
      } on Object {
        throw UpdateException(
          UpdateErrorKind.permission,
          'The application folder is not writable; install the update from '
          'the DMG instead',
        );
      }

      // Keep the previous bundle so a failed copy can be rolled back.
      final backup = Directory('$appBundle.old');
      if (await backup.exists()) await backup.delete(recursive: true);
      final current = Directory(appBundle);
      if (await current.exists()) {
        await current.rename(backup.path);
      }
      Future<void> restore() async {
        if (await backup.exists() && !await Directory(appBundle).exists()) {
          await backup.rename(appBundle);
        }
      }

      try {
        final copy = await Process.run('ditto', [extracted.path, appBundle]);
        if (copy.exitCode != 0 || !await Directory(appBundle).exists()) {
          await restore();
          throw UpdateException(
            UpdateErrorKind.install,
            'Could not replace the application: ${copy.stderr}',
          );
        }
      } on UpdateException {
        rethrow;
      } on Object catch (error) {
        await restore();
        throw UpdateException(
          UpdateErrorKind.install,
          'Could not replace the application',
          error,
        );
      }
      if (await backup.exists()) await backup.delete(recursive: true);

      // Relaunch the fresh bundle; the old process exits on its own.
      await Process.run('open', ['-n', appBundle]);
    } finally {
      if (await work.exists()) await work.delete(recursive: true);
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
      throw UpdateException(UpdateErrorKind.install, 'The current AppImage was not found');
    }
    final backup = File('${target.path}.old');
    await target.copy(backup.path);
    await archive.copy(target.path);
    await Process.run('chmod', ['+x', target.path]);
    await Process.run('setsid', [target.path]);
  }

  /// Path of the enclosing `.app` bundle, or `null` when not bundled.
  String? _appBundlePath() {
    final marker = currentExecutablePath.indexOf('.app/');
    if (marker < 0) return null;
    return currentExecutablePath.substring(0, marker + 4);
  }

  Future<Directory?> _findApp(Directory root) async {
    await for (final entity in root.list(followLinks: false)) {
      if (entity is Directory && entity.path.endsWith('.app')) return entity;
    }
    return null;
  }

  @override
  Future<bool> rollback() async {
    if (!Platform.isMacOS) return false;
    final appBundle = _appBundlePath();
    if (appBundle == null) return false;
    final backup = Directory('$appBundle.old');
    if (!await backup.exists()) return false;
    final current = Directory(appBundle);
    if (await current.exists()) await current.delete(recursive: true);
    await backup.rename(appBundle);
    return true;
  }
}
