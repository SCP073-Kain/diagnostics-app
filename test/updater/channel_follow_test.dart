import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:phone_intake_flutter/core/app_logger.dart';
import 'package:phone_intake_flutter/core/semver.dart';
import 'package:phone_intake_flutter/services/updater/github_releases_client.dart';
import 'package:phone_intake_flutter/services/updater/github_update_service.dart';
import 'package:phone_intake_flutter/services/updater/update_controller.dart';
import 'package:phone_intake_flutter/services/updater/update_service.dart';

/// Recording stub: the controller tests never touch the platform installer.
class _NoInstaller implements UpdateInstaller {
  @override
  bool get supportsSilentInstall => false;

  @override
  Future<void> install(File file, UpdateInfo info) async {}

  @override
  Future<bool> rollback() async => false;
}

/// The channel the user picks must be the channel the check follows.
///
/// The service used to keep a final `channel` that nothing updated, so a user
/// on the beta channel still checked `releases/latest` and the beta channel
/// never saw beta releases — the installer side of the OTA flow then had
/// nothing to install.
void main() {
  late HttpServer server;
  late Directory temp;
  late AppLogger logger;
  late MemoryUpdateCacheStore cache;
  final requestedPaths = <String>[];

  // Mirror of the real state on 2026-12-14: stable 1.1.6 (code 14) is
  // `releases/latest`, beta 1.2.0-beta.4 (code 15) is a pre-release.
  String releaseJson({
    required String tag,
    required bool prerelease,
    required String apkName,
  }) =>
      jsonEncode({
        'tag_name': tag,
        'name': tag,
        'prerelease': prerelease,
        'draft': false,
        'body': 'notes',
        'published_at': '2026-12-14T08:36:24Z',
        'assets': [
          {
            'name': apkName,
            'browser_download_url': 'https://example.com/$apkName',
            'size': 1024,
            'digest': 'sha256:abc',
          },
          {
            'name': 'latest.json',
            'browser_download_url': 'http://127.0.0.1:${server.port}/$tag.json',
            'size': 200,
          },
        ],
      });

  String stableJson() => releaseJson(
    tag: 'v1.1.6',
    prerelease: false,
    apkName: 'diagnostics-1.1.6-android-arm64.apk',
  );

  String betaJson() => releaseJson(
    tag: 'v1.2.0-beta.4',
    prerelease: true,
    apkName: 'diagnostics-1.2.0-beta.4-android-arm64.apk',
  );

  Map<String, Map<String, Object>> manifests() => {
    '/v1.1.6.json': {'version': '1.1.6', 'version_code': 14},
    '/v1.2.0-beta.4.json': {'version': '1.2.0-beta.4', 'version_code': 15},
  };

  setUp(() async {
    server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    temp = await Directory.systemTemp.createTemp('channel-follow');
    logger = AppLogger(directory: Directory('${temp.path}/logs'));
    cache = MemoryUpdateCacheStore();
    requestedPaths.clear();
    server.listen((request) async {
      final path = request.uri.path;
      requestedPaths.add(path);
      final manifestsNow = manifests();
      if (manifestsNow.containsKey(path)) {
        request.response.statusCode = HttpStatus.ok;
        request.response.headers.contentType = ContentType.json;
        request.response.write(jsonEncode(manifestsNow[path]));
        await request.response.close();
        return;
      }
      final body = switch (path) {
        _ when path.endsWith('/releases/latest') => stableJson(),
        _ when path.endsWith('/releases') =>
            jsonEncode([jsonDecode(betaJson()), jsonDecode(stableJson())]),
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

  test('the stable channel checks releases/latest and sees no update', () async {
    final updater = service();
    expect(await updater.check(force: true), isNull);
    expect(requestedPaths, contains('/repos/SCP073-Kain/diagnostics-app/releases/latest'));
    expect(
      requestedPaths.any((path) => path.endsWith('/releases')),
      isFalse,
    );
  });

  test('switching the service channel makes the check read the list', () async {
    final updater = service()..channel = UpdateChannel.beta;
    final info = await updater.check(force: true);
    expect(info?.version.toString(), '1.2.0-beta.4');
    expect(requestedPaths, contains('/repos/SCP073-Kain/diagnostics-app/releases'));
  });

  test('the controller forwards its channel to the service', () async {
    final updater = service();
    final controller = UpdateController(
      service: updater,
      logger: logger,
      autoCheck: false,
    );
    expect(controller.channel, UpdateChannel.stable);
    controller.channel = UpdateChannel.beta;
    expect(updater.channel, UpdateChannel.beta);
    await controller.check(force: true);
    expect(controller.info?.version.toString(), '1.2.0-beta.4');
  });
}
