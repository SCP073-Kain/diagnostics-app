import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:phone_intake_flutter/core/semver.dart';
import 'package:phone_intake_flutter/services/updater/desktop_update_installer.dart';
import 'package:phone_intake_flutter/services/updater/update_manifest.dart';
import 'package:phone_intake_flutter/services/updater/update_service.dart';

UpdateInfo _info(String url) => UpdateInfo(
  manifest: UpdateManifest(
    version: AppVersion.parse('1.1.5'),
    artifacts: const {},
  ),
  artifact: UpdateArtifact(url: url, sha256: ''),
  platformKey: 'linux-x86_64-appimage',
);

void main() {
  late Directory temp;

  setUp(() async {
    temp = await Directory.systemTemp.createTemp('desktop-installer-test');
  });

  tearDown(() async {
    await temp.delete(recursive: true);
  });

  File file(String name, [String content = '']) =>
      File('${temp.path}/$name')..writeAsStringSync(content);

  test('macOS refuses an archive that is not a disk image', () async {
    // The app is sandboxed and cannot replace its own bundle, so only the DMG
    // path is supported; anything else must fail before touching the system.
    final installer = DesktopUpdateInstaller(
      currentExecutablePath: '/Applications/Intake.app/Contents/MacOS/Intake',
    );
    await expectLater(
      installer.install(
        file('Intake.app.tar.gz'),
        _info('https://x/Intake.app.tar.gz'),
      ),
      throwsA(
        isA<UpdateException>().having(
          (error) => error.kind,
          'kind',
          UpdateErrorKind.install,
        ),
      ),
    );
  });

  test('macOS strips quarantine, verifies it and strips the volume', () async {
    final commands = <String>[];
    final logs = <String>[];
    var probes = 0;
    final installer = DesktopUpdateInstaller(
      currentExecutablePath: '/Applications/Intake.app/Contents/MacOS/Intake',
      linuxHost: false,
      macOsHost: true,
      windowsHost: false,
      macOsVolumeName: 'Diagnostics',
      runCommand: (exe, args) async {
        commands.add('${exe.split('/').last} ${args.join(' ')}');
        // The first `xattr -p` probe reports the attribute as still present
        // (exit 0); afterwards it is gone.
        if (exe.endsWith('xattr') && args.first == '-p') {
          probes += 1;
          return ProcessResult(0, probes == 1 ? 0 : 1, '', '');
        }
        return ProcessResult(0, 0, '', '');
      },
      onLog: logs.add,
      volumePresent: (path) async {
        commands.add('volumePresent $path');
        return true;
      },
    );
    await installer.install(
      file('Intake-2.dmg'),
      _info('https://x/Intake-2.dmg'),
    );
    expect(commands.where((c) => c.contains('xattr -d ')), hasLength(2));
    expect(commands.any((c) => c.startsWith('open ')), isTrue);
    expect(
      commands.any(
        (c) =>
            c.contains('xattr -dr com.apple.quarantine /Volumes/Diagnostics'),
      ),
      isTrue,
    );
    expect(logs.any((l) => l.contains('still present')), isTrue);
    expect(logs.any((l) => l.contains('quarantine cleared for')), isTrue);
    expect(
      logs.any((l) => l.contains('quarantine cleared on /Volumes/Diagnostics')),
      isTrue,
    );
  });

  test('macOS skips the volume strip when the volume never mounts', () async {
    final commands = <String>[];
    final logs = <String>[];
    final installer = DesktopUpdateInstaller(
      currentExecutablePath: '/Applications/Intake.app/Contents/MacOS/Intake',
      linuxHost: false,
      macOsHost: true,
      windowsHost: false,
      runCommand: (exe, args) async {
        commands.add('${exe.split('/').last} ${args.join(' ')}');
        return ProcessResult(0, 0, '', '');
      },
      onLog: logs.add,
      volumePresent: (path) async => false,
    );
    await installer.install(
      file('Intake-3.dmg'),
      _info('https://x/Intake-3.dmg'),
    );
    expect(commands.any((c) => c.contains('xattr -dr')), isFalse);
    expect(logs.any((l) => l.contains('did not mount')), isTrue);
  });

  test('reports an unknown AppImage path instead of touching files', () async {
    final installer = DesktopUpdateInstaller(
      currentExecutablePath: '/tmp/squashfs/usr/bin/app',
      linuxHost: true,
    );
    await expectLater(
      installer.install(
        file('new.AppImage', 'new'),
        _info('https://x/new.AppImage'),
      ),
      throwsA(
        isA<UpdateException>()
            .having((error) => error.kind, 'kind', UpdateErrorKind.install)
            .having((error) => error.message, 'message', contains('APPIMAGE')),
      ),
    );
  });

  test('replaces the AppImage in place and keeps a rollback copy', () async {
    final target = file('app.AppImage', 'old contents');
    final archive = file('download.AppImage', 'new contents');
    final launched = <String>[];
    final installer = DesktopUpdateInstaller(
      currentExecutablePath: target.path,
      appImagePath: target.path,
      linuxHost: true,
      startDetached: (path) async => launched.add(path),
    );

    await installer.install(archive, _info('https://x/app.AppImage'));

    expect(
      await File('${target.path}.new').exists(),
      isFalse,
      reason: 'the staged file must be gone after the swap',
    );
    expect(await target.readAsString(), 'new contents');
    expect(await File('${target.path}.old').readAsString(), 'old contents');
    expect(launched, [target.path]);
  });

  test('rollback restores the previous AppImage contents', () async {
    final target = file('app.AppImage', 'old contents');
    final archive = file('download.AppImage', 'new contents');
    final installer = DesktopUpdateInstaller(
      currentExecutablePath: target.path,
      appImagePath: target.path,
      linuxHost: true,
      startDetached: (_) async {},
    );
    await installer.install(archive, _info('https://x/app.AppImage'));

    expect(await installer.rollback(), isTrue);
    expect(await target.readAsString(), 'old contents');
    expect(await File('${target.path}.old').exists(), isFalse);
  });

  test('rollback without a kept copy reports false', () async {
    final target = file('app.AppImage', 'old contents');
    final installer = DesktopUpdateInstaller(
      currentExecutablePath: target.path,
      appImagePath: target.path,
      linuxHost: true,
    );
    expect(await installer.rollback(), isFalse);
  });

  test('a tarball download is refused on Linux', () async {
    final target = file('app.AppImage', 'old contents');
    final archive = file('download.tar.gz', 'tarball');
    final installer = DesktopUpdateInstaller(
      currentExecutablePath: target.path,
      appImagePath: target.path,
      linuxHost: true,
    );
    await expectLater(
      installer.install(archive, _info('https://x/download.tar.gz')),
      throwsA(
        isA<UpdateException>().having(
          (error) => error.kind,
          'kind',
          UpdateErrorKind.install,
        ),
      ),
    );
  });

  test(
    'a .deb without xdg-open and pkexec asks for a manual install',
    () async {
      final archive = file('diagnostics-2.3.1-linux-x86_64.deb', 'package');
      final installer = DesktopUpdateInstaller(
        currentExecutablePath: '/opt/diagnostics-app/diagnostics',
        isDebInstall: true,
        linuxHost: true,
        // Neither helper exists in the sandbox; both paths point into temp.
        xdgOpenPath: '${temp.path}/missing-xdg-open',
        pkexecPath: '${temp.path}/missing-pkexec',
      );
      await expectLater(
        installer.install(
          archive,
          _info('https://x/diagnostics-2.3.1-linux-x86_64.deb'),
        ),
        throwsA(
          isA<UpdateException>()
              .having((error) => error.kind, 'kind', UpdateErrorKind.install)
              .having(
                (error) => error.message,
                'message',
                contains('manually'),
              ),
        ),
      );
    },
  );

  test('a .deb with a failing xdg-open falls back to pkexec apt-get', () async {
    final archive = file('diagnostics-2.3.1-linux-x86_64.deb', 'package');
    final calls = <String>[];
    final installer = DesktopUpdateInstaller(
      currentExecutablePath: '/opt/diagnostics-app/diagnostics',
      isDebInstall: true,
      linuxHost: true,
      xdgOpenPath: '/bin/echo',
      pkexecPath: '/bin/echo',
      runCommand: (exe, args) async {
        calls.add('$exe ${args.join(' ')}');
        return ProcessResult(
          0,
          exe == '/bin/echo' && args.length == 1 ? 3 : 0,
          '',
          '',
        );
      },
    );
    await installer.install(
      archive,
      _info('https://x/diagnostics-2.3.1-linux-x86_64.deb'),
    );
    expect(calls.first, startsWith('/bin/echo '));
    expect(calls.last, contains('apt-get install -y'));
  });
}
