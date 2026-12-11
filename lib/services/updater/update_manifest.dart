import 'dart:convert';

import '../../core/semver.dart';

/// One downloadable artifact inside `latest.json`.
class UpdateArtifact {
  const UpdateArtifact({
    required this.url,
    required this.sha256,
    this.size,
    this.signature,
  });

  /// Absolute download URL.
  final String url;

  /// Expected SHA-256 of the file (hex, optional `sha256:` prefix).
  final String sha256;

  /// Size in bytes when the publisher knows it, used for the space check.
  final int? size;

  /// Detached signature (Tauri-style `.sig` contents) when the platform uses
  /// signature verification.
  final String? signature;

  factory UpdateArtifact.fromJson(Map<String, dynamic> json) {
    final url = json['url']?.toString() ?? '';
    if (url.isEmpty) {
      throw const FormatException('Update artifact is missing "url"');
    }
    return UpdateArtifact(
      url: url,
      sha256: json['sha256']?.toString() ?? '',
      size: json['size'] is num ? (json['size'] as num).toInt() : null,
      signature: json['signature']?.toString(),
    );
  }
}

/// Parsed `latest.json` manifest published with every GitHub release.
class UpdateManifest {
  const UpdateManifest({
    required this.version,
    required this.artifacts,
    this.notes = '',
    this.pubDate,
    this.releaseUrl,
  });

  final AppVersion version;
  final Map<String, UpdateArtifact> artifacts;

  /// Release notes shown in the update dialog.
  final String notes;
  final DateTime? pubDate;

  /// Human-facing release page, used by the "changelog" link.
  final String? releaseUrl;

  /// Artifact for [platformKey], or `null` when this platform is not shipped.
  UpdateArtifact? artifactFor(String platformKey) => artifacts[platformKey];

  factory UpdateManifest.fromJson(Map<String, dynamic> json) {
    final rawVersion = json['version']?.toString();
    final version = AppVersion.tryParse(rawVersion);
    if (version == null) {
      throw FormatException('Manifest has an invalid version: "$rawVersion"');
    }

    final rawPlatforms = json['platforms'];
    if (rawPlatforms is! Map) {
      throw const FormatException('Manifest is missing "platforms"');
    }
    final artifacts = <String, UpdateArtifact>{};
    rawPlatforms.forEach((key, value) {
      if (value is Map) {
        artifacts[key.toString()] = UpdateArtifact.fromJson(
          Map<String, dynamic>.from(value),
        );
      }
    });
    if (artifacts.isEmpty) {
      throw const FormatException('Manifest has no platform artifacts');
    }

    final rawDate = json['pub_date']?.toString();
    return UpdateManifest(
      version: version,
      artifacts: artifacts,
      notes: json['notes']?.toString() ?? '',
      pubDate: rawDate == null ? null : DateTime.tryParse(rawDate),
      releaseUrl: json['release_url']?.toString(),
    );
  }

  /// Parses the raw body of `latest.json`.
  factory UpdateManifest.parse(String body) {
    final decoded = jsonDecodeObject(body);
    return UpdateManifest.fromJson(decoded);
  }
}

/// `jsonDecode` that always yields a `Map<String, dynamic>`.
Map<String, dynamic> jsonDecodeObject(String body) {
  final decoded = jsonDecode(body);
  if (decoded is! Map) {
    throw const FormatException('Manifest root must be a JSON object');
  }
  return Map<String, dynamic>.from(decoded);
}
