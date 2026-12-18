/// Result of `irecovery -q` for a device in Recovery or DFU mode.
class IrecoveryInfo {
  const IrecoveryInfo({required this.fields});

  /// Raw `Key: Value` lines (`ECID`, `IPHONE MODEL`, `CPID`, `BDID`, …).
  final Map<String, String> fields;

  String? get ecid => fields['ECID'];

  /// `D221AP`-style model string (recovery and DFU report the same).
  String? get model => fields['IPHONE MODEL'] ?? fields['MODEL'];

  /// Parses the `Key: Value` output; tolerant to ordering, extra fields and
  /// platform-specific CRLF. Unknown lines are ignored, never fatal — the
  /// protocol is closed and a refused field must not break detection.
  static IrecoveryInfo? parse(String? stdout) {
    if (stdout == null || stdout.trim().isEmpty) return null;
    final fields = <String, String>{};
    for (final line in stdout.split('\n')) {
      final trimmed = line.trim();
      if (trimmed.isEmpty) continue;
      final colon = trimmed.indexOf(':');
      if (colon <= 0) continue;
      final key = trimmed.substring(0, colon).trim();
      final value = trimmed.substring(colon + 1).trim();
      if (key.isEmpty || value.isEmpty) continue;
      fields[key] = value;
    }
    if (fields.isEmpty) return null;
    return IrecoveryInfo(fields: fields);
  }
}
