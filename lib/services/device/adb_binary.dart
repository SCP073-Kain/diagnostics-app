import 'dart:io';

import 'process_runner.dart';

/// Resolves the adb executable for desktop hosts: ANDROID_HOME /
/// standard SDK location first, then PATH. The navigation spec wants the
/// platform-tools either bundled or downloaded with a hash check — that
/// packaging step is a separate decision (THIRD_PARTY / build scripts);
/// until it lands, the resolver documents what it found so the UI can show
/// an honest «tools missing» state instead of failing silently.
class AdbBinaryResolver {
  AdbBinaryResolver({String? sdkRoot})
    : sdkRoot = sdkRoot ?? Platform.environment['ANDROID_HOME'];

  final String? sdkRoot;
  String? _cache;

  /// Absolute path or bare `adb` (PATH); null when nothing was found.
  Future<String?> resolve() async {
    if (_cache != null) return _cache;
    final binary = Platform.isWindows ? 'adb.exe' : 'adb';
    final candidates = <String>[
      if (sdkRoot != null) '$sdkRoot/platform-tools/$binary',
      if (Platform.environment['HOME'] != null)
        '${Platform.environment['HOME']}/Library/Android/sdk/platform-tools/$binary',
    ];
    for (final candidate in candidates) {
      if (File(candidate).existsSync()) {
        _cache = candidate;
        return _cache;
      }
    }
    // PATH lookup: run the binary itself (Process.run resolves PATH).
    final probe = await const ProcessRunner().run('adb', const ['version']);
    _cache = probe == null ? null : 'adb';
    return _cache;
  }
}
