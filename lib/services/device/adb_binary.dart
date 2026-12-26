import 'dart:io';

import 'binary_lookup.dart';
import 'process_runner.dart';

/// Resolves the adb executable for desktop hosts. Order (macOS App Sandbox
/// forbids spawning binaries outside the app container, so the bundled
/// copy must win):
/// 1. bundle candidates — `<app>/Contents/Resources/bin/adb` (macOS) and
///    `<exe dir>/bin/adb` (`BinaryLookup.bundlePaths`);
/// 2. `$ANDROID_HOME/platform-tools/adb`;
/// 3. `$HOME/Library/Android/sdk/platform-tools/adb` (macOS only);
/// 4. bare `adb` through a `adb version` PATH probe.
///
/// A positive result is cached for the session; a negative one is NOT —
/// tools may appear (adb server start, SDK install) without a restart.
class AdbBinaryResolver {
  /// Environment for every adb invocation: an explicit loopback server
  /// socket. Under the macOS sandbox adb cannot resolve `localhost`, which
  /// is the default `tcp:5037` server spec — the client then falls back to
  /// forking a server that the sandbox forbids to listen.
  static const Map<String, String> serverEnvironment = {
    'ADB_SERVER_SOCKET': 'tcp:127.0.0.1:5037',
  };

  /// Non-macOS adb client calls run without any `ADB_SERVER_SOCKET`
  /// override (ProcessRunner also removes an inherited variable from the
  /// child environment block).
  static const Map<String, String> localServerEnvironment = {};

  /// Socket environment for regular adb client calls on this host. Only
  /// macOS App Sandbox needs the numeric loopback address (`localhost`
  /// resolution is restricted there); Windows and Linux must use adb's
  /// native `tcp:5037` default so auto-start of the local server works.
  static Map<String, String> get platformServerEnvironment =>
      Platform.isMacOS ? serverEnvironment : localServerEnvironment;

  AdbBinaryResolver({
    this.bundleCandidates,
    String? sdkRoot = _fromEnvironment,
    String? home = _fromEnvironment,
    ProcessRunner? runner,
  }) : sdkRoot = sdkRoot == _fromEnvironment
           ? Platform.environment['ANDROID_HOME']
           : sdkRoot,
       home = home == _fromEnvironment ? Platform.environment['HOME'] : home,
       _runner =
           runner ??
           ProcessRunner(
             environment: AdbBinaryResolver.platformServerEnvironment,
           );

  /// Sentinel: «read [Platform.environment]» — passing an explicit null
  /// instead disables that lookup entirely (deterministic tests).
  static const String _fromEnvironment = '\u0000env';

  /// Overrides [BinaryLookup.bundlePaths] (tests inject temp candidates).
  final List<String>? bundleCandidates;
  final String? sdkRoot;
  final String? home;
  final ProcessRunner _runner;

  String? _cache;

  /// Where the last positive [resolve] found adb:
  /// 'bundle', 'sdk', 'path' — or null when nothing was found.
  String? resolvedFrom;

  /// Absolute path of the last positive [resolve]; null when adb is
  /// missing or only the bare PATH name was confirmed.
  String? get lastPath => _cache;

  /// Absolute path or bare `adb` (PATH); null when nothing was found.
  Future<String?> resolve() async {
    if (_cache != null) return _cache;
    final binary = Platform.isWindows ? 'adb.exe' : 'adb';
    final candidates = <(String, String)>[
      for (final path in bundleCandidates ?? BinaryLookup.bundlePaths('adb'))
        (path, 'bundle'),
      if (sdkRoot != null) ('$sdkRoot/platform-tools/$binary', 'sdk'),
      // The standard macOS SDK location only — Windows/Linux have no
      // equivalent default worth probing.
      if (!Platform.isWindows && home != null)
        ('$home/Library/Android/sdk/platform-tools/$binary', 'sdk'),
    ];
    for (final (path, source) in candidates) {
      if (File(path).existsSync()) {
        return _cacheWith(path, source);
      }
    }
    // PATH lookup: run the binary itself (Process.run resolves PATH).
    final probe = await _runner.run(binary, const ['version']);
    if (probe == null) return null; // no negative caching
    return _cacheWith(binary, 'path');
  }

  String _cacheWith(String path, String source) {
    _cache = path;
    resolvedFrom = source;
    return path;
  }
}
