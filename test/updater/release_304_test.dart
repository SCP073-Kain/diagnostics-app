import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:phone_intake_flutter/core/app_logger.dart';
import 'package:phone_intake_flutter/services/updater/github_releases_client.dart';
import 'package:phone_intake_flutter/services/updater/github_update_service.dart';

/// A `304 Not Modified` carries no body. It must never be reported as
/// "no releases", otherwise a pending update silently disappears after the
/// second check or after switching the channel.
void main() {
  late HttpServer server;
  late Directory temp;
  late AppLogger logger;
  late MemoryUpdateCacheStore cache;

  const etag = '"releases-v1"';

  final releasesJson = jsonEncode([
    {
      'tag_name': 'v1.1.0-beta.1',
      'name': 'v1.1.0-beta.1',
      'prerelease': true,
      'draft': false,
      'published_at': '2026-12-12T13:38:50Z',
      'body': 'notes',
      'assets': [
        {
          'name': 'diagnostics-1.1.0-beta.1-android-arm64.apk',
          'browser_download_url':
              'https://example.com/diagnostics-1.1.0-beta.1-android-arm64.apk',
          'size': 1024,
          'digest': 'sha256:abc',
        },
      ],
    },
  ]);

  final latestJson = jsonEncode({
    'tag_name': 'v1.0.1',
    'name': 'v1.0.1',
    'prerelease': false,
    'draft': false,
    'published_at': '2026-12-11T23:35:48Z',
    'body': 'stable notes',
    'assets': const [],
  });

  var conditionalRequests = 0;
  var unconditionalRequests = 0;

  setUp(() async {
    conditionalRequests = 0;
    unconditionalRequests = 0;
    server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    temp = await Directory.systemTemp.createTemp('releases-304');
    logger = AppLogger(directory: Directory('${temp.path}/logs'));
    cache = MemoryUpdateCacheStore();

    server.listen((request) async {
      final isConditional =
          request.headers.value(HttpHeaders.ifNoneMatchHeader) != null;
      if (isConditional) {
        conditionalRequests++;
        request.response.statusCode = HttpStatus.notModified;
        await request.response.close();
        return;
      }
      unconditionalRequests++;
      final path = request.uri.path;
      if (path.contains('/missing/')) {
        request.response.statusCode = HttpStatus.notFound;
        await request.response.close();
        return;
      }
      final body = path.endsWith('/latest') ? latestJson : releasesJson;
      request.response.statusCode = HttpStatus.ok;
      request.response.headers.set(HttpHeaders.etagHeader, etag);
      request.response.headers.contentType = ContentType.json;
      request.response.write(body);
      await request.response.close();
    });
  });

  tearDown(() async {
    await server.close(force: true);
    await temp.delete(recursive: true);
  });

  GithubReleasesClient client({UpdateCacheStore? store}) =>
      GithubReleasesClient(
        owner: 'SCP073-Kain',
        repo: 'diagnostics-app-releases',
        logger: logger,
        cache: store,
        baseUrl: 'http://${server.address.host}:${server.port}',
      );

  test('a 304 with a cached body still returns the releases', () async {
    final api = client(store: cache);
    final first = await api.list();
    expect(first, hasLength(1));

    // The next conditional call is answered with 304.
    final second = await api.list(etag: etag);
    expect(conditionalRequests, 1);
    expect(
      second,
      hasLength(1),
      reason: '304 must not look like "no releases"',
    );
    expect(second.first.tagName, 'v1.1.0-beta.1');
    expect(second.first.assetFor('android-arm64'), isNotNull);
  });

  test('a 304 without a cached body re-reads the resource', () async {
    final api = client(store: cache);
    // No previous call filled the cache, so the client must ask again without
    // the validator instead of returning an empty list.
    final releases = await api.list(etag: etag);
    expect(conditionalRequests, 1);
    expect(unconditionalRequests, 1);
    expect(releases, hasLength(1));
  });

  test('the latest stable release survives a 304', () async {
    final api = client(store: cache);
    final first = await api.latestStable();
    expect(first?.tagName, 'v1.0.1');

    final second = await api.latestStable(etag: etag);
    expect(second?.tagName, 'v1.0.1');
    expect(second?.version.toString(), '1.0.1');
  });

  test('without a cache the client is still correct', () async {
    final api = client();
    expect(await api.list(), hasLength(1));
    expect(await api.list(etag: etag), hasLength(1));
  });

  test('a missing repository still reports null for latest', () async {
    // 404 is a real "no stable release", not a modification.
    final api = GithubReleasesClient(
      owner: 'SCP073-Kain',
      repo: 'diagnostics-app-releases',
      logger: logger,
      cache: cache,
      baseUrl: 'http://${server.address.host}:${server.port}/missing',
    );
    expect(await api.latestStable(), isNull);
  });
}
