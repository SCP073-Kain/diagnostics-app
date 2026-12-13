/// Semantic version parsing and comparison.
///
/// Supports the full SemVer 2.0.0 grammar used by release tags
/// (`MAJOR.MINOR.PATCH[-prerelease][+build]`). Build metadata is ignored for
/// ordering, exactly as the specification requires.
class AppVersion implements Comparable<AppVersion> {
  const AppVersion({
    required this.major,
    required this.minor,
    required this.patch,
    this.preRelease = const [],
    this.build = const [],
    this.raw = '',
  });

  final int major;
  final int minor;
  final int patch;

  /// Dot-separated pre-release identifiers (`beta.1` → `['beta', '1']`).
  final List<String> preRelease;

  /// Dot-separated build metadata identifiers.
  final List<String> build;

  /// Original string this version was parsed from.
  final String raw;

  /// Parses `1.2.3`, `v1.2.3`, `1.2.3-beta.1`, `1.2.3+42`.
  ///
  /// Returns `null` for anything that is not a valid SemVer string, so callers
  /// can treat a broken manifest as an error instead of crashing.
  static AppVersion? tryParse(String? input) {
    if (input == null) return null;
    var text = input.trim();
    if (text.startsWith('v') || text.startsWith('V')) {
      text = text.substring(1);
    }
    if (text.isEmpty) return null;

    final match = RegExp(
      r'^(\d+)\.(\d+)\.(\d+)'
      r'(?:-([0-9A-Za-z.-]+))?'
      r'(?:\+([0-9A-Za-z.-]+))?$',
    ).firstMatch(text);
    if (match == null) return null;

    final pre = match.group(4);
    final build = match.group(5);
    return AppVersion(
      major: int.parse(match.group(1)!),
      minor: int.parse(match.group(2)!),
      patch: int.parse(match.group(3)!),
      preRelease: pre == null || pre.isEmpty ? const [] : pre.split('.'),
      build: build == null || build.isEmpty ? const [] : build.split('.'),
      raw: text,
    );
  }

  static AppVersion parse(String input) {
    final version = tryParse(input);
    if (version == null) {
      throw FormatException('Invalid semantic version: "$input"');
    }
    return version;
  }

  bool get isPreRelease => preRelease.isNotEmpty;

  /// `1.2.3-beta.1` for pre-releases, `1.2.3` otherwise.
  String get core => '$major.$minor.$patch';

  /// First numeric build-metadata token, or null.
  ///
  /// The release pipeline publishes `X.Y.Z+build` where the build is the
  /// monotonic Android versionCode (`1.2.0-beta.2+12` → 12). Ordering inside
  /// the updater uses this number when both sides know it, so a stable
  /// "rollback" release (e.g. `1.1.6+13`) outranks a beta with a lower code
  /// even though its version string is older.
  int? get buildNumber {
    for (final token in build) {
      final value = int.tryParse(token);
      if (value != null) return value;
    }
    return null;
  }

  @override
  String toString() =>
      isPreRelease ? '$core-${preRelease.join('.')}' : core;

  @override
  int compareTo(AppVersion other) {
    if (major != other.major) return major.compareTo(other.major);
    if (minor != other.minor) return minor.compareTo(other.minor);
    if (patch != other.patch) return patch.compareTo(other.patch);
    return _comparePreRelease(preRelease, other.preRelease);
  }

  /// A release outranks any pre-release of the same core version.
  static int _comparePreRelease(List<String> a, List<String> b) {
    if (a.isEmpty && b.isEmpty) return 0;
    if (a.isEmpty) return 1;
    if (b.isEmpty) return -1;
    final length = a.length < b.length ? a.length : b.length;
    for (var index = 0; index < length; index++) {
      final left = a[index];
      final right = b[index];
      final leftNumber = int.tryParse(left);
      final rightNumber = int.tryParse(right);
      int result;
      if (leftNumber != null && rightNumber != null) {
        result = leftNumber.compareTo(rightNumber);
      } else if (leftNumber != null) {
        // Numeric identifiers always have lower precedence than alphanumeric.
        result = -1;
      } else if (rightNumber != null) {
        result = 1;
      } else {
        result = left.compareTo(right);
      }
      if (result != 0) return result;
    }
    return a.length.compareTo(b.length);
  }

  bool isNewerThan(AppVersion other) => compareTo(other) > 0;

  @override
  bool operator ==(Object other) =>
      other is AppVersion && compareTo(other) == 0;

  @override
  int get hashCode => Object.hash(major, minor, patch, preRelease.join('.'));
}
