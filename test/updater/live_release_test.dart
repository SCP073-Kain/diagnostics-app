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
/// so it proves that a published beta is actually offered to the beta channel
/// and hidden from the release channel.
void main() {
  final enabled = Platform.environment['UPDATE_LIVE_TEST'] == '1';

  test(
    'the published beta is offered to beta and hidden from release',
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

      final beta = await client.pick(channel: ReleaseChannel.beta);
      expect(beta, isNotNull, reason: 'beta channel sees no release at all');
      expect(beta!.tagName, 'v1.1.0-beta.1');
      expect(beta.isPrerelease, isTrue);
      expect(beta.isDraft, isFalse);

      // The asset must be findable by the platform key the app uses.
      final asset = beta.assetFor('android-arm64');
      expect(asset, isNotNull, reason: 'no APK matches android-arm64');
      expect(asset!.name, endsWith('.apk'));
      expect(asset.size, greaterThan(0));
      expect(asset.sha256, hasLength(64), reason: 'GitHub digest is missing');
      expect(asset.downloadUrl, contains('diagnostics-app-releases'));

      // The release channel must keep pointing at the last stable build.
      final release = await client.pick(channel: ReleaseChannel.release);
      expect(release, isNotNull);
      expect(release!.version.toString(), '1.0.1');
      expect(release.isPrerelease, isFalse);

      // An installed 1.0.1 is offered the beta, and the beta is not a downgrade
      // of itself.
      final installed = AppVersion.parse('1.0.1');
      expect(beta.version.isNewerThan(installed), isTrue);
      expect(installed.isNewerThan(beta.version), isFalse);
      expect(beta.version.isNewerThan(release.version), isTrue);
    },
    skip: !enabled
        ? 'live release check: set UPDATE_LIVE_TEST=1 to run'
        : false,
  );
}
