import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import '../../core/app_logger.dart';
import '../../core/semver.dart';
import 'update_service.dart';

/// One GitHub release, reduced to what the updater needs.
class GithubRelease {
  const GithubRelease({
    required this.version,
    required this.isPrerelease,
    required this.isDraft,
    required this.tagName,
    required this.assets,
    this.name,
    this.body = '',
    this.publishedAt,
  });

  final AppVersion version;
  final bool isPrerelease;
  final bool isDraft;
  final String tagName;
  final String? name;

  /// Release notes (Markdown).
  final String body;
  final DateTime? publishedAt;
  final List<GithubAsset> assets;

  /// Artifact for a platform key such as `android-arm64`.
  ///
  /// Assets are matched by file name, never by list position, so adding a new
  /// asset to a release cannot silently change what users download.
  ///
  /// Format-specific keys (`-appimage`, `-deb`, `-tar.gz`) additionally
  /// require the asset name to end with the corresponding extension: a
  /// tarball must never be matched as an installable AppImage, and an
  /// AppImage must never be matched for a `.deb` install. The legacy
  /// "first token" fallback does not apply to such keys.
  GithubAsset? assetFor(String platformKey) {
    final tokens = platformKey.split('-');
    final formatSuffix = _formatSuffix(platformKey);
    if (formatSuffix != null) {
      for (final asset in assets) {
        final name = asset.name.toLowerCase();
        final matchesPlatform = tokens.every(name.contains);
        if (matchesPlatform && name.endsWith(formatSuffix)) return asset;
      }
      return null;
    }
    for (final asset in assets) {
      final name = asset.name.toLowerCase();
      final matchesPlatform = tokens.every(name.contains);
      if (matchesPlatform && _looksInstallable(name)) return asset;
    }
    // Fall back to any installable asset that matches the first token
    // (e.g. `android` for a universal APK).
    for (final asset in assets) {
      final name = asset.name.toLowerCase();
      if (name.contains(tokens.first) && _looksInstallable(name)) return asset;
    }
    return null;
  }

  /// File extension required for a format-specific key, or null.
  ///
  /// `.tar.gz` stays installable only for `-tar.gz` keys and for the legacy
  /// macOS bundle archives (`*.app.tar.gz`) handled by [_looksInstallable].
  static String? _formatSuffix(String platformKey) {
    if (platformKey.endsWith('-appimage')) return '.appimage';
    if (platformKey.endsWith('-deb')) return '.deb';
    if (platformKey.endsWith('-tar.gz')) return '.tar.gz';
    return null;
  }

  bool _looksInstallable(String name) =>
      name.endsWith('.apk') ||
      name.endsWith('.dmg') ||
      name.endsWith('.tar.gz') ||
      name.endsWith('.zip') ||
      name.endsWith('.exe') ||
      name.endsWith('.msi') ||
      name.endsWith('.appimage') ||
      name.endsWith('.deb') ||
      name.endsWith('.pkg');

  factory GithubRelease.fromJson(Map<String, dynamic> json) {
    final tag = json['tag_name']?.toString() ?? '';
    final version =
        AppVersion.tryParse(tag) ??
        AppVersion.tryParse(json['name']?.toString());
    if (version == null) {
      throw FormatException('Release has an unparsable version: "$tag"');
    }
    final rawAssets = json['assets'];
    final assets = <GithubAsset>[];
    if (rawAssets is List) {
      for (final item in rawAssets) {
        if (item is Map) {
          assets.add(GithubAsset.fromJson(Map<String, dynamic>.from(item)));
        }
      }
    }
    final published = DateTime.tryParse(json['published_at']?.toString() ?? '');
    return GithubRelease(
      version: version,
      isPrerelease: json['prerelease'] == true,
      isDraft: json['draft'] == true,
      tagName: tag,
      name: json['name']?.toString(),
      body: json['body']?.toString() ?? '',
      publishedAt: published,
      assets: assets,
    );
  }
}

class GithubAsset {
  const GithubAsset({
    required this.name,
    required this.downloadUrl,
    this.size,
    this.digest,
  });

  final String name;
  final String downloadUrl;
  final int? size;

  /// `sha256:<hex>` when GitHub publishes it, otherwise null.
  final String? digest;

  factory GithubAsset.fromJson(Map<String, dynamic> json) => GithubAsset(
    name: json['name']?.toString() ?? '',
    downloadUrl: json['browser_download_url']?.toString() ?? '',
    size: json['size'] is num ? (json['size'] as num).toInt() : null,
    digest: json['digest']?.toString(),
  );

  /// SHA-256 from the release digest field, without the `sha256:` prefix.
  String? get sha256 {
    final value = digest;
    if (value == null) return null;
    return value.startsWith('sha256:') ? value.substring(7) : value;
  }
}

/// Which channel the user follows.
enum ReleaseChannel { release, beta }

/// Chooses the version to offer for a channel.
///
/// * [ReleaseChannel.release] ignores drafts and pre-releases entirely.
/// * [ReleaseChannel.beta] considers pre-releases *and* stable releases, so a
///   beta user is never stuck on an older beta when a newer stable shipped.
///
/// Versions are compared with SemVer rules, never as strings.
GithubRelease? selectRelease({
  required List<GithubRelease> releases,
  required ReleaseChannel channel,
}) {
  GithubRelease? best;
  for (final release in releases) {
    if (release.isDraft) continue;
    if (channel == ReleaseChannel.release && release.isPrerelease) continue;
    if (best == null || release.version.isNewerThan(best.version)) {
      best = release;
    }
  }
  return best;
}

/// Fetches releases from the public GitHub REST API.
///
/// No token is embedded: public releases are readable anonymously. Conditional
/// requests keep the API quota low.
class GithubReleasesClient {
  GithubReleasesClient({
    required this.owner,
    required this.repo,
    required this.logger,
    HttpClient? client,
    this.cache,
    this.userAgent = 'diagnostics-app-updater',
    this.token,
    this.baseUrl = 'https://api.github.com',
    this.requestTimeout = const Duration(seconds: 30),
  }) : _client =
           client ??
           (HttpClient()..connectionTimeout = const Duration(seconds: 30));

  final String owner;
  final String repo;
  final AppLogger logger;
  final String userAgent;
  final HttpClient _client;

  /// Optional storage for the last release payload.
  ///
  /// GitHub answers `304 Not Modified` to a conditional request, which carries
  /// no body. Without the cached body the client cannot tell "nothing changed"
  /// from "there are no releases" and would report "up to date" while an update
  /// is still pending — so the body is kept next to the ETag.
  final UpdateCacheStore? cache;

  /// Optional read-only token for authenticated checks.
  ///
  /// The app never sets it: builds are anonymous so no secret ships in the
  /// binary. It exists for tests and for operators who run the client from a
  /// machine with a token, where the anonymous 60 requests/hour limit is tight.
  final String? token;

  /// REST API root; overridable so tests can point the client at a local
  /// server (and enterprise installs at their own host).
  final String baseUrl;

  /// Time a single request may take before it is reported as a network
  /// failure; injectable for tests.
  final Duration requestTimeout;

  static const _perPage = 20;
  static const _maxBytes = 2 * 1024 * 1024;

  String get _base => '$baseUrl/repos/$owner/$repo/releases';

  /// Latest stable release (`releases/latest` already excludes drafts and
  /// pre-releases on GitHub's side).
  Future<GithubRelease?> latestStable({String? etag}) async {
    final url = '$_base/latest';
    final response = await _readWithCache(url, etag: etag);
    if (response.status == HttpStatus.notFound) return null;
    _checkStatus(response.status);
    final json = jsonDecode(response.body);
    if (json is! Map) throw const FormatException('Unexpected release payload');
    return GithubRelease.fromJson(Map<String, dynamic>.from(json));
  }

  /// All releases, newest first. Used for the beta channel and for picking
  /// the maximum version across beta and stable.
  Future<List<GithubRelease>> list({String? etag}) async {
    final url = '$_base?per_page=$_perPage';
    final response = await _readWithCache(url, etag: etag);
    _checkStatus(response.status);
    final json = jsonDecode(response.body);
    if (json is! List) throw const FormatException('Unexpected releases list');
    final releases = <GithubRelease>[];
    for (final item in json) {
      if (item is! Map) continue;
      try {
        releases.add(GithubRelease.fromJson(Map<String, dynamic>.from(item)));
      } on FormatException {
        // A release with a non-SemVer tag is skipped, not fatal.
        continue;
      }
    }
    return releases;
  }

  /// Fetches one release by tag, or null when it does not exist.
  Future<GithubRelease?> byTag(String tag) async {
    final url = '$_base/tags/$tag';
    final response = await _readWithCache(url);
    if (response.status == HttpStatus.notFound) return null;
    _checkStatus(response.status);
    final json = jsonDecode(response.body);
    if (json is! Map) throw const FormatException('Unexpected release payload');
    return GithubRelease.fromJson(Map<String, dynamic>.from(json));
  }

  /// Picks the release to offer for [channel].
  Future<GithubRelease?> pick({
    required ReleaseChannel channel,
    String? etag,
  }) async {
    if (channel == ReleaseChannel.release) {
      return latestStable(etag: etag);
    }
    final releases = await list(etag: etag);
    return selectRelease(releases: releases, channel: channel);
  }

  void _checkStatus(int code) {
    if (code == HttpStatus.forbidden || code == HttpStatus.tooManyRequests) {
      throw UpdateException(
        UpdateErrorKind.rateLimited,
        'GitHub API returned $code',
      );
    }
    if (code != HttpStatus.ok) {
      throw UpdateException(
        UpdateErrorKind.network,
        'GitHub API returned $code',
      );
    }
  }

  /// Reads a JSON body, resolving `304 Not Modified` from the cache.
  ///
  /// Falls back to a fresh unconditional request when nothing is cached yet
  /// (first run, or the preference was cleared), so callers always see the
  /// current state instead of an empty list.
  Future<({int status, String body})> _readWithCache(
    String url, {
    String? etag,
  }) async {
    var response = await _get(url, etag: etag);
    if (response.statusCode == HttpStatus.notModified) {
      final cached = await cache?.read(_bodyKey(url));
      await response.drain<void>();
      if (cached != null && cached.isNotEmpty) {
        await logger.info('GET $url -> 304, reusing the cached payload.');
        return (status: HttpStatus.ok, body: cached);
      }
      await logger.info('GET $url -> 304 without a cached payload, retrying.');
      response = await _get(url);
    }
    if (response.statusCode == HttpStatus.ok) {
      final body = await _read(response);
      await cache?.write(_bodyKey(url), body);
      return (status: HttpStatus.ok, body: body);
    }
    await response.drain<void>();
    return (status: response.statusCode, body: '');
  }

  String _bodyKey(String url) => 'updater.body.$url';

  Future<HttpClientResponse> _get(String url, {String? etag}) async {
    final request = await _client.getUrl(Uri.parse(url));
    request.headers
      ..set(HttpHeaders.userAgentHeader, userAgent)
      ..set(HttpHeaders.acceptHeader, 'application/vnd.github+json')
      ..set('X-GitHub-Api-Version', '2022-11-28');
    if (etag != null) request.headers.set(HttpHeaders.ifNoneMatchHeader, etag);
    final token = this.token;
    if (token != null && token.isNotEmpty) {
      request.headers.set(HttpHeaders.authorizationHeader, 'Bearer $token');
    }
    final response = await request.close().timeout(
      requestTimeout,
      onTimeout: () => throw UpdateException(
        UpdateErrorKind.network,
        'Timed out requesting $url after ${requestTimeout.inSeconds} s',
      ),
    );
    // The anonymous API quota is tight; surface the remaining budget so a
    // "rate limited" report can be diagnosed from the log alone.
    await logger.info(
      'GET $url → ${response.statusCode} '
      '(X-RateLimit-Remaining: '
      '${response.headers.value('x-ratelimit-remaining') ?? 'n/a'})',
    );
    return response;
  }

  Future<String> _read(HttpClientResponse response) async {
    final builder = BytesBuilder(copy: false);
    await for (final chunk in response.timeout(
      requestTimeout,
      onTimeout: (sink) {
        sink.addError(
          UpdateException(
            UpdateErrorKind.network,
            'No data for ${requestTimeout.inSeconds} s',
          ),
        );
        sink.close();
      },
    )) {
      builder.add(chunk);
      if (builder.length > _maxBytes) {
        throw UpdateException(
          UpdateErrorKind.manifest,
          'GitHub response is larger than $_maxBytes bytes',
        );
      }
    }
    return utf8.decode(builder.takeBytes());
  }
}
