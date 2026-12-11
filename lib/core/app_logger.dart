import 'dart:async';
import 'dart:io';

import 'package:path/path.dart' as p;

/// Rolling file log for the updater.
///
/// Writes to `<appSupport>/logs/updater.log`, rotates at ~1 MB and never
/// throws: a logging failure must not break an update check.
class AppLogger {
  AppLogger({required this.directory, this.fileName = 'updater.log'});

  final Directory directory;
  final String fileName;

  static const int _maxBytes = 1024 * 1024;
  File? _file;

  File get file => _file ??= File(p.join(directory.path, fileName));

  Future<void> info(String message) => _write('INFO', message);

  Future<void> warn(String message) => _write('WARN', message);

  Future<void> error(String message, [Object? cause]) =>
      _write('ERROR', cause == null ? message : '$message — $cause');

  Future<void> _write(String level, String message) async {
    try {
      await directory.create(recursive: true);
      final target = file;
      if (await target.exists() && await target.length() > _maxBytes) {
        await target.rename('${target.path}.1');
      }
      final stamp = DateTime.now().toIso8601String();
      await target.writeAsString(
        '$stamp [$level] $message\n',
        mode: FileMode.append,
        flush: true,
      );
    } on Object {
      // Logging is best-effort by design.
    }
  }
}
