import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:phone_intake_flutter/core/app_logger.dart';
import 'package:phone_intake_flutter/core/semver.dart';
import 'package:phone_intake_flutter/services/updater/github_releases_client.dart';
import 'package:phone_intake_flutter/services/updater/github_update_service.dart';
import 'package:phone_intake_flutter/services/updater/update_service.dart';

/// Channel switching is decided by the monotonic versionCode, not by the
/// version string: a stable rollback release (1.1.6, code 13) must be
/// offered over an installed beta (1.2.0-beta.2, code 12), and an old
/// stable must be classified as "rollback needed" instead of silently
/// breaking the install.
void main() {
  late HttpServer server;
  int port = 0;
  late Directory temp;
  late AppLogger logger;
  late MemoryUpdateCacheStore cache;

  // Stable rollback: older version string, higher build code.
  String rollbackJson() => jsonEncode({
    'tag_name': 'v1.1.6',
    'name': 'v1.1.6',
    'prerelease': false,
    'draft': false,
    'body': 'rollback',
    'assets': [
      {
        'name': 'diagnostics-1.1.6-android-arm64.apk',
        'browser_download_url':
            'https://example.com/diagnostics-1.1.6-android-arm64.apk',
        'size': 1024,
        'digest': 'sha256:abc',
      },
      {
        'name': 'latest.json',
        'browser_download_url': 'http://127.0.0.1:$port/latest-1.1.6.json',
        'size': 200,
      },
    ],
  });

  String betaJson() => jsonEncode({
    'tag_name': 'v1.2.0-beta.2',
    'name': 'v1.2.0-beta.2',
    'prerelease': true,
    'draft': false,
    'body': 'beta notes',
    'assets': [
      {
        'name': 'diagnostics-1.2.0-beta.2-android-arm64.apk',
        'browser_download_url':
            'https://example.com/diagnostics-1.2.0-beta.2-android-arm64.apk',
        'size': 1024,
        'digest': 'sha256:def',
      },
      {
        'name': 'latest.json',
        'browser_download_url':
            'http://127.0.0.1:$port/latest-1.2.0-beta.2.json',
        'size': 200,
      },
    ],
  });

  String oldStableJson() => jsonEncode({
    'tag_name': 'v1.1.5',
    'name': 'v1.1.5',
    'prerelease': false,
    'draft': false,
    'body': 'stable notes',
    'assets': [
      {
        'name': 'latest.json',
        'browser_download_url': 'http://127.0.0.1:$port/latest-1.1.5.json',
        'size': 200,
      },
    ],
  });

  // Manifest bodies by file name: each carries the release's version_code.
  Map<String, Map<String, Object>> manifests() => {
    '/latest-1.1.6.json': {'version': '1.1.6', 'version_code': 13},
    '/latest-1.2.0-beta.2.json': {
      'version': '1.2.0-beta.2',
      'version_code': 12,
    },
    '/latest-1.1.5.json': {'version': '1.1.5', 'version_code': 10},
  };

  setUp(() async {
    server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    port = server.port;
    temp = await Directory.systemTemp.createTemp('channel-switch');
    logger = AppLogger(directory: Directory('${temp.path}/logs'));
    cache = MemoryUpdateCacheStore();
    server.listen((request) async {
      final path = request.uri.path;
      final manifestsNow = manifests();
      if (manifestsNow.containsKey(path)) {
        request.response.statusCode = HttpStatus.ok;
        request.response.headers.contentType = ContentType.json;
        request.response.write(jsonEncode(manifestsNow[path]));
        await request.response.close();
        return;
      }
      final body = switch (path) {
        _ when path.endsWith('/tags/v1.1.6') => rollbackJson(),
        _ when path.endsWith('/tags/v1.2.0-beta.2') => betaJson(),
        _ when path.endsWith('/tags/v1.1.5') => oldStableJson(),
        _ => '[]',
      };
      request.response.statusCode = HttpStatus.ok;
      request.response.headers.contentType = ContentType.json;
      request.response.write(body);
      await request.response.close();
    });
  });

  tearDown(() async {
    await server.close(force: true);
    await temp.delete(recursive: true);
  });

  Future<GithubUpdateService> serviceWith(AppVersion installed) async {
    return GithubUpdateService(
      manifestUrl: '',
      currentVersion: installed,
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
        baseUrl: 'http://${server.address.host}:${server.port}',
      ),
    );
  }

  Future<GithubRelease> release(String tag) async {
    final client = GithubReleasesClient(
      owner: 'SCP073-Kain',
      repo: 'diagnostics-app',
      logger: logger,
      baseUrl: 'http://${server.address.host}:${server.port}',
    );
    return (await client.byTag(tag))!;
  }

  test('a rollback release with a higher code is an update', () async {
    final service = await serviceWith(AppVersion.tryParse('1.2.0-beta.2+12')!);
    final move = await service.classifyCandidate(await release('v1.1.6'));
    expect(move, ChannelMove.updateAvailable);
  });

  test('an old stable with a lower code is rollback-needed', () async {
    final service = await serviceWith(AppVersion.tryParse('1.2.0-beta.2+12')!);
    final move = await service.classifyCandidate(await release('v1.1.5'));
    expect(move, ChannelMove.rollbackNeeded);
  });

  test('the same build is already-newest', () async {
    final service = await serviceWith(AppVersion.tryParse('1.2.0-beta.2+12')!);
    final move = await service.classifyCandidate(
      await release('v1.2.0-beta.2'),
    );
    expect(move, ChannelMove.alreadyNewest);
  });

  test('a semver-newer candidate needs no build metadata', () async {
    final service = await serviceWith(AppVersion.tryParse('1.1.5+10')!);
    // v1.2.0-beta.2 is semver-newer over 1.1.5; no manifest fetch happens.
    final move = await service.classifyCandidate(
      await release('v1.2.0-beta.2'),
    );
    expect(move, ChannelMove.updateAvailable);
  });

  test('build numbers are cached per tag', () async {
    final service = await serviceWith(AppVersion.tryParse('1.2.0-beta.2+12')!);
    await service.resolveBuildNumber(await release('v1.1.6'));
    final cached = await cache.read('updater.build.v1.1.6');
    expect(cached, '13');
  });
}

class _NoInstaller implements UpdateInstaller {
  @override
  bool get supportsSilentInstall => false;

  @override
  Future<void> install(File file, UpdateInfo info) async {}

  @override
  Future<bool> rollback() async => false;
}
