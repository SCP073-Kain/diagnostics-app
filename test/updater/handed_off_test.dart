import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:phone_intake_flutter/core/app_logger.dart';
import 'package:phone_intake_flutter/core/semver.dart';
import 'package:phone_intake_flutter/services/updater/github_update_service.dart';
import 'package:phone_intake_flutter/services/updater/update_controller.dart';
import 'package:phone_intake_flutter/services/updater/update_manifest.dart';
import 'package:phone_intake_flutter/services/updater/update_service.dart';

/// Installer stub: the handed-off marker is controller bookkeeping.
class _FakeInstaller implements UpdateInstaller {
  @override
  bool get supportsSilentInstall => false;

  @override
  Future<void> install(File file, UpdateInfo info) async {}

  @override
  Future<bool> rollback() async => false;
}

/// After the macOS DMG handoff the controller must remember the offered
/// version, clear it once the running build caught up, and keep it while the
/// update was not applied.
void main() {
  late Directory temp;
  late MemoryUpdateCacheStore cache;
  late AppLogger logger;
  late UpdateController controller;

  setUp(() async {
    temp = await Directory.systemTemp.createTemp('handed-off-test');
    cache = MemoryUpdateCacheStore();
    logger = AppLogger(directory: Directory('${temp.path}/logs'));
    controller = UpdateController(
      service: GithubUpdateService(
        manifestUrl: '',
        currentVersion: AppVersion.parse('2.3.1'),
        platformKey: 'macos-aarch64',
        installer: _FakeInstaller(),
        cache: cache,
        logger: logger,
        downloadDirectory: temp,
      ),
      logger: logger,
    );
  });

  tearDown(() async {
    await temp.delete(recursive: true);
  });

  UpdateInfo info(AppVersion version) => UpdateInfo(
    manifest: UpdateManifest(version: version, artifacts: const {}),
    artifact: const UpdateArtifact(
      url: 'https://example.com/app.dmg',
      sha256: '',
    ),
    platformKey: 'macos-aarch64',
  );

  test('a completed update clears the marker and logs it', () async {
    await cache.write('updater.handedoff', '2.3.1');
    await controller.reconcileHandedOff();
    expect(await cache.read('updater.handedoff'), isNull);
  });

  test('an applied newer build also clears the marker', () async {
    await cache.write('updater.handedoff', '2.3.0');
    await controller.reconcileHandedOff();
    expect(await cache.read('updater.handedoff'), isNull);
  });

  test('a not-yet-applied update keeps the marker', () async {
    await cache.write('updater.handedoff', '2.4.0');
    await controller.reconcileHandedOff();
    expect(await cache.read('updater.handedoff'), '2.4.0');
  });

  test('a broken marker is cleared instead of sticking forever', () async {
    await cache.write('updater.handedoff', 'not-a-version');
    await controller.reconcileHandedOff();
    expect(await cache.read('updater.handedoff'), isNull);
  });

  test('install records the offered version in the cache', () async {
    controller.info = info(AppVersion.parse('2.4.0'));
    controller.phase = UpdatePhase.readyToInstall;
    await controller.install();
    expect(controller.installHandedOff, isTrue);
    expect(await cache.read('updater.handedoff'), '2.4.0');
  });

  test('an AppImage install on Linux exits the old instance', () async {
    var exitedWith = -1;
    controller
      ..isLinuxHost = true
      ..restartGrace = Duration.zero
      ..onExit = ((code) {
        exitedWith = code;
      })
      ..info = UpdateInfo(
        manifest: UpdateManifest(
          version: AppVersion.parse('2.4.0'),
          artifacts: const {},
        ),
        artifact: const UpdateArtifact(
          url: 'https://example.com/diagnostics-2.4.0-linux-x86_64.AppImage',
          sha256: '',
        ),
        platformKey: 'linux-x86_64-appimage',
      )
      ..phase = UpdatePhase.readyToInstall;
    await controller.install();
    expect(controller.installHandedOffAppImage, isTrue);
    expect(exitedWith, 0);
  });

  test('a .deb install on Linux keeps the app running', () async {
    var exitedWith = -1;
    controller
      ..isLinuxHost = true
      ..restartGrace = Duration.zero
      ..onExit = ((code) {
        exitedWith = code;
      })
      ..info = UpdateInfo(
        manifest: UpdateManifest(
          version: AppVersion.parse('2.4.0'),
          artifacts: const {},
        ),
        artifact: const UpdateArtifact(
          url: 'https://example.com/diagnostics-2.4.0-linux-x86_64.deb',
          sha256: '',
        ),
        platformKey: 'linux-x86_64-deb',
      )
      ..phase = UpdatePhase.readyToInstall;
    await controller.install();
    expect(controller.installHandedOffAppImage, isFalse);
    expect(controller.installHandedOff, isTrue);
    expect(exitedWith, -1);
  });
}
