import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:phone_intake_flutter/core/hashing.dart';
import 'package:phone_intake_flutter/core/semver.dart';
import 'package:phone_intake_flutter/services/updater/update_manifest.dart';

void main() {
  group('AppVersion', () {
    test('parses plain, prefixed and pre-release versions', () {
      expect(AppVersion.parse('1.2.3').core, '1.2.3');
      expect(AppVersion.parse('v0.1.0').core, '0.1.0');
      expect(AppVersion.parse('1.2.3-beta.1').isPreRelease, isTrue);
      expect(AppVersion.parse('1.2.3+42').build, ['42']);
      expect(AppVersion.tryParse('not-a-version'), isNull);
      expect(AppVersion.tryParse('1.2'), isNull);
      expect(AppVersion.tryParse(null), isNull);
    });

    test('extracts the build number from build metadata', () {
      expect(AppVersion.parse('1.2.0-beta.2+12').buildNumber, 12);
      expect(AppVersion.parse('1.1.6+13').buildNumber, 13);
      expect(AppVersion.parse('1.2.0').buildNumber, isNull);
      expect(AppVersion.parse('1.2.0+beta').buildNumber, isNull);
    });

    test('orders by major, minor, patch', () {
      expect(
        AppVersion.parse('0.1.1').isNewerThan(AppVersion.parse('0.1.0')),
        isTrue,
      );
      expect(
        AppVersion.parse('1.0.0').isNewerThan(AppVersion.parse('0.9.9')),
        isTrue,
      );
      expect(
        AppVersion.parse('0.1.0').isNewerThan(AppVersion.parse('0.1.0')),
        isFalse,
      );
    });

    test('a release outranks its pre-releases', () {
      final beta = AppVersion.parse('1.0.0-beta.2');
      final stable = AppVersion.parse('1.0.0');
      expect(stable.isNewerThan(beta), isTrue);
      expect(beta.isNewerThan(stable), isFalse);
    });

    test('numeric pre-release identifiers sort below alphanumeric ones', () {
      expect(
        AppVersion.parse('1.0.0-alpha')
            .isNewerThan(AppVersion.parse('1.0.0-1')),
        isTrue,
      );
      expect(
        AppVersion.parse('1.0.0-beta.2')
            .isNewerThan(AppVersion.parse('1.0.0-beta.1')),
        isTrue,
      );
    });

    test('build metadata does not affect ordering', () {
      expect(
        AppVersion.parse('1.0.0+1').compareTo(AppVersion.parse('1.0.0+99')),
        0,
      );
    });
  });

  group('Hashing', () {
    test('computes the known SHA-256 of "abc"', () {
      expect(
        Hashing.sha256Hex(utf8.encode('abc')),
        'ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad',
      );
    });

    test('matches ignores case and the sha256: prefix', () {
      const digest =
          'ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad';
      expect(Hashing.matches(digest, digest.toUpperCase()), isTrue);
      expect(Hashing.matches('sha256:$digest', digest), isTrue);
      expect(Hashing.matches(digest, 'deadbeef'), isFalse);
      expect(Hashing.matches('', digest), isFalse);
    });

    test('hashes a file the same way as its bytes', () async {
      final directory = await Directory.systemTemp.createTemp('hash-test');
      addTearDown(() => directory.delete(recursive: true));
      final file = File('${directory.path}/payload.bin');
      await file.writeAsBytes(utf8.encode('abc'));
      expect(
        await Hashing.sha256File(file),
        Hashing.sha256Hex(utf8.encode('abc')),
      );
    });
  });

  group('UpdateManifest', () {
    const valid = '''
    {
      "version": "0.1.1",
      "notes": "Исправлена проверка разъёма",
      "pub_date": "2026-12-11T10:00:00Z",
      "platforms": {
        "android-arm64": {
          "url": "https://example.com/app-0.1.1.apk",
          "sha256": "abc",
          "size": 1024
        },
        "macos-aarch64": {
          "url": "https://example.com/app-0.1.1.tar.gz",
          "sha256": "def",
          "signature": "sig=="
        }
      }
    }
    ''';

    test('parses artifacts for every platform', () {
      final manifest = UpdateManifest.parse(valid);
      expect(manifest.version.toString(), '0.1.1');
      expect(manifest.notes, contains('разъёма'));
      expect(manifest.artifacts.length, 2);
      expect(manifest.artifactFor('android-arm64')?.size, 1024);
      expect(manifest.artifactFor('macos-aarch64')?.signature, 'sig==');
      expect(manifest.artifactFor('windows-x86_64'), isNull);
      expect(manifest.pubDate?.isUtc, isTrue);
    });

    test('rejects a manifest with an invalid version', () {
      expect(
        () =>
            UpdateManifest.parse(jsonEncode({'version': 'x', 'platforms': {}})),
        throwsFormatException,
      );
    });

    test('rejects a manifest without platforms', () {
      expect(
        () => UpdateManifest.parse(jsonEncode({'version': '1.0.0'})),
        throwsFormatException,
      );
    });

    test('rejects an artifact without a url', () {
      expect(
        () => UpdateManifest.parse(
          jsonEncode({
            'version': '1.0.0',
            'platforms': {
              'android-arm64': {'sha256': 'abc'},
            },
          }),
        ),
        throwsFormatException,
      );
    });

    test('rejects a non-object root', () {
      expect(() => UpdateManifest.parse('[]'), throwsFormatException);
    });
  });
}
