import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:phone_intake_flutter/core/semver.dart';
import 'package:phone_intake_flutter/services/updater/desktop_update_installer.dart';
import 'package:phone_intake_flutter/services/updater/update_manifest.dart';
import 'package:phone_intake_flutter/services/updater/update_service.dart';

void main() {
  final installer = DesktopUpdateInstaller(
    currentExecutablePath: '/Applications/Intake.app/Contents/MacOS/Intake',
  );
  final info = UpdateInfo(
    manifest: UpdateManifest(
      version: AppVersion.parse('1.1.5'),
      artifacts: const {},
    ),
    artifact: const UpdateArtifact(
      url: 'https://example.test/Intake.app.tar.gz',
      sha256: '',
    ),
    platformKey: 'macos-aarch64',
  );

  test('macOS refuses an archive that is not a disk image', () async {
    // The app is sandboxed and cannot replace its own bundle, so only the DMG
    // path is supported; anything else must fail before touching the system.
    await expectLater(
      installer.install(File('/tmp/Intake.app.tar.gz'), info),
      throwsA(
        isA<UpdateException>().having(
          (error) => error.kind,
          'kind',
          UpdateErrorKind.install,
        ),
      ),
    );
  });
}
