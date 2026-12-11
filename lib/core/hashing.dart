import 'dart:io';

import 'package:crypto/crypto.dart';

/// SHA-256 helpers used by the updater to validate downloaded artifacts.
class Hashing {
  const Hashing._();

  /// Lowercase hex digest of [bytes].
  static String sha256Hex(List<int> bytes) => sha256.convert(bytes).toString();

  /// Lowercase hex digest of a file, streamed so large installers do not have
  /// to be held in memory.
  static Future<String> sha256File(File file) async {
    final digest = await sha256.bind(file.openRead()).first;
    return digest.toString();
  }

  /// Constant-time-ish comparison of two hex digests.
  ///
  /// Accepts an optional `sha256:` prefix and is case-insensitive, because
  /// different tools format the same digest differently.
  static bool matches(String expected, String actual) {
    final left = _normalize(expected);
    final right = _normalize(actual);
    if (left.isEmpty || right.isEmpty || left.length != right.length) {
      return false;
    }
    var difference = 0;
    for (var index = 0; index < left.length; index++) {
      difference |= left.codeUnitAt(index) ^ right.codeUnitAt(index);
    }
    return difference == 0;
  }

  static String _normalize(String value) {
    var text = value.trim().toLowerCase();
    if (text.startsWith('sha256:')) text = text.substring(7);
    return text;
  }
}
