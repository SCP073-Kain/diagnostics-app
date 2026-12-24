import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:phone_intake_flutter/services/updater/update_bootstrap.dart';

/// The Linux platform key must name the package format the running build
/// actually is, otherwise the release ships a file the installer cannot use.
void main() {
  group('linuxPlatformKey', () {
    test('AppImage install uses the appimage format', () {
      expect(
        UpdateBootstrap.linuxPlatformKey(
          appImage: true,
          debInstall: false,
          arm64: false,
        ),
        'linux-x86_64-appimage',
      );
    });

    test('an install under /opt/diagnostics-app uses the deb format', () {
      expect(
        UpdateBootstrap.linuxPlatformKey(
          appImage: false,
          debInstall: true,
          arm64: false,
        ),
        'linux-x86_64-deb',
      );
    });

    test('a tar.gz install has no auto-update-capable format', () {
      expect(
        UpdateBootstrap.linuxPlatformKey(
          appImage: false,
          debInstall: false,
          arm64: false,
        ),
        'linux-x86_64-tar.gz',
      );
    });

    test('an ARM64 AppImage reports the aarch64 architecture', () {
      expect(
        UpdateBootstrap.linuxPlatformKey(
          appImage: true,
          debInstall: false,
          arm64: true,
        ),
        'linux-aarch64-appimage',
      );
    });
  });

  group('displayVersion', () {
    TestWidgetsFlutterBinding.ensureInitialized();

    const channel = MethodChannel('app.updater/installer');

    setUp(() {
      UpdateBootstrap.isAndroidOverride = true;
    });

    tearDown(() {
      UpdateBootstrap.isAndroidOverride = null;
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, null);
    });

    void answer(Future<Object?> Function(MethodCall call) handler) {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, (call) async => handler(call));
    }

    test('returns the version reported by the platform without the build code',
        () async {
      answer((_) async => {'name': '2.4.3-beta.7', 'code': 37});
      expect(await UpdateBootstrap.displayVersion(), '2.4.3-beta.7');
    });

    test('falls back to versionString when the channel throws', () async {
      answer((_) async => throw PlatformException(code: 'unavailable'));
      expect(await UpdateBootstrap.displayVersion(), UpdateBootstrap.versionString);
    });

    test('falls back to versionString when the plugin is missing', () async {
      answer(
        (_) async => throw MissingPluginException(
          'No implementation found for installedVersion',
        ),
      );
      expect(await UpdateBootstrap.displayVersion(), UpdateBootstrap.versionString);
    });

    test('falls back to versionString on non-Android platforms', () async {
      UpdateBootstrap.isAndroidOverride = false;
      expect(await UpdateBootstrap.displayVersion(), UpdateBootstrap.versionString);
    });
  });
}
