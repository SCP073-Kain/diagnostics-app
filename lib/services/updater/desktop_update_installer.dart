import 'dart:io';

import 'package:path/path.dart' as p;

import 'update_service.dart';

/// Desktop installer for macOS, Windows and Linux.
///
/// * macOS — opens the verified DMG; the user drags the new build over the
///   old one in `/Applications` (the sandbox cannot replace its own bundle).
/// * Windows — runs the downloaded installer executable and lets it restart
///   the app.
/// * Linux — replaces the running `.AppImage` in place (rename, not copy-over,
///   because writing over a running executable fails with `ETXTBSY`) with a
///   rollback copy; a `.deb` package is handed to the system installer via
///   `xdg-open`, with a `pkexec apt-get` fallback. A `.tar.gz` build never
///   supports auto-update: the user is asked to install it manually. A hosted
///   APT repository (needs hosting plus a GPG signing key) is a possible
///   future replacement for the pkexec path and is deliberately not
///   implemented here.
class DesktopUpdateInstaller implements UpdateInstaller {
  DesktopUpdateInstaller({
    required this.currentExecutablePath,
    this.appImagePath,
    this.isDebInstall = false,
    this.startDetached,
    this.runCommand,
    this.onLog,
    this.xdgOpenPath = '/usr/bin/xdg-open',
    this.pkexecPath = '/usr/bin/pkexec',
    this.aptGetPath = '/usr/bin/apt-get',
    bool? linuxHost,
    bool? macOsHost,
    bool? windowsHost,
  }) : isLinux = linuxHost ?? Platform.isLinux,
       isMacOs = macOsHost ?? Platform.isMacOS,
       isWindows = windowsHost ?? Platform.isWindows;

  /// Absolute path of the running executable.
  ///
  /// For an AppImage this is a path inside the mounted squashfs, not the
  /// `.AppImage` itself; [appImagePath] is the real target.
  final String currentExecutablePath;

  /// Path of the running `.AppImage`, when the app runs as one.
  ///
  /// `null` means the install cannot be done in place (an extracted build
  /// without the `APPIMAGE` environment variable, or a non-AppImage host).
  final String? appImagePath;

  /// Whether the app was installed as a `.deb` under `/opt/diagnostics-app/`.
  final bool isDebInstall;

  /// Launches the freshly installed AppImage detached; injectable for tests.
  final Future<void> Function(String path)? startDetached;

  /// Runs a helper command; injectable for tests.
  final Future<ProcessResult> Function(String exe, List<String> args)?
  runCommand;

  /// Diagnostic sink (a nonzero `xattr` exit code is logged, not fatal).
  final void Function(String message)? onLog;

  /// Absolute paths of the Linux helper binaries; injectable for tests.
  final String xdgOpenPath;
  final String pkexecPath;
  final String aptGetPath;

  /// Platform flags; injectable so tests can exercise Linux paths anywhere.
  final bool isLinux;
  final bool isMacOs;
  final bool isWindows;

  /// Target path of the last in-place AppImage install, for [rollback].
  String? _lastTarget;

  @override
  bool get supportsSilentInstall => false;

  @override
  Future<void> install(File file, UpdateInfo info) async {
    // The Linux check comes first so tests can force the Linux path on any
    // host; on a real desktop exactly one flag is true.
    if (isLinux) return _installLinux(file);
    if (isMacOs) return _installMacOs(file);
    if (isWindows) return _installWindows(file);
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
    // The file is already verified against the manifest SHA-256. A nonzero
    // exit code is not fatal: the attribute may simply be absent.
    final xattr = await _run('/usr/bin/xattr', [
      '-d',
      'com.apple.quarantine',
      archive.path,
    ]);
    if (xattr.exitCode != 0) {
      onLog?.call(
        'xattr exited with ${xattr.exitCode}: ${xattr.stderr}'.trim(),
      );
    }
    final open = await _run('/usr/bin/open', [archive.path]);
    if (open.exitCode != 0) {
      throw UpdateException(
        UpdateErrorKind.install,
        'Could not open the disk image: ${open.stderr}',
      );
    }
  }

  Future<void> _installWindows(File installer) async {
    final result = await _run(installer.path, []);
    if (result.exitCode != 0) {
      throw UpdateException(
        UpdateErrorKind.install,
        'The installer exited with code ${result.exitCode}',
      );
    }
  }

  Future<void> _installLinux(File archive) async {
    final name = p.basename(archive.path).toLowerCase();
    if (name.endsWith('.tar.gz')) {
      // A tar.gz build was not installed by the updater, so replacing files
      // in place is impossible; ask the user to install manually.
      throw UpdateException(
        UpdateErrorKind.install,
        'Auto-update supports AppImage and .deb installs; download the new '
        'version from the release page and install it manually.',
      );
    }
    if (name.endsWith('.deb')) return _installDeb(archive);
    return _installAppImage(archive);
  }

  /// Opens the `.deb` package in the system installer.
  ///
  /// `xdg-open` shows the package in the graphical installer; when it is
  /// missing or fails, `pkexec apt-get install` asks for the administrator
  /// password instead. Without either helper the package must be installed
  /// manually.
  Future<void> _installDeb(File archive) async {
    final path = p.absolute(archive.path);
    if (await File(xdgOpenPath).exists()) {
      final result = await _run(xdgOpenPath, [path]);
      if (result.exitCode == 0) return;
      onLog?.call('xdg-open exited with ${result.exitCode}, trying pkexec.');
    }
    if (await File(pkexecPath).exists()) {
      final result = await _run(pkexecPath, [
        aptGetPath,
        'install',
        '-y',
        path,
      ]);
      if (result.exitCode == 0) return;
      onLog?.call('apt-get install exited with ${result.exitCode}.');
    }
    throw UpdateException(
      UpdateErrorKind.install,
      'Could not open the .deb package; install it manually',
    );
  }

  /// Replaces the running AppImage safely.
  ///
  /// The downloaded file is staged next to the target as `<target>.new`,
  /// made executable, then swapped in with two renames. Renaming works for a
  /// running executable; copying over it would fail with `ETXTBSY`. If the
  /// final rename fails, the previous version is restored and the error is
  /// reported; `.old` keeps the previous version until the next install.
  Future<void> _installAppImage(File archive) async {
    final path = appImagePath;
    if (path == null || path.trim().isEmpty) {
      throw UpdateException(
        UpdateErrorKind.install,
        'The AppImage path is unknown: the app was started from an extracted '
        'image without the APPIMAGE environment variable',
      );
    }
    final target = File(path);
    if (!await target.exists()) {
      throw UpdateException(
        UpdateErrorKind.install,
        'The current AppImage was not found at $path',
      );
    }
    final staged = File('${target.path}.new');
    final backup = File('${target.path}.old');
    await archive.copy(staged.path);
    await _run('chmod', ['+x', staged.path]);
    await target.rename(backup.path);
    try {
      await staged.rename(target.path);
    } on FileSystemException catch (error) {
      // Put the previous version back: the app still has to run.
      await backup.rename(target.path);
      throw UpdateException(
        UpdateErrorKind.install,
        'Could not replace the AppImage at $path',
        error,
      );
    }
    _lastTarget = target.path;
    final start = startDetached ?? _defaultStartDetached;
    await start(target.path);
  }

  static Future<void> _defaultStartDetached(String path) async {
    await Process.start(path, const [], mode: ProcessStartMode.detached);
  }

  Future<ProcessResult> _run(String exe, List<String> args) =>
      runCommand?.call(exe, args) ?? Process.run(exe, args);

  /// Restores the previous AppImage if the last install kept a copy.
  ///
  /// Returns `false` when there is nothing to roll back (no `.old` file, or
  /// no in-place install happened).
  @override
  Future<bool> rollback() async {
    final targetPath = _lastTarget ?? appImagePath;
    if (targetPath == null) return false;
    final backup = File('$targetPath.old');
    if (!await backup.exists()) return false;
    final failed = File('$targetPath.failed');
    try {
      await File(targetPath).rename(failed.path);
    } on FileSystemException {
      // The broken file may already be gone; the restore below decides.
    }
    try {
      await backup.rename(targetPath);
    } on FileSystemException {
      return false;
    }
    return true;
  }
}
