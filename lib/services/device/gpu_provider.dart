import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import '../../models/gpu_load.dart';
import 'adb_binary.dart';
import 'device_log.dart';
import 'process_runner.dart';

enum GpuVendor { adreno, mali, unknown }

/// Per-source attempt outcome — isolated so one failing source never stops
/// the remaining chain steps.
class GpuSourceAttempt {
  const GpuSourceAttempt({this.reading, required this.failReason});

  final GpuLoadReading? reading;
  final String failReason;
}

/// Binary Perfetto trace summary (`ftrace` `power/gpu_frequency` + `gpu.counters`).
class PerfettoTraceGpuData {
  const PerfettoTraceGpuData({
    required this.frequenciesKhz,
    required this.counters,
    this.counterNames = const {},
  });

  /// Raw `GpuFrequencyFtraceEvent.state` values (kernel reports in kHz).
  final List<double> frequenciesKhz;
  final List<double> counters;

  /// Optional counter descriptors/candidate names found in packets (used
  /// only to label genuine utilization counters — never guessed into %).
  final Set<String> counterNames;
}

/// Pure, dependency-free protobuf wire parser for Perfetto traces.
///
/// Field numbers verified against official google/perfetto `.proto` files:
/// * `Trace.packet` = 1 (`TracePacket`)
/// * `TracePacket.ftrace_events` = 1 (`FtraceEventBundle`), `.gpu_counter_event` = 52
/// * `FtraceEventBundle.event` = 2 (`FtraceEvent`)
/// * `FtraceEvent.timestamp` = 1, `.gpu_frequency` = 332
/// * `GpuFrequencyFtraceEvent.gpu_id` = 1, `.state` = 2 (frequency in kHz)
/// * `GpuCounterEvent.counter_descriptor` = 1, `.counters` = 2 (`counter_id`=1, `int_value`=2, `double_value`=3)
class PerfettoGpuParser {
  const PerfettoGpuParser._();

  /// Parses binary Perfetto trace bytes (e.g. pulled via `adb pull`).
  static PerfettoTraceGpuData parseTraceBytes(List<int> bytes) {
    final data = Uint8List.fromList(bytes);
    final freqs = <double>[];
    final counters = <double>[];
    final names = <String>{};
    try {
      for (final packet in _subMessages(data, 1)) {
        for (final field in _parseFields(packet)) {
          if (field.wireType == 2 && field.fieldNumber == 1) {
            // ftrace_events bundle
            for (final event in _subMessages(field.bytes, 2)) {
              for (final evField in _parseFields(event)) {
                if (evField.wireType == 2 && evField.fieldNumber == 332) {
                  for (final gf in _parseFields(evField.bytes)) {
                    if (gf.fieldNumber == 2 && gf.wireType == 0) {
                      freqs.add(gf.varint.toDouble());
                    }
                  }
                }
              }
            }
          } else if (field.wireType == 2 && field.fieldNumber == 52) {
            // GpuCounterEvent
            for (final sub in _parseFields(field.bytes)) {
              if (sub.wireType == 2 && sub.fieldNumber == 1) {
                _collectPrintableStrings(sub.bytes, names);
              } else if (sub.wireType == 2 && sub.fieldNumber == 2) {
                for (final cf in _parseFields(sub.bytes)) {
                  if (cf.fieldNumber == 2 && cf.wireType == 0) {
                    counters.add(cf.varint.toDouble());
                  } else if (cf.fieldNumber == 3 && cf.wireType == 1) {
                    final d = ByteData.sublistView(cf.fixedBytes)
                        .getFloat64(0, Endian.little);
                    if (!d.isNaN && d.isFinite) counters.add(d);
                  }
                }
              }
            }
          }
        }
      }
    } on Object {
      // Truncated/corrupted packets: return whatever was parsed safely.
    }
    return PerfettoTraceGpuData(
      frequenciesKhz: freqs,
      counters: counters,
      counterNames: names,
    );
  }

  /// Parses human-readable Perfetto text traces / line summaries (also used
  /// for readable unit-test examples). Never throws on garbage lines.
  static PerfettoTraceGpuData parseTextOutput(String? text) {
    final freqs = <double>[];
    final counters = <double>[];
    if (text == null || text.isEmpty) {
      return const PerfettoTraceGpuData(frequenciesKhz: [], counters: []);
    }
    for (final rawLine in text.split('\n')) {
      final line = rawLine.trim();
      if (line.isEmpty || !line.toLowerCase().contains('gpu')) continue;
      if (line.toLowerCase().contains('gpu_frequency') ||
          line.toLowerCase().contains('gpu_freq')) {
        final m = RegExp(
          r'(?:state|freq|frequency|freq_khz)?\s*[=:]\s*(\d+(?:\.\d+)?)',
        ).firstMatch(line);
        final fallback = m ?? RegExp(r'(\d{5,9})(?:\s*kHz)?').firstMatch(line);
        if (fallback != null) {
          final v = double.tryParse(fallback.group(1)!);
          if (v != null && v > 0) freqs.add(v);
        }
      } else if (line.toLowerCase().contains('util') ||
          line.toLowerCase().contains('gpu_load') ||
          line.toLowerCase().contains('gpu_busy')) {
        final m = RegExp(
          r'(?:value|utilization|load)?\s*[=:]?\s*(\d+(?:\.\d+)?)%?\s*$',
        ).firstMatch(line);
        if (m != null) {
          final v = double.tryParse(m.group(1)!);
          if (v != null && v >= 0 && v <= 100) counters.add(v);
        }
      }
    }
    return PerfettoTraceGpuData(frequenciesKhz: freqs, counters: counters);
  }

  static List<List<int>> _subMessages(List<int> data, int fieldNo) {
    final out = <List<int>>[];
    for (final f in _parseFields(data)) {
      if (f.fieldNumber == fieldNo && f.wireType == 2) out.add(f.bytes);
    }
    return out;
  }

  static void _collectPrintableStrings(List<int> data, Set<String> into) {
    final b = StringBuffer();
    void flush() {
      if (b.length >= 3 && b.length < 80) {
        final s = b.toString();
        if (RegExp(r'^[a-zA-Z0-9_. -]+$').hasMatch(s)) into.add(s);
      }
      b.clear();
    }

    for (final byte in data) {
      if (byte >= 32 && byte < 127) {
        b.writeCharCode(byte);
      } else {
        flush();
      }
    }
    flush();
  }

  static List<_PbField> _parseFields(List<int> data) {
    final out = <_PbField>[];
    var pos = 0;
    while (pos < data.length) {
      final int tag;
      try {
        final r = _readVarint(data, pos);
        tag = r.value;
        pos = r.next;
      } on Object {
        break;
      }
      if (tag == 0) break;
      final fn = tag >> 3;
      final wt = tag & 7;
      if (fn == 0) break;
      switch (wt) {
        case 0:
          try {
            final r = _readVarint(data, pos);
            out.add(_PbField(fn, wt, varint: r.value));
            pos = r.next;
          } on Object {
            return out;
          }
        case 2:
          try {
            final r = _readVarint(data, pos);
            final length = r.value;
            final start = r.next;
            if (length < 0 || start + length > data.length) return out;
            out.add(
              _PbField(fn, wt, bytes: data.sublist(start, start + length)),
            );
            pos = start + length;
          } on Object {
            return out;
          }
        case 1:
          if (pos + 8 > data.length) return out;
          out.add(
            _PbField(
              fn,
              wt,
              fixedBytes: Uint8List.fromList(data.sublist(pos, pos + 8)),
            ),
          );
          pos += 8;
        case 5:
          if (pos + 4 > data.length) return out;
          pos += 4;
        default:
          // Groups or invalid wire types: stop cleanly rather than misalign.
          return out;
      }
    }
    return out;
  }

  static _VarintResult _readVarint(List<int> data, int start) {
    var value = 0;
    var shift = 0;
    var pos = start;
    while (pos < data.length && shift <= 63) {
      final byte = data[pos];
      pos++;
      value |= (byte & 0x7f) << shift;
      if ((byte & 0x80) == 0) return _VarintResult(value, pos);
      shift += 7;
    }
    throw const FormatException('invalid varint');
  }
}

class _VarintResult {
  const _VarintResult(this.value, this.next);
  final int value;
  final int next;
}

class _PbField {
  _PbField(
    this.fieldNumber,
    this.wireType, {
    this.varint = 0,
    List<int>? bytes,
    Uint8List? fixedBytes,
  }) : bytes = bytes == null ? Uint8List(0) : Uint8List.fromList(bytes),
       fixedBytes = fixedBytes ?? Uint8List(0);

  final int fieldNumber;
  final int wireType;
  final int varint;
  final Uint8List bytes;
  final Uint8List fixedBytes;
}

/// Result of running Perfetto through its shell CLI (kept injectable so unit
/// tests exercise the full chain without spawning real processes).
typedef GpuShellRunner = Future<ProcessResultInfo?> Function(
  List<String> arguments,
  Duration timeout,
);

/// Modular GPU load reader: tries sources in spec order and returns the first
/// working one; frequency is never presented as utilization %.
class AndroidGpuProvider {
  AndroidGpuProvider({
    ProcessRunner? runner,
    ProcessRunner? traceRunner,
    AdbBinaryResolver? adb,
    this._shellRunner,
    this._perfettoStarter,
    String? localTempDir,
    void Function(String message)? log,
    this._enablePerfetto = true,
    this._enableRootFallback = true,
  }) : _adb = adb ?? AdbBinaryResolver(),
       _localTempDir = localTempDir ?? Directory.systemTemp.path,
       _log = log ?? DeviceLog.instance.event,
       _runner =
           runner ??
           ProcessRunner(
             timeout: const Duration(seconds: 6),
             environment: AdbBinaryResolver.platformServerEnvironment,
             observer: DeviceLog.instance.record,
           ),
       _traceRunner =
           traceRunner ??
           ProcessRunner(
             timeout: const Duration(seconds: 20),
             environment: AdbBinaryResolver.platformServerEnvironment,
             observer: DeviceLog.instance.record,
           );

  /// Shared production instance so every card/provider construction shares
  /// one single-flight + rate-limit gate (Perfetto never runs in parallel).
  static final AndroidGpuProvider shared = AndroidGpuProvider();

  static const Duration minInterval = Duration(milliseconds: 1500);

  final AdbBinaryResolver _adb;
  final ProcessRunner _runner;
  final ProcessRunner _traceRunner;
  final GpuShellRunner? _shellRunner;
  final Future<ProcessResultInfo?> Function(
    String adbPath,
    String remotePath,
    String pbtxtConfig,
  )?
  _perfettoStarter;
  final String _localTempDir;
  final void Function(String message) _log;
  final bool _enablePerfetto;
  final bool _enableRootFallback;

  Future<GpuLoadReading>? _inFlight;
  DateTime? _lastRunAt;
  GpuLoadReading? _lastResult;

  /// Runs the source chain with single-flight mutual exclusion (never two
  /// Perfetto traces at once) and a minimum 1.5 s interval between runs.
  Future<GpuLoadReading> read(String serial) {
    final active = _inFlight;
    if (active != null) return active;
    final lastAt = _lastRunAt;
    final last = _lastResult;
    if (last != null &&
        lastAt != null &&
        DateTime.now().difference(lastAt) < minInterval) {
      return Future.value(last);
    }
    final future = _runGuarded(serial);
    _inFlight = future;
    return future.whenComplete(() {
      if (identical(_inFlight, future)) _inFlight = null;
    });
  }

  Future<GpuLoadReading> _runGuarded(String serial) async {
    try {
      final result = await _runChain(serial);
      _lastResult = result;
      _lastRunAt = DateTime.now();
      _log('GPU-LOAD result ${result.toString()}');
      return result;
    } on Object catch (e) {
      final fallback = GpuLoadReading(
        kind: GpuLoadKind.unavailable,
        value: null,
        source: 'error',
        reason: 'ошибка провайдера GPU: ${_short(e.toString(), 120)}',
        timestamp: DateTime.now(),
      );
      _lastResult = fallback;
      _lastRunAt = DateTime.now();
      _log('GPU-LOAD unexpected error: $e');
      return fallback;
    }
  }

  Future<GpuLoadReading> _runChain(String serial) async {
    final now = DateTime.now();
    final adb = await _adb.resolve();
    if (adb == null) {
      return GpuLoadReading(
        kind: GpuLoadKind.unavailable,
        value: null,
        source: 'none',
        reason: 'adb не найден',
        timestamp: now,
      );
    }

    // Step 2: GPU identity classification.
    final vendor = await _classifyOnDevice(adb, serial);

    // Source 1: Adreno sysfs (isolated).
    final adreno = await _tryStep(
      'adreno-sysfs',
      () => _tryAdrenoSysfs(adb, serial),
    );
    if (adreno.reading != null) return adreno.reading!;

    // Source 2: Mali sysfs via path masks (isolated).
    final mali = await _tryStep('mali-sysfs', () => _tryMaliSysfs(adb, serial));
    if (mali.reading != null) return mali.reading!;

    // Additional root-assisted sysfs source — ONLY if `su` exists and yields
    // uid=0 without modifying permissions; never required.
    if (_enableRootFallback) {
      final rootSysfs = await _tryStep(
        'root-sysfs',
        () => _tryRootSysfs(adb, serial, vendor),
      );
      if (rootSysfs.reading != null) return rootSysfs.reading!;
    }

    // Source 3: Perfetto short trace (power/gpu_frequency + gpu.counters).
    String perfettoReason = 'perfetto выключен';
    if (_enablePerfetto) {
      final perfetto = await _tryStep(
        'perfetto',
        () => _tryPerfetto(adb, serial, now),
      );
      if (perfetto.reading != null) return perfetto.reading!;
      perfettoReason = perfetto.failReason;
    }

    // Source 4: dumpsys gfxinfo of the foreground app (secondary frame stats).
    final gfx = await _tryStep('gfxinfo', () => _tryGfxInfo(adb, serial, now));
    if (gfx.reading != null) {
      // Note which earlier sources failed in `reason`? Keep frame caveat as
      // reason and log full chain diagnostics for support export.
      _log(
        'GPU-LOAD chain fell back to gfxinfo (adreno=${adreno.failReason}; '
        'mali=${mali.failReason}; perfetto=$perfettoReason)',
      );
      return gfx.reading!;
    }

    // Source 5: honest unavailable with concrete reasons.
    final reason =
        'sysfs: ${_short(mali.failReason, 40)}; perfetto: ${_short(perfettoReason, 60)}';
    return GpuLoadReading(
      kind: GpuLoadKind.unavailable,
      value: null,
      source: 'unavailable',
      reason: reason,
      timestamp: now,
    );
  }

  Future<GpuSourceAttempt> _tryStep(
    String name,
    Future<GpuSourceAttempt> Function() body,
  ) async {
    try {
      return await body();
    } on TimeoutException {
      _log('GPU-LOAD step $name timeout');
      return const GpuSourceAttempt(failReason: 'таймаут');
    } on Object catch (e) {
      _log('GPU-LOAD step $name error: $e');
      return GpuSourceAttempt(failReason: _short(e.toString(), 80));
    }
  }

  // ── Step 2: GPU identity ────────────────────────────────────────────────

  static GpuVendor classifyGpu({
    required String gles,
    required String hardware,
    required String platform,
  }) {
    final all = '$gles ${hardware.toLowerCase()} ${platform.toLowerCase()}';
    final lower = all.toLowerCase();
    if (gles.toLowerCase().contains('adreno') || lower.contains('adreno')) {
      return GpuVendor.adreno;
    }
    if (lower.contains('mali') || lower.contains('immortalis')) {
      return GpuVendor.mali;
    }
    if (lower.contains('qcom') ||
        platform.toLowerCase().startsWith('sm') ||
        platform.toLowerCase().startsWith('sdm')) {
      return GpuVendor.adreno;
    }
    if (platform.toLowerCase().startsWith('mt') ||
        lower.contains('exynos') ||
        lower.contains('tensor')) {
      return GpuVendor.mali;
    }
    return GpuVendor.unknown;
  }

  Future<GpuVendor> _classifyOnDevice(String adb, String serial) async {
    final out = await _shell(
      adb,
      serial,
      "dumpsys SurfaceFlinger 2>/dev/null | grep -m1 'GLES:'; echo ===HW===; getprop ro.hardware; echo ===PLAT===; getprop ro.board.platform",
      timeout: const Duration(seconds: 5),
    );
    final text = out ?? '';
    final glesEnd = text.indexOf('===HW===');
    final platStart = text.indexOf('===PLAT===');
    final hwEnd = platStart > 0 ? platStart : text.length;
    final gles = glesEnd > 0 ? text.substring(0, glesEnd).trim() : text.trim();
    final hardware = glesEnd >= 0 && hwEnd > glesEnd
        ? text.substring(glesEnd + 9, hwEnd).trim()
        : '';
    final platform = platStart >= 0
        ? text.substring(platStart + 10).trim()
        : '';
    return classifyGpu(gles: gles, hardware: hardware, platform: platform);
  }

  // ── Source 1: Adreno sysfs ──────────────────────────────────────────────

  Future<GpuSourceAttempt> _tryAdrenoSysfs(String adb, String serial) async {
    const cmd =
        r'p=/sys/class/kgsl/kgsl-3d0; '
        r'if [ ! -d "$p" ]; then echo "MISSING_NODE"; else '
        r'for n in gpubusy gpuclk max_gpuclk; do '
        r'if [ -r "$p/$n" ]; then echo "$n=$(cat $p/$n 2>&1)"; else echo "$n=EACCES"; fi; '
        r'done; fi';
    final out = await _shell(adb, serial, cmd);
    if (out == null) {
      return const GpuSourceAttempt(failReason: 'sysfs ошибка чтения');
    }
    if (out.contains('MISSING_NODE')) {
      return const GpuSourceAttempt(failReason: 'нет узла kgsl');
    }
    final kv = _parseKeyValues(out);
    if (kv['gpubusy'] == 'EACCES') {
      return const GpuSourceAttempt(failReason: 'Permission denied (gpubusy)');
    }
    final pct = parseGpubusy(kv['gpubusy']);
    if (pct != null) {
      final mhz = parseGpuClockMhz(kv['gpuclk']);
      return GpuSourceAttempt(
        reading: GpuLoadReading(
          kind: GpuLoadKind.utilization,
          value: pct,
          source:
              'sysfs:adreno:gpubusy${mhz != null ? ' (${mhz.round()} МГц)' : ''}',
          timestamp: DateTime.now(),
          extra: mhz != null ? {'clockMhz': mhz} : const {},
        ),
        failReason: '',
      );
    }
    return const GpuSourceAttempt(failReason: 'gpubusy не читается');
  }

  static double? parseGpubusy(String? raw) {
    if (raw == null) return null;
    final nums = RegExp(r'-?\d+')
        .allMatches(raw)
        .map((m) => double.tryParse(m.group(0)!))
        .whereType<double>()
        .toList();
    if (nums.length < 2) return null;
    final busy = nums[0];
    final total = nums[1];
    if (total <= 0 || busy < 0) return null;
    return (busy / total * 100).clamp(0.0, 100.0).toDouble();
  }

  static double? parseGpuClockMhz(String? raw) {
    if (raw == null) return null;
    final v = double.tryParse(raw.trim().replaceAll(RegExp(r'[^0-9.]'), ''));
    if (v == null || v <= 0) return null;
    if (v > 100000000) return v / 1000000; // Hz
    if (v > 10000) return v / 1000; // kHz
    return v; // already MHz
  }

  // ── Source 2: Mali sysfs (mask search + readability check) ─────────────

  static const String _maliSysfsCommand =
      r'found=0; '
      r'for f in /sys/class/misc/mali0/device/utilization /sys/devices/platform/*mali*/utilization /sys/devices/platform/*mali*/gpu_busy_percentage /sys/class/devfreq/*mali*/load /sys/class/devfreq/*mali*/gpu_busy_percentage; do '
      r'if [ -e "$f" ]; then '
      r'if [ -r "$f" ]; then echo "OK|$f|$(cat $f 2>&1 | head -n 1)"; else echo "EACCES|$f|Permission denied"; fi; '
      r'fi; done';

  Future<GpuSourceAttempt> _tryMaliSysfs(String adb, String serial) async {
    final out = await _shell(
      adb,
      serial,
      _maliSysfsCommand,
      timeout: const Duration(seconds: 5),
    );
    return parseMaliUtilizationOutput(out);
  }

  /// Parses `OK|<path>|<val>` / `EACCES|<path>` lines from Mali mask probes.
  static GpuSourceAttempt parseMaliUtilizationOutput(String? stdout) {
    if (stdout == null) {
      return const GpuSourceAttempt(failReason: 'sysfs ошибка чтения');
    }
    var sawNode = false;
    var sawDenied = false;
    for (final rawLine in stdout.split('\n')) {
      final line = rawLine.trim();
      if (line.startsWith('OK|')) {
        sawNode = true;
        final parts = line.split('|');
        final valuePart = parts.length >= 3 ? parts.sublist(2).join('|') : '';
        if (valuePart.contains('Permission denied')) {
          sawDenied = true;
          continue;
        }
        final pct = parseMaliUtilizationValue(valuePart);
        if (pct != null) {
          return GpuSourceAttempt(
            reading: GpuLoadReading(
              kind: GpuLoadKind.utilization,
              value: pct,
              source: 'sysfs:mali:${parts[1]}',
              timestamp: DateTime.now(),
            ),
            failReason: '',
          );
        }
      } else if (line.startsWith('EACCES|')) {
        sawNode = true;
        sawDenied = true;
      }
    }
    if (sawDenied) {
      return const GpuSourceAttempt(
        failReason: 'Permission denied (mali sysfs)',
      );
    }
    return GpuSourceAttempt(
      failReason: sawNode
          ? 'utilization не парсится'
          : 'нет узла mali utilization',
    );
  }

  static double? parseMaliUtilizationValue(String raw) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty || trimmed.contains('Permission denied')) return null;
    if (RegExp(r'^\d+(?:\.\d+)?%$').hasMatch(trimmed)) {
      final v = double.tryParse(trimmed.replaceAll('%', ''));
      return v != null && v >= 0 && v <= 100 ? v : null;
    }
    final nums = RegExp(r'\d+(?:\.\d+)?')
        .allMatches(trimmed)
        .map((m) => double.tryParse(m.group(0)!))
        .whereType<double>()
        .toList();
    if (nums.isEmpty) return null;
    if (nums.length >= 2) {
      final a = nums[0], b = nums[1];
      if (b > 0 && a <= b && (trimmed.contains(' ') || trimmed.contains('/'))) {
        return (a / b * 100).clamp(0.0, 100.0).toDouble();
      }
    }
    final v = nums.first;
    return v >= 0 && v <= 100 ? v.clamp(0.0, 100.0).toDouble() : null;
  }

  // ── Root additional source (never required, never chmod) ───────────────

  Future<GpuSourceAttempt> _tryRootSysfs(
    String adb,
    String serial,
    GpuVendor vendor,
  ) async {
    final suPath = await _shell(
      adb,
      serial,
      'command -v su || true',
      timeout: const Duration(seconds: 3),
    );
    if (suPath == null || suPath.trim().isEmpty) {
      return const GpuSourceAttempt(failReason: 'su недоступен');
    }
    final uidOut = await _shell(
      adb,
      serial,
      'su -c id 2>/dev/null || true',
      timeout: const Duration(seconds: 4),
    );
    final idStr = uidOut ?? '';
    if (!RegExp(r'uid=0\b').hasMatch(idStr) && idStr.trim() != '0') {
      return const GpuSourceAttempt(failReason: 'root не подтверждён');
    }
    if (vendor != GpuVendor.mali) {
      final adreno = await _shell(
        adb,
        serial,
        "su -c 'cat /sys/class/kgsl/kgsl-3d0/gpubusy' 2>/dev/null || true",
        timeout: const Duration(seconds: 4),
      );
      final pct = parseGpubusy(adreno);
      if (pct != null) {
        return GpuSourceAttempt(
          reading: GpuLoadReading(
            kind: GpuLoadKind.utilization,
            value: pct,
            source: 'root:sysfs:adreno:gpubusy',
            timestamp: DateTime.now(),
          ),
          failReason: '',
        );
      }
    }
    final maliOut = await _shell(
      adb,
      serial,
      "su -c '$_maliSysfsCommand' 2>/dev/null || true",
      timeout: const Duration(seconds: 5),
    );
    final parsed = parseMaliUtilizationOutput(maliOut);
    if (parsed.reading != null) {
      final r = parsed.reading!;
      return GpuSourceAttempt(
        reading: r.copyWith(source: 'root:${r.source}'),
        failReason: '',
      );
    }
    return const GpuSourceAttempt(failReason: 'root sysfs пуст');
  }

  // ── Source 3: Perfetto short trace (1–2 s) ──────────────────────────────

  static String buildPerfettoConfig({
    String gpuCountersDataSource = 'gpu.counters',
    int durationMs = 1800,
  }) =>
      '''buffers { size_kb: 4096 }
data_sources {
  config {
    name: "linux.ftrace"
    target_buffer: 0
    ftrace_config {
      ftrace_events: "power/gpu_frequency"
    }
  }
}
data_sources {
  config {
    name: "$gpuCountersDataSource"
    target_buffer: 0
  }
}
duration_ms: $durationMs
''';

  Future<GpuSourceAttempt> _tryPerfetto(
    String adb,
    String serial,
    DateTime now,
  ) async {
    // Path in Perfetto's own trace directory — never /sys, never user data.
    final remote =
        '/data/misc/perfetto-traces/diag_gpu_${now.microsecondsSinceEpoch}.trace';
    final localFile =
        '$_localTempDir${Platform.pathSeparator}diag_gpu_${now.microsecondsSinceEpoch}.trace';
    try {
      final config = buildPerfettoConfig();
      ProcessResultInfo? runResult;
      if (_perfettoStarter != null) {
        runResult = await _perfettoStarter(adb, remote, config);
      } else {
        runResult = await _defaultPerfettoStarter(
          adb,
          serial,
          remote,
          config,
          const Duration(seconds: 18),
        );
      }
      if (runResult == null || runResult.exitCode != 0) {
        // Fallback to simple CLI flags with power/gpu_frequency only.
        final simple = await _shell(
          adb,
          serial,
          'perfetto -t 1s -b 8mb -o $remote power/gpu_frequency',
          timeout: const Duration(seconds: 15),
        );
        if (simple == null) {
          final stderr = runResult?.stderr ?? '';
          return GpuSourceAttempt(
            failReason: stderr.toLowerCase().contains('permission denied')
                ? 'perfetto: Permission denied'
                : 'perfetto не запустился',
          );
        }
      }

      // Pull binary trace via file protocol (`adb pull` is binary-safe on Windows,
      // unlike `exec-out` stdout which can mangle `\n` into `\r\n`).
      final pull = await _traceRunner.runDetailed(adb, [
        'pull',
        remote,
        localFile,
      ]);
      if (pull == null || pull.exitCode != 0) {
        return const GpuSourceAttempt(
          failReason: 'perfetto: трейс не загружен',
        );
      }
      final file = File(localFile);
      if (!file.existsSync()) {
        return const GpuSourceAttempt(failReason: 'perfetto: нет файла трейса');
      }
      final bytes = await file.readAsBytes();
      final parsed = PerfettoGpuParser.parseTraceBytes(bytes);

      // If gpu.counters actually produced load/utilization counters, use them
      // as utilization. Frequency counters (values in Hz/kHz) never become %.
      final loadCounters = _utilizationCounters(parsed);
      if (loadCounters.isNotEmpty) {
        final last = loadCounters.last;
        return GpuSourceAttempt(
          reading: GpuLoadReading(
            kind: GpuLoadKind.utilization,
            value: last.clamp(0.0, 100.0).toDouble(),
            source: 'perfetto:gpu.counters',
            timestamp: DateTime.now(),
          ),
          failReason: '',
        );
      }
      if (parsed.frequenciesKhz.isNotEmpty) {
        final lastRaw = parsed.frequenciesKhz.last;
        final mhz = lastRaw > 10000000 ? lastRaw / 1000000 : lastRaw / 1000;
        if (mhz > 0 && mhz < 20000) {
          return GpuSourceAttempt(
            reading: GpuLoadReading(
              kind: GpuLoadKind.frequency,
              value: mhz.roundToDouble(),
              source: 'perfetto:power/gpu_frequency',
              reason: 'нагрузка недоступна',
              timestamp: DateTime.now(),
              extra: {'samples': parsed.frequenciesKhz.length},
            ),
            failReason: '',
          );
        }
      }
      return const GpuSourceAttempt(
        failReason: 'нет события power/gpu_frequency',
      );
    } on TimeoutException {
      return const GpuSourceAttempt(failReason: 'perfetto таймаут');
    } on Object catch (e) {
      return GpuSourceAttempt(
        failReason: 'perfetto: ${_short(e.toString(), 60)}',
      );
    } finally {
      // Always remove device trace and local temp trace (spec Step 6).
      await _shell(
        adb,
        serial,
        'rm -f $remote',
        timeout: const Duration(seconds: 5),
      );
      try {
        final f = File(localFile);
        if (f.existsSync()) f.deleteSync();
      } on Object {
        // best-effort local cleanup
      }
    }
  }

  List<double> _utilizationCounters(PerfettoTraceGpuData parsed) {
    if (parsed.counters.isEmpty) return const [];
    final namesLower = parsed.counterNames.map((e) => e.toLowerCase());
    final hasUtilName = namesLower.any(
      (n) => n.contains('util') || n.contains('gpu_busy') || n.contains('load'),
    );
    if (!hasUtilName) return const [];
    return [
      for (final v in parsed.counters)
        if (v >= 0 && v <= 100) v,
    ];
  }

  Future<ProcessResultInfo?> _defaultPerfettoStarter(
    String adb,
    String serial,
    String remote,
    String config,
    Duration timeout,
  ) async {
    final env = buildAdbChildEnvironment(
      const ['perfetto'],
      const {},
      Platform.environment,
      isMacOS: Platform.isMacOS,
    );
    Process? proc;
    try {
      proc = await Process.start(
        adb,
        ['-s', serial, 'shell', 'perfetto', '--txt', '-c', '-', '-o', remote],
        environment: env,
        includeParentEnvironment: false,
      );
      final errFuture = proc.stderr
          .transform(utf8.decoder)
          .join()
          .catchError((_) => '');
      proc.stdout.drain().ignore();
      proc.stdin.write(config);
      await proc.stdin.close();
      final code = await proc.exitCode.timeout(timeout);
      final err = await errFuture;
      return ProcessResultInfo(stdout: '', stderr: err, exitCode: code);
    } on TimeoutException {
      proc?.kill(ProcessSignal.sigkill);
      // Kill ONLY shell-user perfetto processes (never system profiling).
      await _shell(
        adb,
        serial,
        r'''ps -A -o PID,USER,ARGS | awk '$2=="shell" && $3=="perfetto" {print $1}' | xargs -r kill -9''',
        timeout: const Duration(seconds: 5),
      );
      return const ProcessResultInfo(
        stdout: '',
        stderr: 'timeout',
        exitCode: -1,
      );
    } on Object catch (e) {
      proc?.kill(ProcessSignal.sigkill);
      return ProcessResultInfo(stdout: '', stderr: e.toString(), exitCode: -1);
    }
  }

  // ── Source 4: dumpsys gfxinfo (frame stats, NOT GPU load) ───────────────

  Future<GpuSourceAttempt> _tryGfxInfo(
    String adb,
    String serial,
    DateTime now,
  ) async {
    final focus = await _shell(
      adb,
      serial,
      "dumpsys window 2>/dev/null | grep -m1 mCurrentFocus; echo ===; dumpsys activity activities 2>/dev/null | grep -m1 -E 'topResumedActivity|mResumedActivity'; true",
      timeout: const Duration(seconds: 5),
    );
    String? pkg;
    if (focus != null) {
      for (final match in RegExp(
        r'([A-Za-z][A-Za-z0-9_.]*)/[A-Za-z0-9_.$]+',
      ).allMatches(focus)) {
        final candidate = match.group(1);
        if (candidate != null &&
            !candidate.startsWith('com.android.systemui')) {
          pkg = candidate;
          break;
        }
      }
    }
    if (pkg == null) {
      return const GpuSourceAttempt(
        failReason: 'активное приложение не определено',
      );
    }
    final gfx = await _shell(
      adb,
      serial,
      'dumpsys gfxinfo $pkg',
      timeout: const Duration(seconds: 6),
    );
    final reading = parseGfxInfo(gfx, pkg, now);
    if (reading == null) {
      return const GpuSourceAttempt(failReason: 'gfxinfo пуст');
    }
    return GpuSourceAttempt(reading: reading, failReason: '');
  }

  static GpuLoadReading? parseGfxInfo(
    String? stdout,
    String packageName,
    DateTime timestamp,
  ) {
    if (stdout == null || stdout.isEmpty) return null;
    final totalMatch = RegExp(r'Total frames rendered:\s*(\d+)')
        .firstMatch(stdout);
    final jankyMatch = RegExp(r'Janky frames:\s*(\d+)\s*\(([\d.]+)%\)')
        .firstMatch(stdout);
    if (totalMatch == null && jankyMatch == null) return null;
    final p50 = RegExp(r'(?<!gpu )50th percentile:\s*([\d.]+)ms')
        .firstMatch(stdout);
    final p90 = RegExp(r'(?<!gpu )90th percentile:\s*([\d.]+)ms')
        .firstMatch(stdout);
    final gpuP50 = RegExp(r'50th gpu percentile:\s*([\d.]+)ms')
        .firstMatch(stdout);
    final missed = RegExp(r'Number Missed Vsync:\s*(\d+)').firstMatch(stdout);
    final jankyPct = jankyMatch != null
        ? double.tryParse(jankyMatch.group(2)!)
        : null;
    final extra = <String, num>{
      if (p50 != null) 'p50Ms': num.parse(p50.group(1)!),
      if (p90 != null) 'p90Ms': num.parse(p90.group(1)!),
      if (gpuP50 != null) 'gpuP50Ms': num.parse(gpuP50.group(1)!),
      if (missed != null) 'missedVsync': int.parse(missed.group(1)!),
    };
    return GpuLoadReading(
      kind: GpuLoadKind.frameStats,
      value:
          jankyPct ?? (p50 != null ? num.parse(p50.group(1)!).toDouble() : 0),
      source: 'gfxinfo:$packageName',
      reason: 'кадры приложения, не общая загрузка GPU',
      timestamp: timestamp,
      extra: extra,
    );
  }

  // ── Shell plumbing ──────────────────────────────────────────────────────

  Future<String?> _shell(
    String adb,
    String serial,
    String command, {
    Duration? timeout,
  }) async {
    final sr = _shellRunner;
    if (sr != null) {
      final res = await sr([
        '-s',
        serial,
        'shell',
        command,
      ], timeout ?? const Duration(seconds: 5));
      return res != null && res.exitCode == 0 ? res.stdout : null;
    }
    return _runner.run(adb, ['-s', serial, 'shell', command]);
  }

  static Map<String, String> _parseKeyValues(String text) {
    final out = <String, String>{};
    for (final line in text.split('\n')) {
      final eq = line.indexOf('=');
      if (eq <= 0) continue;
      out[line.substring(0, eq).trim()] = line.substring(eq + 1).trim();
    }
    return out;
  }

  static String _short(String s, int max) {
    final clean = s.replaceAll(RegExp(r'\s+'), ' ').trim();
    return clean.length <= max ? clean : '${clean.substring(0, max)}…';
  }
}
