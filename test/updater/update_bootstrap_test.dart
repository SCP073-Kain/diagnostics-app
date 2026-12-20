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
}
