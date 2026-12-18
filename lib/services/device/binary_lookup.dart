import 'dart:io';

import 'process_runner.dart';

/// Locates bundled/installed external binaries (adb, libimobiledevice
/// tools). Bundle locations come first — the macOS sandbox forbids
/// spawning binaries outside the app container, so the decision
/// «встраивать platform-tools/idevice-бинари» makes them first-class
/// bundle resources; PATH is the fallback for development runs.
abstract final class BinaryLookup {
  /// Candidate absolute paths for [binary] (platform-appropriate suffix).
  static List<String> bundlePaths(String binary) {
    final exe = binary.endsWith('.exe') ? binary : '$binary.exe';
    final name = Platform.isWindows ? exe : binary;
    final exeDir = File(Platform.resolvedExecutable).parent.path;
    final candidates = <String>[];
    if (Platform.isMacOS) {
      candidates.add(
        '${File(Platform.resolvedExecutable).parent.parent.path}'
        '/Resources/bin/$name',
      );
    }
    candidates.add('$exeDir/bin/$name');
    return candidates;
  }

  /// Returns the executable to spawn: a bundle path when present, else the
  /// bare name (PATH); null when [probe] (a cheap `--version`-style run)
  /// cannot confirm the bare name either.
  static Future<String?> resolve(
    String binary, {
    List<String> probeArguments = const ['--version'],
    ProcessRunner runner = const ProcessRunner(),
  }) async {
    for (final path in bundlePaths(binary)) {
      if (File(path).existsSync()) return path;
    }
    final works = await runner.run(binary, probeArguments) != null;
    return works ? binary : null;
  }
}
