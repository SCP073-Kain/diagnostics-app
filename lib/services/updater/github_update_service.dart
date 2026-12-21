import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';
import 'dart:io';

import 'package:path/path.dart' as p;

import '../../core/app_logger.dart';
import '../../core/hashing.dart';
import '../../core/semver.dart';
import 'github_releases_client.dart';
import 'update_manifest.dart';
import 'update_service.dart';

export 'update_service.dart'
    show ChannelMove, ChannelStatus, MemoryUpdateCacheStore, UpdateCacheStore;

/// `latest.json` based updater used by every platform.
///
/// The manifest is published with each GitHub release:
///
/// ```json
/// {
///   "version": "0.1.1",
///   "notes": "…",
///   "platforms": {
///     "android-arm64": {"url": "…", "sha256": "…", "size": 123},
///     "macos-aarch64": {"url": "…", "sha256": "…"}
///   }
/// }
/// ```
class GithubUpdateService implements UpdateService {
  GithubUpdateService({
    required this.manifestUrl,
    required this.currentVersion,
    required this.platformKey,
    required this.installer,
    required this.cache,
    required this.logger,
    required this.downloadDirectory,
    this.channel = UpdateChannel.stable,
    this.releases,
    HttpClient? client,
    this.requestTimeout = const Duration(seconds: 30),
    this.stallTimeout = const Duration(seconds: 60),
  }) : _client =
           client ??
           (HttpClient()..connectionTimeout = const Duration(seconds: 30));

  /// Absolute URL of `latest.json`.
  final String manifestUrl;

  @override
  final AppVersion currentVersion;

  /// Key inside `platforms`, e.g. `android-arm64` or `macos-aarch64`.
  final String platformKey;

  /// Channel the checks follow.
  ///
  /// Mutable because the user switches channels in the settings: the
  /// controller forwards every change here. It used to be final, so a user
  /// on the beta channel still checked `releases/latest` — the beta channel
  /// could never see beta releases.
  UpdateChannel channel;

  /// When set, releases come from the GitHub REST API (channels: release and
  /// beta) instead of a single `latest.json` file.
  final GithubReleasesClient? releases;
  final UpdateInstaller installer;
  final UpdateCacheStore cache;
  final AppLogger logger;

  /// Directory where installers are downloaded.
  final Directory downloadDirectory;
  final HttpClient _client;

  /// Time a single request may take before it is reported as a network
  /// failure; injectable for tests.
  final Duration requestTimeout;

  /// Time a download may receive no data before it is considered stalled;
  /// injectable for tests.
  final Duration stallTimeout;

  static const _etagKey = 'updater.etag';
  static const _skippedKey = 'updater.skipped';
  static const _buildPrefix = 'updater.build.';

  /// Maximum size accepted for a manifest, to reject a broken endpoint early.
  static const int _maxManifestBytes = 512 * 1024;

  @override
  Future<UpdateInfo?> check({bool force = false}) =>
      _check(force: force, useEtag: !force);

  Future<UpdateInfo?> _check({
    required bool force,
    required bool useEtag,
  }) async {
    final api = releases;
    if (api != null) {
      return _checkViaApi(api, force: force, useEtag: useEtag);
    }
    // A placeholder URL means the build was produced without a release
    // repository; report that instead of a generic network error.
    if (manifestUrl.contains('OWNER/') || manifestUrl.isEmpty) {
      await logger.warn('Manifest URL is not configured: $manifestUrl');
      throw UpdateException(
        UpdateErrorKind.manifest,
        'Update URL is not configured in this build',
      );
    }
    final etag = useEtag ? await cache.read(_etagKey) : null;
    try {
      final response = await _get(manifestUrl, etag: etag);
      if (response.statusCode == HttpStatus.notModified) {
        // "Not modified" only means the manifest is unchanged, not that the
        // app is current: the previous answer may have been an available
        // update. Re-request without the ETag to read the body.
        await logger.info(
          'Manifest not modified (304), reading the body again.',
        );
        return await _check(force: force, useEtag: false);
      }
      if (response.statusCode == HttpStatus.forbidden ||
          response.statusCode == HttpStatus.tooManyRequests) {
        throw UpdateException(
          UpdateErrorKind.rateLimited,
          'GitHub API returned ${response.statusCode}',
        );
      }
      if (response.statusCode == HttpStatus.notFound) {
        throw UpdateException(
          UpdateErrorKind.manifest,
          'Manifest not found (HTTP 404)',
        );
      }
      if (response.statusCode != HttpStatus.ok) {
        throw UpdateException(
          UpdateErrorKind.network,
          'HTTP ${response.statusCode} while requesting the manifest',
        );
      }

      final body = await _readLimited(response, _maxManifestBytes);
      final newEtag = response.headers.value(HttpHeaders.etagHeader);
      if (newEtag != null) await cache.write(_etagKey, newEtag);

      final manifest = UpdateManifest.parse(body);
      if (!manifest.version.isNewerThan(currentVersion)) {
        await logger.info(
          'Current version $currentVersion is not older than ${manifest.version}.',
        );
        return null;
      }

      final skipped = await cache.read(_skippedKey);
      if (!force && skipped == manifest.version.toString()) {
        await logger.info(
          'Version ${manifest.version} was skipped by the user.',
        );
        return null;
      }

      if (channel == UpdateChannel.stable && manifest.version.isPreRelease) {
        await logger.info(
          'Pre-release ${manifest.version} is not for the stable channel.',
        );
        return null;
      }

      final artifact = manifest.artifactFor(platformKey);
      if (artifact == null) {
        throw UpdateException(
          UpdateErrorKind.noArtifact,
          'No artifact for $platformKey',
        );
      }
      await logger.info('Update ${manifest.version} is available.');
      return UpdateInfo(
        manifest: manifest,
        artifact: artifact,
        platformKey: platformKey,
      );
    } on UpdateException {
      rethrow;
    } on SocketException catch (error) {
      await logger.error('No network while checking for an update', error);
      throw UpdateException(UpdateErrorKind.network, 'No network', error);
    } on FormatException catch (error) {
      await logger.error('Malformed update manifest', error);
      throw UpdateException(
        UpdateErrorKind.manifest,
        'Malformed manifest',
        error,
      );
    } on Object catch (error) {
      await logger.error('Update check failed', error);
      throw UpdateException(UpdateErrorKind.unknown, 'Check failed', error);
    }
  }

  /// Channel-aware check through the GitHub REST API.
  ///
  /// `release` reads `releases/latest` (GitHub already excludes drafts and
  /// pre-releases there); `beta` lists releases and picks the highest SemVer
  /// across pre-releases and stable, so a beta user is never stuck on an old
  /// beta when a newer stable exists.
  Future<UpdateInfo?> _checkViaApi(
    GithubReleasesClient api, {
    required bool force,
    required bool useEtag,
  }) async {
    final etag = useEtag ? await cache.read(_etagKey) : null;
    try {
      final picked = await api.pick(
        channel: channel == UpdateChannel.beta
            ? ReleaseChannel.beta
            : ReleaseChannel.release,
        etag: etag,
      );
      if (picked == null) {
        await logger.info('No releases for the ${channel.name} channel.');
        return null;
      }
      // Belt and braces: GitHub already excludes pre-releases from
      // `releases/latest`, but a misbehaving endpoint must not leak a beta
      // (any `-beta`/`-rc` suffix) into a stable-only build either.
      if (channel == UpdateChannel.stable && picked.version.isPreRelease) {
        await logger.info(
          'Pre-release ${picked.version} is not for the stable channel.',
        );
        return null;
      }
      final move = await classifyCandidate(picked);
      if (move != ChannelMove.updateAvailable) {
        await logger.info(
          'Channel ${channel.name} candidate ${picked.version} is '
          '$move for the running $currentVersion.',
        );
        return null;
      }
      final skipped = await cache.read(_skippedKey);
      if (!force && skipped == picked.version.toString()) {
        await logger.info('Version ${picked.version} was skipped by the user.');
        return null;
      }
      final asset = picked.assetFor(platformKey);
      if (asset == null) {
        throw UpdateException(
          UpdateErrorKind.noArtifact,
          'Release ${picked.version} has no file for $platformKey',
        );
      }
      await logger.info(
        'Update ${picked.version} is available (channel ${channel.name}).',
      );
      return UpdateInfo(
        manifest: UpdateManifest(
          version: picked.version,
          artifacts: {
            platformKey: UpdateArtifact(
              url: asset.downloadUrl,
              sha256: asset.sha256 ?? '',
              size: asset.size,
            ),
          },
          notes: picked.body,
          pubDate: picked.publishedAt,
          releaseUrl:
              'https://github.com/${api.owner}/${api.repo}/releases/tag/${picked.tagName}',
        ),
        artifact: UpdateArtifact(
          url: asset.downloadUrl,
          sha256: asset.sha256 ?? '',
          size: asset.size,
        ),
        platformKey: platformKey,
      );
    } on UpdateException {
      rethrow;
    } on SocketException catch (error) {
      await logger.error('No network while checking for an update', error);
      throw UpdateException(UpdateErrorKind.network, 'No network', error);
    } on FormatException catch (error) {
      await logger.error('Malformed GitHub response', error);
      throw UpdateException(
        UpdateErrorKind.manifest,
        'Malformed GitHub response',
        error,
      );
    }
  }

  /// Remembers that the user does not want this version.
  Future<void> skipVersion(AppVersion version) =>
      cache.write(_skippedKey, version.toString());

  /// Resolves the monotonic build number (versionCode) published for a
  /// release.
  ///
  /// Each release ships a `latest.json` asset; the pipeline writes the build
  /// into its `version_code` field. The answer is cached per tag. Releases
  /// published before the scheme (or manual uploads without the field) return
  /// null and the caller falls back to SemVer comparison.
  Future<int?> resolveBuildNumber(GithubRelease release) async {
    final key = '$_buildPrefix${release.tagName}';
    final cached = await cache.read(key);
    if (cached != null) return int.tryParse(cached);
    GithubAsset? manifestAsset;
    for (final asset in release.assets) {
      if (asset.name.toLowerCase() == 'latest.json') manifestAsset = asset;
    }
    if (manifestAsset == null) return null;
    try {
      final response = await _get(manifestAsset.downloadUrl);
      if (response.statusCode != HttpStatus.ok) return null;
      final body = await _readLimited(response, _maxManifestBytes);
      final json = jsonDecode(body);
      final code = json is Map ? json['version_code'] : null;
      final value = code is num ? code.toInt() : int.tryParse('$code');
      if (value == null) return null;
      await cache.write(key, '$value');
      return value;
    } on Object catch (error) {
      await logger.warn(
        'Could not resolve the build number of ${release.tagName}: $error',
      );
      return null;
    }
  }

  /// Whether [candidate] can be installed over the running build.
  ///
  /// Build numbers decide when both sides know them (the release scheme keeps
  /// the versionCode monotonically growing across channels, so a stable
  /// rollback release outranks an older-coded beta); otherwise the comparison
  /// falls back to SemVer, where a stable version outranks its own betas.
  Future<ChannelMove> classifyCandidate(GithubRelease candidate) async {
    final installed = currentVersion.buildNumber;
    final candidateBuild = await resolveBuildNumber(candidate);
    if (installed != null && candidateBuild != null) {
      if (candidateBuild > installed) return ChannelMove.updateAvailable;
      if (candidateBuild == installed) return ChannelMove.alreadyNewest;
      return ChannelMove.rollbackNeeded;
    }
    if (candidate.version.isNewerThan(currentVersion)) {
      return ChannelMove.updateAvailable;
    }
    if (candidate.version == currentVersion) {
      return ChannelMove.alreadyNewest;
    }
    return ChannelMove.rollbackNeeded;
  }

  @override
  Future<File> download(
    UpdateInfo info, {
    void Function(DownloadProgress progress)? onProgress,
  }) async {
    final artifact = info.artifact;
    final target = File(p.join(downloadDirectory.path, _fileNameFor(info)));
    final part = File('${target.path}.part');
    await downloadDirectory.create(recursive: true);

    final existing = await part.exists() ? await part.length() : 0;
    final expectedSize = artifact.size;
    if (expectedSize != null && existing == expectedSize) {
      return part.rename(target.path);
    }
    if (expectedSize != null && existing > expectedSize) {
      await part.delete();
    }
    await _ensureSpace(expectedSize, existing);

    final start = await part.exists() ? await part.length() : 0;
    final response = await _get(
      artifact.url,
      headers: start > 0 ? {'Range': 'bytes=$start-'} : const {},
    );

    if (start > 0 && response.statusCode != HttpStatus.partialContent) {
      // Server ignored the range request; restart from scratch.
      await part.delete();
      return download(info, onProgress: onProgress);
    }
    if (response.statusCode != HttpStatus.ok &&
        response.statusCode != HttpStatus.partialContent) {
      throw UpdateException(
        UpdateErrorKind.network,
        'HTTP ${response.statusCode} while downloading the file',
      );
    }

    final total =
        artifact.size ??
        (response.contentLength >= 0 ? response.contentLength + start : null);
    var received = start;
    var windowStart = DateTime.now();
    var windowBytes = 0;
    final sink = part.openWrite(mode: FileMode.append);
    try {
      await for (final chunk in _watchdog(response, stallTimeout)) {
        sink.add(chunk);
        received += chunk.length;
        windowBytes += chunk.length;
        final elapsed = DateTime.now().difference(windowStart);
        var speed = 0.0;
        if (elapsed.inMilliseconds >= 250) {
          speed = windowBytes / (elapsed.inMilliseconds / 1000);
          windowStart = DateTime.now();
          windowBytes = 0;
        }
        onProgress?.call(
          DownloadProgress(
            received: received,
            total: total,
            bytesPerSecond: speed,
          ),
        );
      }
    } on UpdateException {
      rethrow;
    } on Object catch (error) {
      // A connection drop mid-stream surfaces here as a raw socket/HTTP
      // error; report it like every other network failure and keep the
      // partial file so the next attempt resumes instead of restarting.
      await logger.error('Download failed mid-stream', error);
      throw UpdateException(
        UpdateErrorKind.network,
        'Download interrupted: $error',
        error,
      );
    } finally {
      await sink.close();
    }

    if (total != null && received < total) {
      await logger.warn('Download interrupted: $received of $total bytes.');
      throw UpdateException(
        UpdateErrorKind.network,
        'Download interrupted ($received of $total)',
      );
    }
    return part.rename(target.path);
  }

  @override
  Future<bool> verify(File file, UpdateInfo info) async {
    final expected = info.artifact.sha256;
    if (expected.isEmpty) {
      await logger.error(
        'The manifest has no SHA-256, verification is impossible.',
      );
      throw UpdateException(
        UpdateErrorKind.manifest,
        'The manifest is missing sha256',
      );
    }
    final actual = await Hashing.sha256File(file);
    if (!Hashing.matches(expected, actual)) {
      await logger.error('SHA-256 mismatch: expected $expected, got $actual.');
      throw UpdateException(
        UpdateErrorKind.hashMismatch,
        'Expected $expected, got $actual',
      );
    }
    final size = info.artifact.size;
    if (size != null && await file.length() != size) {
      throw UpdateException(
        UpdateErrorKind.hashMismatch,
        'File size does not match the manifest',
      );
    }
    await logger.info('SHA-256 verified for ${file.path}.');
    return true;
  }

  @override
  Future<void> install(File file, UpdateInfo info) async {
    try {
      await installer.install(file, info);
      await logger.info(
        'Installation of ${info.version} was handed to the platform.',
      );
    } on UpdateException {
      rethrow;
    } on Object catch (error) {
      await logger.error('Installation failed', error);
      throw UpdateException(
        UpdateErrorKind.install,
        'Installation failed',
        error,
      );
    }
  }

  @override
  Future<bool> rollback() => installer.rollback();

  Future<HttpClientResponse> _get(
    String url, {
    String? etag,
    Map<String, String> headers = const {},
  }) async {
    final uri = Uri.parse(url);
    final request = await _client.getUrl(uri);
    request.followRedirects = true;
    request.headers.set(HttpHeaders.userAgentHeader, 'diagnostics-app-updater');
    if (etag != null) {
      request.headers.set(HttpHeaders.ifNoneMatchHeader, etag);
    }
    headers.forEach(request.headers.set);
    return request.close().timeout(
      requestTimeout,
      onTimeout: () => throw UpdateException(
        UpdateErrorKind.network,
        'Timed out requesting $url after ${requestTimeout.inSeconds} s',
      ),
    );
  }

  /// Wraps [response] so a silent stream (no data for [timeout]) fails
  /// instead of hanging forever.
  Stream<List<int>> _watchdog(HttpClientResponse response, Duration timeout) =>
      response.timeout(
        timeout,
        onTimeout: (sink) {
          sink.addError(
            UpdateException(
              UpdateErrorKind.network,
              'Download stalled: no data for ${timeout.inSeconds} s',
            ),
          );
          sink.close();
        },
      );

  Future<String> _readLimited(HttpClientResponse response, int limit) async {
    final builder = BytesBuilder(copy: false);
    await for (final chunk in _watchdog(response, requestTimeout)) {
      builder.add(chunk);
      if (builder.length > limit) {
        throw UpdateException(
          UpdateErrorKind.manifest,
          'Manifest is larger than $limit bytes',
        );
      }
    }
    return utf8.decode(builder.takeBytes());
  }

  Future<void> _ensureSpace(int? expectedSize, int existing) async {
    if (expectedSize == null) return;
    final remaining = expectedSize - existing;
    if (remaining <= 0) return;
    // Keep a 64 MB reserve so the system does not fill up.
    final needed = remaining + 64 * 1024 * 1024;
    final free = await _freeSpace();
    if (free != null && free < needed) {
      throw UpdateException(
        UpdateErrorKind.noSpace,
        'Free $free bytes, need $needed',
      );
    }
  }

  /// Free bytes on the download volume, or `null` when unknown.
  Future<int?> _freeSpace() async {
    try {
      if (Platform.isMacOS || Platform.isLinux) {
        final result = await Process.run('df', ['-k', downloadDirectory.path]);
        if (result.exitCode != 0) return null;
        final lines = const LineSplitter().convert(result.stdout.toString());
        if (lines.length < 2) return null;
        final parts = lines[1].split(RegExp(r'\s+'));
        if (parts.length < 4) return null;
        final availableKb = int.tryParse(parts[3]);
        return availableKb == null ? null : availableKb * 1024;
      }
    } on Object {
      // Disk probing is best-effort.
    }
    return null;
  }

  String _fileNameFor(UpdateInfo info) {
    final uri = Uri.tryParse(info.artifact.url);
    final name = uri == null ? '' : p.basename(uri.path);
    if (name.isEmpty) return 'update-${info.version}.bin';
    return name;
  }
}
