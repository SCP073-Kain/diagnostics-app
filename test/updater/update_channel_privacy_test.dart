import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:phone_intake_flutter/core/app_logger.dart';
import 'package:phone_intake_flutter/core/semver.dart';
import 'package:phone_intake_flutter/services/updater/github_releases_client.dart';
import 'package:phone_intake_flutter/services/updater/github_update_service.dart';
import 'package:phone_intake_flutter/services/updater/update_bootstrap.dart';
import 'package:phone_intake_flutter/services/updater/update_service.dart';

/// Recording stub: the privacy tests never touch the platform installer.
class _NoInstaller implements UpdateInstaller {
  @override
  bool get supportsSilentInstall => false;

  @override
  Future<void> install(File file, UpdateInfo info) async {}

  @override
  Future<bool> rollback() async => false;
}

/// The public build must never find or offer a beta update.
///
/// * a saved `beta` channel preference silently resolves to stable;
/// * the GitHub API path ignores pre-releases (any `-beta`/`-rc` suffix),
///   even when the endpoint misbehaves and serves one as "latest";
/// * a genuine stable release is still offered as an update.
void main() {
  late HttpServer server;
  late Directory temp;
  late AppLogger logger;
  late MemoryUpdateCacheStore cache;
  final requestedPaths = <String>[];

  String releaseJson({required String tag, required bool prerelease}) =>
      jsonEncode({
        'tag_name': tag,
        'name': tag,
        'prerelease': prerelease,
        'draft': false,
        'body': 'notes',
        'published_at': '2026-12-21T12:00:00Z',
        'assets': [
          {
            'name': 'diagnostics-$tag-android-arm64.apk',
            'browser_download_url': 'https://example.com/$tag.apk',
            'size': 1024,
            'digest': 'sha256:abc',
          },
        ],
      });

  setUp(() async {
    server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    temp = await Directory.systemTemp.createTemp('channel-privacy');
    logger = AppLogger(directory: Directory('${temp.path}/logs'));
    cache = MemoryUpdateCacheStore();
    requestedPaths.clear();
  });

  tearDown(() async {
    await server.close(force: true);
    await temp.delete(recursive: true);
  });

  String base() => 'http://${server.address.host}:${server.port}';

  GithubUpdateService service() => GithubUpdateService(
    manifestUrl: '',
    currentVersion: AppVersion.tryParse('1.1.6+14')!,
    platformKey: 'android-arm64',
    installer: _NoInstaller(),
    cache: cache,
    logger: logger,
    downloadDirectory: temp,
    releases: GithubReleasesClient(
      owner: 'SCP073-Kain',
      repo: 'diagnostics-app',
      logger: logger,
      cache: cache,
      baseUrl: base(),
    ),
  );

  group('normalizeSavedChannel (public build, UPDATE_CHANNEL unset)', () {
    test('a saved beta preference migrates to stable', () {
      expect(
        UpdateBootstrap.normalizeSavedChannel('beta'),
        UpdateChannel.stable,
      );
    });

    test('a saved stable preference stays stable', () {
      expect(
        UpdateBootstrap.normalizeSavedChannel('stable'),
        UpdateChannel.stable,
      );
    });

    test('a missing preference defaults to stable', () {
      expect(UpdateBootstrap.normalizeSavedChannel(null), UpdateChannel.stable);
    });

    test('an unknown value falls back to stable', () {
      expect(
        UpdateBootstrap.normalizeSavedChannel('nightly'),
        UpdateChannel.stable,
      );
    });
  });

  group('GitHub API path', () {
    test('a pre-release served as latest is ignored', () async {
      server.listen((request) async {
        requestedPaths.add(request.uri.path);
        request.response.statusCode = HttpStatus.ok;
        request.response.headers.contentType = ContentType.json;
        request.response.write(releaseJson(tag: '1.2.0-beta.7', prerelease: true));
        await request.response.close();
      });
      expect(await service().check(force: true), isNull);
      expect(
        requestedPaths.any((path) => path.endsWith('/releases/latest')),
        isTrue,
      );
    });

    test('an -rc suffix served as latest is ignored', () async {
      server.listen((request) async {
        request.response.statusCode = HttpStatus.ok;
        request.response.headers.contentType = ContentType.json;
        request.response.write(releaseJson(tag: '1.2.0-rc.1', prerelease: true));
        await request.response.close();
      });
      expect(await service().check(force: true), isNull);
    });

    test('a stable release is offered as an update', () async {
      server.listen((request) async {
        request.response.statusCode = HttpStatus.ok;
        request.response.headers.contentType = ContentType.json;
        request.response.write(releaseJson(tag: '1.2.0', prerelease: false));
        await request.response.close();
      });
      final info = await service().check(force: true);
      expect(info, isNotNull);
      expect(info!.version.toString(), '1.2.0');
    });
  });
}
