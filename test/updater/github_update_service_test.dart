import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:phone_intake_flutter/core/app_logger.dart';
import 'package:phone_intake_flutter/core/hashing.dart';
import 'package:phone_intake_flutter/core/semver.dart';
import 'package:phone_intake_flutter/services/updater/github_update_service.dart';
import 'package:phone_intake_flutter/services/updater/update_service.dart';

/// Records what the service asked the installer to do.
class _FakeInstaller implements UpdateInstaller {
  final List<File> installed = [];
  bool rolledBack = false;

  @override
  bool get supportsSilentInstall => false;

  @override
  Future<void> install(File file, UpdateInfo info) async => installed.add(file);

  @override
  Future<bool> rollback() async {
    rolledBack = true;
    return true;
  }
}

void main() {
  late HttpServer server;
  late Directory temp;
  late AppLogger logger;
  late _FakeInstaller installer;
  late MemoryUpdateCacheStore cache;

  final payload = utf8.encode('diagnostics-app payload v2');
  final payloadDigest = Hashing.sha256Hex(payload);

  setUp(() async {
    server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    temp = await Directory.systemTemp.createTemp('updater-test');
    logger = AppLogger(directory: Directory('${temp.path}/logs'));
    installer = _FakeInstaller();
    cache = MemoryUpdateCacheStore();
  });

  tearDown(() async {
    await server.close(force: true);
    await temp.delete(recursive: true);
  });

  String base() => 'http://${server.address.host}:${server.port}';

  String manifest({String version = '0.1.1', String? sha256, int? size}) =>
      jsonEncode({
        'version': version,
        'notes': 'Тестовое обновление',
        'platforms': {
          'android-arm64': {
            'url': '${base()}/app-$version.apk',
            'sha256': sha256 ?? payloadDigest,
            'size': size ?? payload.length,
          },
        },
      });

  Future<void> serve({
    String? body,
    int manifestStatus = 200,
    String? etag = '"v1"',
    int payloadStatus = 200,
    bool ignoreRange = false,
  }) async {
    server.listen((request) async {
      final path = request.uri.path;
      if (path.endsWith('latest.json')) {
        if (etag != null &&
            request.headers.value(HttpHeaders.ifNoneMatchHeader) == etag) {
          request.response.statusCode = HttpStatus.notModified;
          await request.response.close();
          return;
        }
        request.response.statusCode = manifestStatus;
        if (etag != null) {
          request.response.headers.set(HttpHeaders.etagHeader, etag);
        }
        request.response.write(body ?? manifest());
        await request.response.close();
        return;
      }

      // Payload endpoint.
      if (payloadStatus != 200) {
        request.response.statusCode = payloadStatus;
        await request.response.close();
        return;
      }
      final range = request.headers.value(HttpHeaders.rangeHeader);
      if (range != null && !ignoreRange) {
        final start = int.parse(
          RegExp(r'bytes=(\d+)-').firstMatch(range)!.group(1)!,
        );
        request.response.statusCode = HttpStatus.partialContent;
        request.response.headers.set(
          HttpHeaders.contentRangeHeader,
          'bytes $start-${payload.length - 1}/${payload.length}',
        );
        request.response.add(payload.sublist(start));
      } else {
        request.response.add(payload);
      }
      await request.response.close();
    });
  }

  GithubUpdateService service({String version = '0.1.0'}) =>
      GithubUpdateService(
        manifestUrl: '${base()}/latest.json',
        currentVersion: AppVersion.parse(version),
        platformKey: 'android-arm64',
        installer: installer,
        cache: cache,
        logger: logger,
        downloadDirectory: Directory('${temp.path}/downloads'),
      );

  test('reports an update when the manifest is newer', () async {
    await serve();
    final info = await service().check();
    expect(info, isNotNull);
    expect(info!.version.toString(), '0.1.1');
    expect(info.artifact.sha256, payloadDigest);
  });

  test('returns null when the running version is current', () async {
    await serve(body: manifest(version: '0.1.0'));
    expect(await service().check(), isNull);
  });

  test('a 304 response still reports the available update', () async {
    await serve();
    final updater = service();
    expect(await updater.check(), isNotNull);
    // The second call sends If-None-Match, the server answers 304, and the
    // service re-requests without the ETag instead of claiming "up to date".
    final second = await updater.check();
    expect(second, isNotNull);
    expect(second!.version.toString(), '0.1.1');
  });

  test('surfaces GitHub rate limiting as a dedicated error', () async {
    await serve(manifestStatus: 403);
    await expectLater(
      service().check(),
      throwsA(
        isA<UpdateException>().having(
          (error) => error.kind,
          'kind',
          UpdateErrorKind.rateLimited,
        ),
      ),
    );
  });

  test('reports a broken manifest', () async {
    await serve(body: '{not json');
    await expectLater(
      service().check(),
      throwsA(
        isA<UpdateException>().having(
          (error) => error.kind,
          'kind',
          UpdateErrorKind.manifest,
        ),
      ),
    );
  });

  test('reports a missing platform artifact', () async {
    await serve();
    final updater = GithubUpdateService(
      manifestUrl: '${base()}/latest.json',
      currentVersion: AppVersion.parse('0.1.0'),
      platformKey: 'windows-x86_64',
      installer: installer,
      cache: cache,
      logger: logger,
      downloadDirectory: Directory('${temp.path}/downloads'),
    );
    await expectLater(
      updater.check(),
      throwsA(
        isA<UpdateException>().having(
          (error) => error.kind,
          'kind',
          UpdateErrorKind.noArtifact,
        ),
      ),
    );
  });

  test('downloads, verifies and hands the file to the installer', () async {
    await serve();
    final updater = service();
    final info = await updater.check();
    final file = await updater.download(info!);
    expect(await file.length(), payload.length);
    expect(await updater.verify(file, info), isTrue);
    await updater.install(file, info);
    expect(installer.installed.single.path, file.path);
  });

  test('reports progress while downloading', () async {
    await serve();
    final updater = service();
    final info = await updater.check();
    final events = <DownloadProgress>[];
    await updater.download(info!, onProgress: events.add);
    expect(events, isNotEmpty);
    expect(events.last.received, payload.length);
    expect(events.last.total, payload.length);
  });

  test('rejects a file whose hash does not match', () async {
    await serve();
    final updater = service();
    final info = await updater.check();
    final file = await updater.download(info!);
    await file.writeAsString('tampered');
    await expectLater(
      updater.verify(file, info),
      throwsA(
        isA<UpdateException>().having(
          (error) => error.kind,
          'kind',
          UpdateErrorKind.hashMismatch,
        ),
      ),
    );
  });

  test('resumes a partial download with a Range request', () async {
    await serve();
    final updater = service();
    final info = await updater.check();
    final part = File('${temp.path}/downloads/app-0.1.1.apk.part');
    await part.parent.create(recursive: true);
    await part.writeAsBytes(payload.sublist(0, 5));

    final file = await updater.download(info!);
    expect(await file.readAsBytes(), payload);
  });

  test('restarts when the server ignores the Range header', () async {
    await serve(ignoreRange: true);
    final updater = service();
    final info = await updater.check();
    final part = File('${temp.path}/downloads/app-0.1.1.apk.part');
    await part.parent.create(recursive: true);
    await part.writeAsBytes(payload.sublist(0, 5));

    final file = await updater.download(info!);
    expect(await file.readAsBytes(), payload);
  });

  test('remembers a skipped version', () async {
    await serve();
    final updater = service();
    final info = await updater.check();
    await updater.skipVersion(info!.version);
    expect(await updater.check(), isNull);
    // A forced check still reports it.
    expect(await updater.check(force: true), isNotNull);
  });

  test('ignores pre-releases on the stable channel', () async {
    await serve(body: manifest(version: '0.2.0-beta.1'));
    expect(await service().check(), isNull);
  });

  test('reports pre-releases on the beta channel', () async {
    await serve(body: manifest(version: '0.2.0-beta.1'));
    final updater = GithubUpdateService(
      manifestUrl: '${base()}/latest.json',
      currentVersion: AppVersion.parse('0.1.0'),
      platformKey: 'android-arm64',
      installer: installer,
      cache: cache,
      logger: logger,
      downloadDirectory: Directory('${temp.path}/downloads'),
      channel: UpdateChannel.beta,
    );
    expect((await updater.check())?.version.toString(), '0.2.0-beta.1');
  });

  test('writes updater logs to the log file', () async {
    await serve();
    await service().check();
    final log = File('${temp.path}/logs/updater.log');
    expect(await log.exists(), isTrue);
    expect(await log.readAsString(), contains('is available'));
  });

  test('reports an unconfigured manifest URL instead of a network error', () async {
    final updater = GithubUpdateService(
      manifestUrl:
          'https://github.com/OWNER/repo/releases/latest/download/latest.json',
      currentVersion: AppVersion.parse('0.1.0'),
      platformKey: 'android-arm64',
      installer: installer,
      cache: cache,
      logger: logger,
      downloadDirectory: Directory('${temp.path}/downloads'),
    );
    await expectLater(
      updater.check(),
      throwsA(
        isA<UpdateException>().having(
          (error) => error.kind,
          'kind',
          UpdateErrorKind.manifest,
        ),
      ),
    );
  });

  test('reports HTTP 404 as a manifest error', () async {
    server.listen((request) async {
      request.response.statusCode = HttpStatus.notFound;
      await request.response.close();
    });
    await expectLater(
      service().check(),
      throwsA(
        isA<UpdateException>().having(
          (error) => error.kind,
          'kind',
          UpdateErrorKind.manifest,
        ),
      ),
    );
  });

  test('reports a stalled download as a network error', () async {
    server.listen((request) async {
      if (request.uri.path.endsWith('latest.json')) {
        request.response.statusCode = HttpStatus.ok;
        request.response.write(manifest());
        await request.response.close();
        return;
      }
      // Payload endpoint: headers plus a first chunk, then silence. Without
      // a stall watchdog the download would hang forever.
      request.response.statusCode = HttpStatus.ok;
      request.response.write('part');
      await request.response.flush();
    });
    final stalled = GithubUpdateService(
      manifestUrl: '${base()}/latest.json',
      currentVersion: AppVersion.parse('0.1.0'),
      platformKey: 'android-arm64',
      installer: installer,
      cache: cache,
      logger: logger,
      downloadDirectory: Directory('${temp.path}/downloads'),
      requestTimeout: const Duration(seconds: 2),
      stallTimeout: const Duration(seconds: 1),
    );
    final info = await stalled.check();
    final started = DateTime.now();
    await expectLater(
      stalled.download(info!),
      throwsA(
        isA<UpdateException>()
            .having((error) => error.kind, 'kind', UpdateErrorKind.network)
            .having((error) => error.message, 'message', contains('stalled')),
      ),
    );
    final elapsed = DateTime.now().difference(started);
    expect(elapsed, lessThan(const Duration(seconds: 10)));
  });
}
