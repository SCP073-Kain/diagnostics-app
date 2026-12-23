import 'package:flutter_test/flutter_test.dart';
import 'package:phone_intake_flutter/core/semver.dart';
import 'package:phone_intake_flutter/services/updater/github_releases_client.dart';

/// Version ordering around beta builds and the downgrade risk it implies.
void main() {
  AppVersion v(String value) => AppVersion.parse(value);

  group('SemVer ordering for beta builds', () {
    test('a stable release outranks its own betas', () {
      expect(v('1.2.0').isNewerThan(v('1.2.0-beta.3')), isTrue);
      expect(v('1.2.0-beta.3').isNewerThan(v('1.2.0')), isFalse);
    });

    test('a beta of a newer core is newer than an older stable', () {
      expect(v('1.2.0-beta.3').isNewerThan(v('1.1.0')), isTrue);
      expect(v('1.1.0').isNewerThan(v('1.2.0-beta.3')), isFalse);
    });

    test('beta numbers are compared numerically, not as strings', () {
      expect(v('1.2.0-beta.10').isNewerThan(v('1.2.0-beta.9')), isTrue);
      expect(v('1.2.0-beta.9').isNewerThan(v('1.2.0-beta.10')), isFalse);
    });

    test('2.4.3 beta 4 sits between beta 3 and the stable 2.4.3', () {
      final beta2 = v('2.4.3-beta.2+32');
      final beta3 = v('2.4.3-beta.3+33');
      final beta4 = v('2.4.3-beta.4+34');
      final stable = v('2.4.3+31');
      expect(beta3.isNewerThan(beta2), isTrue);
      expect(beta4.isNewerThan(beta3), isTrue);
      expect(stable.isNewerThan(beta4), isTrue);
      expect(beta4.isNewerThan(stable), isFalse);
    });

    test('equal versions compare equal and ignore build metadata', () {
      expect(v('1.2.0').compareTo(v('1.2.0')), 0);
      expect(v('1.2.0+7').compareTo(v('1.2.0')), 0);
      expect(v('1.2.0-beta.1+7').compareTo(v('1.2.0-beta.1')), 0);
      expect(v('1.2.0'), v('1.2.0'));
    });

    test('the installed 1.1.0-beta.1 is newer than stable 1.0.1', () {
      // This is exactly the situation the downgrade warning protects against.
      expect(v('1.1.0-beta.1').isNewerThan(v('1.0.1')), isTrue);
      expect(v('1.0.0').isNewerThan(v('1.0.1')), isFalse);
    });
  });

  group('channel selection around a new beta', () {
    GithubRelease release(String tag, {required bool prerelease}) =>
        GithubRelease(
          version: v(tag),
          isPrerelease: prerelease,
          isDraft: false,
          tagName: 'v$tag',
          assets: const [],
        );

    final releases = [
      release('1.1.0-beta.1', prerelease: true),
      release('1.0.1', prerelease: false),
      release('1.0.0', prerelease: false),
    ];

    test('beta picks the new pre-release as the maximum version', () {
      final picked = selectRelease(
        releases: releases,
        channel: ReleaseChannel.beta,
      );
      expect(picked?.tagName, 'v1.1.0-beta.1');
    });

    test('release ignores the pre-release', () {
      final picked = selectRelease(
        releases: releases,
        channel: ReleaseChannel.release,
      );
      expect(picked?.tagName, 'v1.0.1');
    });

    test('stable 2.4.3 is not offered 2.4.3-beta.4 as an update', () {
      final releases = [
        release('2.4.3-beta.4', prerelease: true),
        release('2.4.3-beta.3', prerelease: true),
        release('2.4.3', prerelease: false),
      ];
      final picked = selectRelease(
        releases: releases,
        channel: ReleaseChannel.release,
      );
      expect(picked?.tagName, 'v2.4.3');
      expect(picked?.version.isPreRelease, isFalse);
    });

    test('the beta channel sees 2.4.3-beta.4 as newer than beta 3', () {
      final releases = [
        release('2.4.3-beta.4', prerelease: true),
        release('2.4.3-beta.3', prerelease: true),
        release('2.4.3-beta.2', prerelease: true),
        release('2.4.3', prerelease: false),
      ];
      final picked = selectRelease(
        releases: releases,
        channel: ReleaseChannel.beta,
      );
      expect(picked?.tagName, 'v2.4.3');
      // Among pre-releases alone, beta 4 outranks beta 3 and beta 2.
      final betas = releases.where((r) => r.isPrerelease).toList();
      final pickedBeta = selectRelease(
        releases: betas,
        channel: ReleaseChannel.beta,
      );
      expect(pickedBeta?.tagName, 'v2.4.3-beta.4');
      expect(v('2.4.3-beta.4').isNewerThan(v('2.4.3-beta.3')), isTrue);
    });
  });
}
