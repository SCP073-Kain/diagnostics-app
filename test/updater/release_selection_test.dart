import 'package:flutter_test/flutter_test.dart';
import 'package:phone_intake_flutter/core/semver.dart';
import 'package:phone_intake_flutter/services/updater/github_releases_client.dart';

GithubRelease release(
  String tag, {
  bool prerelease = false,
  bool draft = false,
  List<GithubAsset> assets = const [],
}) => GithubRelease(
  version: AppVersion.parse(tag),
  isPrerelease: prerelease,
  isDraft: draft,
  tagName: 'v$tag',
  assets: assets,
);

void main() {
  group('channel selection', () {
    final stable100 = release('1.0.0');
    final stable110 = release('1.1.0');
    final beta120 = release('1.2.0-beta.1', prerelease: true);
    final beta130 = release('1.3.0-beta.2', prerelease: true);
    final draft140 = release('1.4.0', draft: true);

    test('release channel ignores pre-releases and drafts', () {
      final picked = selectRelease(
        releases: [stable100, stable110, beta120, beta130, draft140],
        channel: ReleaseChannel.release,
      );
      expect(picked?.version.toString(), '1.1.0');
    });

    test('beta channel may pick a pre-release newer than stable', () {
      final picked = selectRelease(
        releases: [stable110, beta120, beta130],
        channel: ReleaseChannel.beta,
      );
      expect(picked?.version.toString(), '1.3.0-beta.2');
    });

    test('beta user moves to a newer stable release', () {
      // 1.4.0 is newer than 1.3.0-beta.2, so a beta user must be offered it
      // instead of being stuck on the older beta.
      final picked = selectRelease(
        releases: [beta130, release('1.4.0')],
        channel: ReleaseChannel.beta,
      );
      expect(picked?.version.toString(), '1.4.0');
    });

    test('a stable release outranks its own pre-releases', () {
      final picked = selectRelease(
        releases: [
          release('1.4.0-beta.3', prerelease: true),
          release('1.4.0'),
        ],
        channel: ReleaseChannel.beta,
      );
      expect(picked?.version.toString(), '1.4.0');
    });

    test('pre-release numbering follows SemVer, not string order', () {
      // "beta.10" is greater than "beta.9" numerically but smaller as a
      // string; the selector must use SemVer.
      final picked = selectRelease(
        releases: [
          release('1.4.0-beta.9', prerelease: true),
          release('1.4.0-beta.10', prerelease: true),
        ],
        channel: ReleaseChannel.beta,
      );
      expect(picked?.version.toString(), '1.4.0-beta.10');
    });

    test('drafts are never selected', () {
      final picked = selectRelease(
        releases: [stable100, release('9.0.0', draft: true)],
        channel: ReleaseChannel.beta,
      );
      expect(picked?.version.toString(), '1.0.0');
    });

    test('an empty list yields nothing', () {
      expect(
        selectRelease(releases: const [], channel: ReleaseChannel.beta),
        isNull,
      );
      expect(
        selectRelease(releases: const [], channel: ReleaseChannel.release),
        isNull,
      );
    });

    test('a release-only list still works on the beta channel', () {
      final picked = selectRelease(
        releases: [stable100, stable110],
        channel: ReleaseChannel.beta,
      );
      expect(picked?.version.toString(), '1.1.0');
    });
  });

  group('asset matching', () {
    final withAssets = release(
      '1.0.0',
      assets: const [
        GithubAsset(
          name: 'diagnostics-1.0.0-windows-x86_64.zip',
          downloadUrl: 'https://example.com/win.zip',
        ),
        GithubAsset(
          name: 'diagnostics-1.0.0-macos.app.tar.gz',
          downloadUrl: 'https://example.com/mac.tar.gz',
        ),
        GithubAsset(
          name: 'diagnostics-1.0.0-android-arm64.apk',
          downloadUrl: 'https://example.com/android.apk',
          size: 1024,
          digest: 'sha256:abc123',
        ),
        GithubAsset(
          name: 'SHA256SUMS.txt',
          downloadUrl: 'https://example.com/sums',
        ),
      ],
    );

    test('picks the Android asset by name, not by position', () {
      final asset = withAssets.assetFor('android-arm64');
      expect(asset?.downloadUrl, 'https://example.com/android.apk');
      expect(asset?.sha256, 'abc123');
      expect(asset?.size, 1024);
    });

    test('picks the macOS asset', () {
      expect(
        withAssets.assetFor('macos-aarch64')?.downloadUrl,
        'https://example.com/mac.tar.gz',
      );
    });

    test('never returns a checksum file', () {
      final asset = withAssets.assetFor('android-arm64');
      expect(asset?.name.endsWith('.txt'), isFalse);
    });

    test('returns null when the platform is not published', () {
      expect(withAssets.assetFor('linux-x86_64'), isNull);
    });

    test('a format-specific key picks the matching AppImage asset', () {
      final linux = release(
        '2.3.1',
        assets: const [
          GithubAsset(
            name: 'diagnostics-2.3.1-linux-x86_64.AppImage',
            downloadUrl: 'https://example.com/linux.AppImage',
          ),
          GithubAsset(
            name: 'diagnostics-2.3.1-linux-x86_64.deb',
            downloadUrl: 'https://example.com/linux.deb',
          ),
          GithubAsset(
            name: 'diagnostics-2.3.1-linux-x86_64.tar.gz',
            downloadUrl: 'https://example.com/linux.tar.gz',
          ),
        ],
      );
      expect(
        linux.assetFor('linux-x86_64-appimage')?.downloadUrl,
        'https://example.com/linux.AppImage',
      );
    });

    test('a format-specific key picks the matching .deb asset', () {
      final linux = release(
        '2.3.1',
        assets: const [
          GithubAsset(
            name: 'diagnostics-2.3.1-linux-x86_64.AppImage',
            downloadUrl: 'https://example.com/linux.AppImage',
          ),
          GithubAsset(
            name: 'diagnostics-2.3.1-linux-x86_64.deb',
            downloadUrl: 'https://example.com/linux.deb',
          ),
          GithubAsset(
            name: 'diagnostics-2.3.1-linux-x86_64.tar.gz',
            downloadUrl: 'https://example.com/linux.tar.gz',
          ),
        ],
      );
      expect(
        linux.assetFor('linux-x86_64-deb')?.downloadUrl,
        'https://example.com/linux.deb',
      );
    });

    test('a format-specific key picks the matching tarball', () {
      final linux = release(
        '2.3.1',
        assets: const [
          GithubAsset(
            name: 'diagnostics-2.3.1-linux-x86_64.AppImage',
            downloadUrl: 'https://example.com/linux.AppImage',
          ),
          GithubAsset(
            name: 'diagnostics-2.3.1-linux-x86_64.deb',
            downloadUrl: 'https://example.com/linux.deb',
          ),
          GithubAsset(
            name: 'diagnostics-2.3.1-linux-x86_64.tar.gz',
            downloadUrl: 'https://example.com/linux.tar.gz',
          ),
        ],
      );
      expect(
        linux.assetFor('linux-x86_64-tar.gz')?.downloadUrl,
        'https://example.com/linux.tar.gz',
      );
    });

    test('a release with only a tarball has no installable AppImage', () {
      final linux = release(
        '2.3.1',
        assets: const [
          GithubAsset(
            name: 'diagnostics-2.3.1-linux-x86_64.tar.gz',
            downloadUrl: 'https://example.com/linux.tar.gz',
          ),
        ],
      );
      // The old behavior matched the tarball as an "AppImage" and then copied
      // it over the running executable, which broke the installation.
      expect(linux.assetFor('linux-x86_64-appimage'), isNull);
    });
  });

  group('release parsing', () {
    test('parses tag, notes, date and assets', () {
      final parsed = GithubRelease.fromJson({
        'tag_name': 'v1.2.0-beta.1',
        'name': 'Beta 1.2.0',
        'body': 'Новые функции',
        'prerelease': true,
        'draft': false,
        'published_at': '2026-12-01T10:00:00Z',
        'assets': [
          {
            'name': 'app.apk',
            'browser_download_url': 'https://example.com/app.apk',
            'size': 10,
          },
        ],
      });
      expect(parsed.version.toString(), '1.2.0-beta.1');
      expect(parsed.isPrerelease, isTrue);
      expect(parsed.body, 'Новые функции');
      expect(parsed.assets.single.name, 'app.apk');
      expect(parsed.publishedAt?.isUtc, isTrue);
    });

    test('rejects a release without a semantic version', () {
      expect(
        () => GithubRelease.fromJson({'tag_name': 'nightly'}),
        throwsFormatException,
      );
    });
  });
}
