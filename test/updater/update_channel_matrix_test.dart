import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:phone_intake_flutter/core/app_logger.dart';
import 'package:phone_intake_flutter/core/hashing.dart';
import 'package:phone_intake_flutter/core/semver.dart';
import 'package:phone_intake_flutter/services/updater/channel_switch.dart';
import 'package:phone_intake_flutter/services/updater/github_releases_client.dart';
import 'package:phone_intake_flutter/services/updater/github_update_service.dart';
import 'package:phone_intake_flutter/services/updater/update_service.dart';

/// Records what the service asked the platform installer to do.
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

/// One release of the simulated repository.
class _Rel {
  const _Rel(this.tag, {required this.prerelease, required this.code});

  /// Version without the leading `v` of the tag, e.g. `1.2.0-beta.6`.
  final String tag;
  final bool prerelease;

  /// `version_code` served from the release `latest.json` asset.
  final int code;
}

/// The update matrix over the real GitHub Releases path: stable <-> beta,
/// rollback-needed channels, downgrades and network dropouts.
///
/// The reference state mirrors the repository after the 1.2.0 promote:
/// stable 1.1.6 (code 14) and beta 1.2.0-beta.6 (code 18); the versionCode
/// grows monotonically across channels, so it alone decides whether a
/// candidate installs, is already newest, or would be a downgrade.
void main() {
  late HttpServer server;
  late Directory temp;
  late AppLogger logger;
  late _FakeInstaller installer;
  late MemoryUpdateCacheStore cache;
  final requestedPaths = <String>[];

  // Tags that publish no `version_code` (pre-scheme uploads): build-number
  // resolution returns null and classification falls back to SemVer.
  const noVersionCode = {'1.1.5'};

  final payload = List<int>.generate(96 * 1024, (i) => i & 0xFF);
  final digest = Hashing.sha256Hex(payload);

  var releases = <_Rel>[];
  var failAll = false;
  // Set to the base of a raw drop-server, so the APK asset URL points at a
  // connection that cuts mid-body (see the network-drop test).
  var apkBaseOverride = '';
  ServerSocket? dropServer;

  String base() => 'http://${server.address.host}:${server.port}';

  Map<String, Object> releaseJson(_Rel r) => {
    'tag_name': 'v${r.tag}',
    'name': 'v${r.tag}',
    'prerelease': r.prerelease,
    'draft': false,
    'body': 'notes for ${r.tag}',
    'published_at': '2026-12-14T08:36:24Z',
    'assets': [
      {
        'name': 'diagnostics-${r.tag}-android-arm64.apk',
        'browser_download_url': apkBaseOverride.isEmpty
            ? '${base()}/files/${r.tag}.apk'
            : '$apkBaseOverride/files/${r.tag}.apk',
        'size': payload.length,
        'digest': 'sha256:$digest',
      },
      {
        'name': 'latest.json',
        'browser_download_url': '${base()}/manifests/${r.tag}.json',
        'size': 64,
      },
    ],
  };

  Future<void> writeJson(HttpRequest request, String body) async {
    request.response.headers.contentType = ContentType.json;
    request.response.write(body);
    await request.response.close();
  }

  /// Serves the APK payload, supporting Range-based resume.
  Future<void> serveApk(HttpRequest request) async {
    final range = request.headers.value(HttpHeaders.rangeHeader);
    if (range != null) {
      final start = int.parse(
        RegExp(r'bytes=(\d+)-').firstMatch(range)!.group(1)!,
      );
      request.response.statusCode = HttpStatus.partialContent;
      request.response.headers.set(
        HttpHeaders.contentRangeHeader,
        'bytes $start-${payload.length - 1}/${payload.length}',
      );
      request.response.contentLength = payload.length - start;
      request.response.add(payload.sublist(start));
    } else {
      request.response.contentLength = payload.length;
      request.response.add(payload);
    }
    await request.response.close();
  }

  Future<void> handle(HttpRequest request) async {
    final path = request.uri.path;
    requestedPaths.add(path);
    if (failAll) {
      request.response.statusCode = HttpStatus.internalServerError;
      await request.response.close();
      return;
    }
    const apiRoot = '/repos/SCP073-Kain/diagnostics-app/releases';
    if (path == '$apiRoot/latest') {
      final stable = releases.where((r) => !r.prerelease).toList();
      if (stable.isEmpty) {
        request.response.statusCode = HttpStatus.notFound;
        await request.response.close();
        return;
      }
      final newest = stable.reduce((a, b) => a.code >= b.code ? a : b);
      await writeJson(request, jsonEncode(releaseJson(newest)));
      return;
    }
    if (path == apiRoot) {
      await writeJson(request, jsonEncode(releases.map(releaseJson).toList()));
      return;
    }
    if (path.startsWith('/manifests/')) {
      final tag = path.substring(
        '/manifests/'.length,
        path.length - '.json'.length,
      );
      if (noVersionCode.contains(tag)) {
        request.response.statusCode = HttpStatus.notFound;
        await request.response.close();
        return;
      }
      final release = releases.firstWhere((r) => r.tag == tag);
      await writeJson(
        request,
        jsonEncode({'version': release.tag, 'version_code': release.code}),
      );
      return;
    }
    if (path.startsWith('/files/')) {
      await serveApk(request);
      return;
    }
    request.response.statusCode = HttpStatus.notFound;
    await request.response.close();
  }

  setUp(() async {
    server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    temp = await Directory.systemTemp.createTemp('update-channel-matrix');
    logger = AppLogger(directory: Directory('${temp.path}/logs'));
    installer = _FakeInstaller();
    cache = MemoryUpdateCacheStore();
    requestedPaths.clear();
    releases = [
      const _Rel('1.1.6', prerelease: false, code: 14),
      const _Rel('1.2.0-beta.6', prerelease: true, code: 18),
    ];
    failAll = false;
    apkBaseOverride = '';
    dropServer = null;
    server.listen((request) async {
      try {
        await handle(request);
      } on Object {
        // A broken stub must not crash the test server loop.
      }
    });
  });

  tearDown(() async {
    await dropServer?.close();
    dropServer = null;
    await server.close(force: true);
    await temp.delete(recursive: true);
  });

  GithubUpdateService service({
    String version = '1.1.6+14',
    UpdateChannel channel = UpdateChannel.stable,
    String? baseUrl,
  }) => GithubUpdateService(
    manifestUrl: '',
    currentVersion: AppVersion.tryParse(version)!,
    platformKey: 'android-arm64',
    installer: installer,
    cache: cache,
    logger: logger,
    downloadDirectory: Directory('${temp.path}/downloads'),
    channel: channel,
    releases: GithubReleasesClient(
      owner: 'SCP073-Kain',
      repo: 'diagnostics-app',
      logger: logger,
      cache: cache,
      baseUrl: baseUrl ?? base(),
    ),
  );

  group('stable -> beta', () {
    test(
      'the stable channel sees its own release and skips the newer beta',
      () async {
        final updater = service();
        expect(await updater.check(), isNull);
        expect(
          requestedPaths,
          contains('/repos/SCP073-Kain/diagnostics-app/releases/latest'),
        );
        // The stable channel never lists pre-releases.
        expect(
          requestedPaths.any((path) => path.endsWith('/releases')),
          isFalse,
        );
        expect(installer.installed, isEmpty);
      },
    );

    test(
      'switching to beta finds the pre-release and installs it end to end',
      () async {
        final updater = service()..channel = UpdateChannel.beta;
        final info = await updater.check();
        expect(info!.version.toString(), '1.2.0-beta.6');
        final file = await updater.download(info);
        expect(await file.readAsBytes(), payload);
        expect(await updater.verify(file, info), isTrue);
        await updater.install(file, info);
        expect(installer.installed, hasLength(1));
      },
    );
  });

  group('beta -> stable', () {
    test(
      'after the promote the beta build switches back and updates',
      () async {
        releases = [
          ...releases,
          const _Rel('1.2.0', prerelease: false, code: 19),
        ];
        final updater = service(version: '1.2.0-beta.6+18');
        final info = await updater.check();
        expect(info!.version.toString(), '1.2.0');
        final file = await updater.download(info);
        expect(await file.readAsBytes(), payload);
        expect(await updater.verify(file, info), isTrue);
        await updater.install(file, info);
        expect(installer.installed, hasLength(1));
      },
    );

    test(
      'a beta user is moved to the newer stable, not the older beta',
      () async {
        releases = [
          const _Rel('1.3.0', prerelease: false, code: 20),
          const _Rel('1.2.0-beta.9', prerelease: true, code: 19),
        ];
        final updater = service(
          version: '1.2.0-beta.6+18',
          channel: UpdateChannel.beta,
        );
        final info = await updater.check();
        expect(info!.version.toString(), '1.3.0');
        expect(installer.installed, isEmpty);
      },
    );
  });

  group('rollback-needed channel', () {
    test(
      'returning to an older stable demands the wizard, never an install',
      () async {
        final updater = service(version: '1.2.0-beta.6+18');
        expect(await updater.check(), isNull);

        final latest = await updater.releases!.latestStable();
        final move = await updater.classifyCandidate(latest!);
        expect(move, ChannelMove.rollbackNeeded);
        expect(
          planChannelSwitch(
            ChannelStatus(
              channel: UpdateChannel.stable,
              move: move,
              candidateVersion: latest.version,
              candidateBuildNumber: 14,
            ),
          ),
          SwitchAction.wizard,
        );
        expect(installer.installed, isEmpty);
      },
    );

    test('rollback is delegated to the platform installer', () async {
      final updater = service();
      expect(await updater.rollback(), isTrue);
      expect(installer.rolledBack, isTrue);
    });
  });

  group('downgrade', () {
    test(
      'a release without version_code is refused via SemVer fallback',
      () async {
        final updater = service(version: '1.2.0-beta.6+18');
        expect(await updater.check(), isNull);
        expect(
          requestedPaths.any((path) => path.startsWith('/manifests/1.1.6')),
          isTrue,
        );
        expect(installer.installed, isEmpty);
      },
    );
  });

  group('network drop', () {
    test('an unreachable endpoint is reported as a network error', () async {
      final dead = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
      final port = dead.port;
      await dead.close();

      final updater = service(baseUrl: 'http://127.0.0.1:$port');
      await expectLater(
        updater.check(),
        throwsA(
          isA<UpdateException>().having(
            (error) => error.kind,
            'kind',
            UpdateErrorKind.network,
          ),
        ),
      );
    });

    test('an HTTP 500 from the API is reported as a network error', () async {
      failAll = true;
      final updater = service();
      await expectLater(
        updater.check(),
        throwsA(
          isA<UpdateException>().having(
            (error) => error.kind,
            'kind',
            UpdateErrorKind.network,
          ),
        ),
      );
    });

    test(
      'a download cut mid-stream keeps the partial file and resumes',
      () async {
        // A raw server that answers the request with half the body and then
        // destroys the connection: a real TCP reset, not a graceful early end.
        dropServer = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
        final dropPort = dropServer!.port;
        dropServer!.listen((socket) async {
          var head = '';
          await for (final chunk in socket) {
            head += utf8.decode(chunk, allowMalformed: true);
            if (head.contains('\r\n\r\n')) break;
          }
          socket.add(
            utf8.encode(
              'HTTP/1.1 200 OK\r\n'
              'Content-Type: application/octet-stream\r\n'
              'Content-Length: ${payload.length}\r\n'
              'Connection: close\r\n\r\n',
            ),
          );
          socket.add(payload.sublist(0, payload.length ~/ 2));
          await socket.flush();
          socket.destroy();
        });
        // Same file basename as the main server, so the retry resumes the
        // very same .part file.
        apkBaseOverride = 'http://127.0.0.1:$dropPort';

        final updater = service(
          version: '1.1.6+14',
          channel: UpdateChannel.beta,
        );
        final info = await updater.check();
        expect(info!.version.toString(), '1.2.0-beta.6');

        await expectLater(
          updater.download(info),
          throwsA(
            isA<UpdateException>().having(
              (error) => error.kind,
              'kind',
              UpdateErrorKind.network,
            ),
          ),
        );

        final part = File('${temp.path}/downloads/1.2.0-beta.6.apk.part');
        expect(await part.exists(), isTrue);
        final partialLength = await part.length();
        expect(partialLength, greaterThan(0));
        expect(partialLength, lessThan(payload.length));

        // Back online: the release is served by the main server again and the
        // retry resumes instead of restarting.
        apkBaseOverride = '';
        await dropServer!.close();
        dropServer = null;
        final info2 = await updater.check();
        expect(info2!.version.toString(), '1.2.0-beta.6');
        final file = await updater.download(info2);
        expect(await file.readAsBytes(), payload);
        expect(await part.exists(), isFalse);
        expect(await updater.verify(file, info), isTrue);
        await updater.install(file, info);
        expect(await installer.installed.single.length(), payload.length);
      },
    );
  });
}
