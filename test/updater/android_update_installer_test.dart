import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:phone_intake_flutter/core/semver.dart';
import 'package:phone_intake_flutter/services/updater/android_update_installer.dart';
import 'package:phone_intake_flutter/services/updater/update_manifest.dart';
import 'package:phone_intake_flutter/services/updater/update_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const channel = MethodChannel('app.updater/installer');
  late List<String> calls;

  setUp(() {
    calls = [];
  });

  void answer(Future<Object?> Function(MethodCall call) handler) {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
          calls.add(call.method);
          return handler(call);
        });
  }

  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, null);
  });

  UpdateInfo infoFor(String version) => UpdateInfo(
    manifest: UpdateManifest(
      version: AppVersion.parse(version),
      artifacts: const {},
    ),
    artifact: const UpdateArtifact(
      url: 'https://example.test/app.apk',
      sha256: '',
    ),
    platformKey: 'android-arm64',
  );

  test('reads the installed version from the platform', () async {
    answer((_) async => {'name': '1.1.1', 'code': 6});
    final version = await AndroidUpdateInstaller().installedVersion();
    expect(version, AppVersion.parse('1.1.1'));
    expect(version!.build, ['6']);
    expect(calls, ['installedVersion']);
  });

  test('reports no version when the channel fails', () async {
    answer((_) async => throw PlatformException(code: 'unavailable'));
    expect(await AndroidUpdateInstaller().installedVersion(), isNull);
  });

  test('maps a rejected downgrade to its own error kind', () async {
    answer((call) async {
      if (call.method == 'canRequestPackageInstalls') return true;
      throw PlatformException(code: 'version_downgrade', message: 'older');
    });
    await expectLater(
      AndroidUpdateInstaller().install(File('/tmp/app.apk'), infoFor('1.1.0')),
      throwsA(
        isA<UpdateException>().having(
          (error) => error.kind,
          'kind',
          UpdateErrorKind.downgrade,
        ),
      ),
    );
  });
}
