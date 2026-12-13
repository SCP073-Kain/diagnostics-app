import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:phone_intake_flutter/core/app_logger.dart';
import 'package:phone_intake_flutter/core/semver.dart';
import 'package:phone_intake_flutter/services/updater/github_releases_client.dart';
import 'package:phone_intake_flutter/services/updater/update_bootstrap.dart';

/// Live check against the public release mirror.
///
/// Skipped by default so the suite stays offline. Run it after publishing:
///
/// ```sh
/// UPDATE_LIVE_TEST=1 flutter test test/updater/live_release_test.dart
/// ```
///
/// It uses the same client, channel selection and asset matching as the app,
/// so it proves that the published release is found, that its APK matches the
/// `android-arm64` platform key and that both channels see the newest build.
void main() {
  final enabled = Platform.environment['UPDATE_LIVE_TEST'] == '1';

  test(
    'the published release is visible to both channels',
    () async {
      final directory = await Directory.systemTemp.createTemp('live-updater');
      addTearDown(() => directory.delete(recursive: true));
      final client = GithubReleasesClient(
        owner: UpdateBootstrap.releasesOwner,
        repo: UpdateBootstrap.releasesRepo,
        logger: AppLogger(directory: directory),
        // Authenticated quota when a token is available; the app itself is
        // anonymous, so the test stays meaningful either way.
        token: Platform.environment['GITHUB_TOKEN'],
      );

      // The beta channel considers pre-releases *and* stable builds and must
      // pick the newest of them; today the newest release is stable.
      final beta = await client.pick(channel: ReleaseChannel.beta);
      expect(beta, isNotNull, reason: 'beta channel sees no release at all');
      expect(beta!.tagName, 'v1.1.2');
      expect(beta.isDraft, isFalse);

      // The asset must be findable by the platform key the app uses.
      final asset = beta.assetFor('android-arm64');
      expect(asset, isNotNull, reason: 'no APK matches android-arm64');
      expect(asset!.name, endsWith('.apk'));
      expect(asset.size, greaterThan(0));
      expect(asset.sha256, hasLength(64), reason: 'GitHub digest is missing');
      expect(asset.downloadUrl, contains('diagnostics-app-releases'));

      // The release channel must point at the same newest stable build.
      final release = await client.pick(channel: ReleaseChannel.release);
      expect(release, isNotNull);
      expect(release!.version.toString(), '1.1.2');
      expect(release.isPrerelease, isFalse);
      expect(beta.version.compareTo(release.version), 0);

      // An installed 1.0.1 is offered the newest build, and it is not a
      // downgrade of itself.
      final installed = AppVersion.parse('1.0.1');
      expect(beta.version.isNewerThan(installed), isTrue);
      expect(installed.isNewerThan(beta.version), isFalse);
    },
    skip: !enabled
        ? 'live release check: set UPDATE_LIVE_TEST=1 to run'
        : false,
  );
}
