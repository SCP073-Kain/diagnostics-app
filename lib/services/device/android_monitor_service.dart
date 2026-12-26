import '../../models/device.dart';
import 'adb_binary.dart';
import 'android_provider.dart';
import 'process_runner.dart';

/// One temperature sensor reading from `dumpsys thermalservice` or sysfs zones.
class DeviceTemperatureSensor {
  const DeviceTemperatureSensor({
    required this.name,
    required this.celsius,
    this.type = -1,
    this.status = 0,
  });

  final String name;
  final double celsius;
  final int type;
  final int status;
}

/// One running process from `top -b -n 1`.
class TopProcessInfo {
  const TopProcessInfo({
    required this.pid,
    required this.name,
    required this.user,
    required this.cpuPercent,
    this.memPercent,
    this.resText,
  });

  final int pid;
  final String name;
  final String user;
  final double cpuPercent;
  final double? memPercent;
  final String? resText;
}

/// One live telemetry snapshot for a connected Android device (CPU total and
/// per-core load from `/proc/stat`, frequencies, RAM and battery).
class AndroidMonitorSample {
  const AndroidMonitorSample({
    required this.capturedAt,
    this.cpuPercent,
    this.perCorePercent = const [],
    this.freqMinMhz,
    this.freqMaxMhz,
    this.ramUsedKb,
    this.ramTotalKb,
    this.batteryLevel,
    this.batteryCharging,
    this.batteryChargeStatus,
    this.batteryTempC,
    this.batteryVoltageMv,
    this.gpuPercent,
    this.gpuClockMhz,
    this.gpuDetail,
    this.sensors = const [],
    this.processes = const [],
  });

  final DateTime capturedAt;

  /// 0…100 total busy CPU share over the probe interval, or null if `/proc/stat`
  /// could not be parsed.
  final double? cpuPercent;

  /// Per-core 0…100 load in ascending cpu index order (`cpu0`, `cpu1`, …).
  final List<double> perCorePercent;
  final int? freqMinMhz;
  final int? freqMaxMhz;
  final int? ramUsedKb;
  final int? ramTotalKb;
  final int? batteryLevel;
  final bool? batteryCharging;
  final String? batteryChargeStatus;
  final double? batteryTempC;
  final int? batteryVoltageMv;
  final double? gpuPercent;
  final int? gpuClockMhz;
  final String? gpuDetail;
  final List<DeviceTemperatureSensor> sensors;
  final List<TopProcessInfo> processes;

  double? get ramFraction {
    final total = ramTotalKb;
    final used = ramUsedKb;
    if (total == null || total <= 0 || used == null) return null;
    return (used / total).clamp(0.0, 1.0).toDouble();
  }
}

/// Live monitor reader: one `adb shell` roundtrip per tick (two `/proc/stat`
/// snapshots 300 ms apart inside the device shell, cpufreq values, meminfo and
/// `dumpsys battery`). Never throws — parse failures degrade to null fields.
class AndroidMonitorService {
  AndroidMonitorService({ProcessRunner? runner, AdbBinaryResolver? adb})
    : _runner =
          runner ??
          ProcessRunner(
            timeout: const Duration(seconds: 8),
            environment: AdbBinaryResolver.platformServerEnvironment,
          ),
      _adb = adb ?? AdbBinaryResolver();

  final ProcessRunner _runner;
  final AdbBinaryResolver _adb;

  static const String probeCommand =
      'cat /proc/stat; echo ===STAT2===; sleep 0.3; cat /proc/stat; '
      r'echo ===FREQ===; for f in /sys/devices/system/cpu/cpu[0-9]*/cpufreq/scaling_cur_freq; do cat $f 2>/dev/null; done; '
      r'echo ===MAX===; for f in /sys/devices/system/cpu/cpu[0-9]*/cpufreq/cpuinfo_max_freq; do cat $f 2>/dev/null; done; '
      r'echo ===GPU===; '
      r'if [ -d /sys/class/kgsl/kgsl-3d0 ]; then echo "kgsl_present=1"; echo "gpubusy=$(cat /sys/class/kgsl/kgsl-3d0/gpubusy 2>/dev/null)"; echo "gpuclk=$(cat /sys/class/kgsl/kgsl-3d0/gpuclk 2>/dev/null)"; fi; '
      r'for d in /sys/class/devfreq/*mali* /sys/devices/platform/*mali*/devfreq/*; do [ -e "$d" ] || continue; echo "devfreq_node=$d"; [ -r "$d/load" ] && echo "load=$(cat $d/load 2>/dev/null)"; [ -r "$d/gpu_busy_percentage" ] && echo "gpu_busy_percentage=$(cat $d/gpu_busy_percentage 2>/dev/null)"; done; '
      r'for f in /sys/devices/platform/*/gpu_busy_percentage /sys/kernel/gpu/gpu_busy; do [ -r "$f" ] && echo "gpu_busy=$(cat $f 2>/dev/null)"; done; '
      'echo ===MEM===; grep -E "^(MemTotal|MemAvailable):" /proc/meminfo; '
      'echo ===BAT===; dumpsys battery; '
      'echo ===THERMAL===; dumpsys thermalservice 2>/dev/null; '
      r'echo ===THERMAL_ZONE===; for z in /sys/class/thermal/thermal_zone*; do [ -r "$z/type" ] || continue; echo "$(cat $z/type 2>/dev/null)=$(cat $z/temp 2>/dev/null)"; done; '
      'echo ===TOP===; top -b -n 1';

  Future<AndroidMonitorSample?> sample(DeviceIdentity device) async {
    if (device.platform != DetectedPlatform.android) return null;
    if (device.issue != null ||
        (device.state != null && device.state != 'device')) {
      return null;
    }
    final adb = await _adb.resolve();
    if (adb == null) return null;
    final record = await _runner.runRecorded(adb, [
      '-s',
      device.id,
      'shell',
      probeCommand,
    ]);
    if (record.outcome != ProcessOutcome.ok) return null;
    return AndroidMonitorParsers.parseProbeOutput(
      record.stdout,
      capturedAt: DateTime.now(),
    );
  }

  /// Test entry point parsing a raw probe stdout without invoking adb.
  static AndroidMonitorSample parseSample(String? stdout, {DateTime? at}) =>
      AndroidMonitorParsers.parseProbeOutput(
        stdout,
        capturedAt: at ?? DateTime(2026),
      );
}

abstract final class AndroidMonitorParsers {
  static const Map<String, String> _markers = {
    '===STAT2===': 'stat2',
    '===FREQ===': 'freq',
    '===MAX===': 'max',
    '===MEM===': 'mem',
    '===BAT===': 'bat',
    '===GPU===': 'gpu',
    '===THERMAL===': 'thermal',
    '===THERMAL_ZONE===': 'thermalZone',
    '===TOP===': 'top',
  };

  static Map<String, String> splitSections(String? stdout) {
    final sections = <String, String>{};
    var current = 'stat1';
    final buffer = StringBuffer();
    if (stdout == null) return sections;
    for (final rawLine in stdout.split('\n')) {
      final trimmed = rawLine.trim();
      final mapped = _markers[trimmed];
      if (mapped != null) {
        sections[current] = buffer.toString();
        buffer.clear();
        current = mapped;
      } else {
        buffer.writeln(rawLine);
      }
    }
    sections[current] = buffer.toString();
    return sections;
  }

  /// Parses `cpu`, `cpu0`… lines from `/proc/stat`. `intr`/`ctxt`/garbage lines
  /// are ignored; malformed numbers never throw.
  static Map<String, List<int>> parseProcStat(String? text) {
    final out = <String, List<int>>{};
    if (text == null) return out;
    final labelRe = RegExp(r'^cpu\d+$');
    for (final rawLine in text.split('\n')) {
      final line = rawLine.trim();
      if (!line.startsWith('cpu')) continue;
      final parts = line.split(RegExp(r'\s+'));
      final label = parts.first;
      if (label != 'cpu' && !labelRe.hasMatch(label)) continue;
      final nums = <int>[];
      for (final part in parts.skip(1)) {
        final value = int.tryParse(part);
        if (value != null) nums.add(value);
      }
      if (nums.length >= 4) out[label] = nums;
    }
    return out;
  }

  /// Computes busy percentage (0…100) from cumulative `/proc/stat` jiffies.
  /// Busy = total(first 8 fields) − (idle + iowait). Non-monotonic counters or
  /// missing keys return null rather than a bogus spike.
  static double? cpuBusyPercent(List<int>? a, List<int>? b) {
    if (a == null || b == null) return null;
    final len = a.length < b.length ? a.length : b.length;
    final n = len < 8 ? len : 8;
    if (n < 4) return null;
    var totalDelta = 0;
    for (var i = 0; i < n; i++) {
      totalDelta += b[i] - a[i];
    }
    final idleDelta =
        (b[3] - a[3]) + (b.length > 4 && a.length > 4 ? b[4] - a[4] : 0);
    if (totalDelta <= 0) return null;
    final busy = totalDelta - idleDelta;
    return (busy / totalDelta * 100).clamp(0.0, 100.0).toDouble();
  }

  static List<double>? perCoreBusyPercents(
    Map<String, List<int>> first,
    Map<String, List<int>> second,
  ) {
    final indices = <int>[];
    for (final key in first.keys) {
      final m = RegExp(r'^cpu(\d+)$').firstMatch(key);
      if (m != null && second.containsKey(key)) {
        indices.add(int.parse(m.group(1)!));
      }
    }
    if (indices.isEmpty) return null;
    indices.sort();
    final result = <double>[];
    for (final index in indices) {
      final pct = cpuBusyPercent(first['cpu$index'], second['cpu$index']);
      if (pct == null) return null;
      result.add(pct);
    }
    return result;
  }

  /// Parses integer list lines (kHz or Hz cpufreq) into MHz values.
  static List<int> parseFreqsMhz(String? text) {
    final out = <int>[];
    if (text == null) return out;
    for (final line in text.split('\n')) {
      final v = int.tryParse(line.trim());
      if (v == null || v <= 0) continue;
      // Above 10,000,000 the kernel is reporting Hz rather than kHz.
      final mhz = v > 10000000 ? (v / 1000000).round() : (v / 1000).round();
      if (mhz > 0) out.add(mhz);
    }
    return out;
  }

  static int? parseBatteryVoltageMv(String? text) {
    if (text == null) return null;
    final match = RegExp(
      r'^\s*voltage:\s*(\d+)',
      multiLine: true,
    ).firstMatch(text);
    return match == null ? null : int.tryParse(match.group(1)!);
  }

  static AndroidMonitorSample parseProbeOutput(
    String? stdout, {
    required DateTime capturedAt,
  }) {
    final sections = splitSections(stdout);
    final firstStat = parseProcStat(sections['stat1']);
    final secondStat = parseProcStat(sections['stat2']);
    final totalCpu = firstStat['cpu'] != null && secondStat['cpu'] != null
        ? cpuBusyPercent(firstStat['cpu'], secondStat['cpu'])
        : null;
    final perCore = perCoreBusyPercents(firstStat, secondStat) ?? const [];

    final curFreqs = parseFreqsMhz(sections['freq']);
    final maxFreqs = parseFreqsMhz(sections['max']);
    int? freqMin;
    int? freqMax;
    if (curFreqs.isNotEmpty) {
      freqMin = curFreqs.reduce((a, b) => a < b ? a : b);
    }
    if (maxFreqs.isNotEmpty) {
      freqMax = maxFreqs.reduce((a, b) => a > b ? a : b);
    } else if (curFreqs.isNotEmpty) {
      freqMax = curFreqs.reduce((a, b) => a > b ? a : b);
    }

    final mem = AndroidParsers.parseMeminfo(sections['mem']);
    final ramUsed = mem.totalKb != null && mem.availableKb != null
        ? (mem.totalKb! - mem.availableKb!).clamp(0, mem.totalKb!).toInt()
        : null;

    final bat = AndroidParsers.parseBattery(sections['bat']);
    final level = bat.level?.clamp(0, 100).toInt();

    // Thermal sensors: prefer live "Current temperatures from HAL" over
    // "Cached temperatures", then merge any extra sysfs zone readings.
    final sensors = mergeThermalSensors(
      parseThermalService(sections['thermal']),
      parseThermalZones(sections['thermalZone']),
    );
    final gpu = parseGpuSection(sections['gpu']);
    final processes = parseTopProcesses(sections['top']);

    return AndroidMonitorSample(
      capturedAt: capturedAt,
      cpuPercent: totalCpu,
      perCorePercent: perCore,
      freqMinMhz: freqMin,
      freqMaxMhz: freqMax,
      ramUsedKb: ramUsed,
      ramTotalKb: mem.totalKb,
      batteryLevel: level,
      batteryCharging: bat.charging,
      batteryChargeStatus: bat.status,
      batteryTempC: bat.temperatureC,
      batteryVoltageMv: parseBatteryVoltageMv(sections['bat']),
      gpuPercent: gpu.percent,
      gpuClockMhz: gpu.clockMhz,
      gpuDetail: gpu.detail,
      sensors: sensors,
      processes: processes,
    );
  }

  static final RegExp _tempEntryRe = RegExp(
    r'Temperature\{mValue=([-0-9.]+),\s*mType=(\d+),\s*mName=([^,}]+),\s*mStatus=(-?\d+)\}',
  );

  /// Parses `dumpsys thermalservice`: when both cached and live HAL blocks are
  /// present, live HAL readings win per sensor name.
  static List<DeviceTemperatureSensor> parseThermalService(String? text) {
    if (text == null || text.isEmpty) return const [];
    final priorityMap = <String, ({int prio, DeviceTemperatureSensor s})>{};
    var priority = 1;
    for (final rawLine in text.split('\n')) {
      final line = rawLine.trim();
      if (line.contains('Current temperatures from HAL')) {
        priority = 2;
      } else if (line.contains('Cached temperatures')) {
        priority = 1;
      }
      final m = _tempEntryRe.firstMatch(line);
      if (m == null) continue;
      final celsius = double.tryParse(m.group(1)!);
      if (celsius == null || celsius.isNaN || celsius < -50 || celsius > 200) {
        continue;
      }
      final name = m.group(3)!.trim();
      if (name.isEmpty) continue;
      final sensor = DeviceTemperatureSensor(
        name: name,
        celsius: celsius,
        type: int.tryParse(m.group(2)!) ?? -1,
        status: int.tryParse(m.group(4)!) ?? 0,
      );
      final existing = priorityMap[name];
      if (existing == null || priority >= existing.prio) {
        priorityMap[name] = (prio: priority, s: sensor);
      }
    }
    final list = [for (final e in priorityMap.values) e.s];
    list.sort(
      (a, b) => a.type != b.type
          ? a.type.compareTo(b.type)
          : a.name.compareTo(b.name),
    );
    return list;
  }

  /// Parses `type=temp` lines from thermal zones; millidegree values (>= 1000
  /// or <= -1000) are converted to °C. Malformed lines are skipped.
  static List<DeviceTemperatureSensor> parseThermalZones(String? text) {
    final out = <DeviceTemperatureSensor>[];
    if (text == null) return out;
    for (final rawLine in text.split('\n')) {
      final line = rawLine.trim();
      if (line.isEmpty) continue;
      final sep = line.contains('=')
          ? line.indexOf('=')
          : line.contains(':')
          ? line.indexOf(':')
          : -1;
      if (sep <= 0) continue;
      final name = line.substring(0, sep).trim();
      final rawVal = double.tryParse(line.substring(sep + 1).trim());
      if (name.isEmpty || rawVal == null || rawVal.isNaN) continue;
      final c = rawVal.abs() >= 1000 || rawVal.abs() <= -1000
          ? rawVal / 1000
          : rawVal;
      if (c < -50 || c > 200) continue;
      out.add(DeviceTemperatureSensor(name: name, celsius: c));
    }
    return out;
  }

  /// Merges HAL temperatures and extra zone sensors without duplicates.
  static List<DeviceTemperatureSensor> mergeThermalSensors(
    List<DeviceTemperatureSensor> primary,
    List<DeviceTemperatureSensor> extra,
  ) {
    final names = {for (final s in primary) s.name.toUpperCase()};
    final merged = [...primary];
    for (final e in extra) {
      if (names.add(e.name.toUpperCase())) merged.add(e);
    }
    return merged;
  }

  static double? _numFromText(String value) {
    final m = RegExp(r'-?\d+(?:\.\d+)?').firstMatch(value);
    return m == null ? null : double.tryParse(m.group(0)!);
  }

  static GpuMonitorInfo parseGpuSection(String? text) {
    if (text == null || text.trim().isEmpty) {
      return const GpuMonitorInfo(detail: 'no gpu node reported');
    }
    final kv = <String, String>{};
    var nodeSeen = false;
    for (final rawLine in text.split('\n')) {
      final line = rawLine.trim();
      final eq = line.indexOf('=');
      if (eq <= 0) continue;
      final key = line.substring(0, eq).trim();
      final val = line.substring(eq + 1).trim();
      kv[key] = val;
      if (key == 'kgsl_present' || key == 'devfreq_node') nodeSeen = true;
    }
    double? percent;
    final busy = kv['gpubusy'];
    if (busy != null) {
      final nums = RegExp(r'\d+')
          .allMatches(busy)
          .map((m) => double.tryParse(m.group(0)!) ?? 0)
          .toList();
      if (nums.length >= 2 && nums[1] > 0) {
        percent = (nums[0] / nums[1] * 100).clamp(0, 100).toDouble();
      } else if (nums.length == 1) {
        percent = nums.first.clamp(0, 100).toDouble();
      }
    }
    percent ??= _parsePercentLike(kv['gpu_busy_percentage']);
    percent ??= _parsePercentLike(kv['gpu_busy']);
    if (percent == null && kv['load'] != null) {
      final raw = _numFromText(kv['load']!);
      if (raw != null && raw <= 100) percent = raw;
    }
    int? clockMhz;
    if (kv['gpuclk'] != null) {
      final c = double.tryParse(
        kv['gpuclk']!.replaceAll(RegExp(r'[^0-9.]'), ''),
      );
      if (c != null && c > 0) {
        clockMhz = c > 10000000
            ? (c / 1000000).round()
            : c > 10000
            ? (c / 1000).round()
            : c.round();
      }
    }
    return GpuMonitorInfo(
      percent: percent,
      clockMhz: clockMhz,
      detail: percent != null
          ? null
          : nodeSeen
          ? 'GPU node present but load counters are not exposed'
          : 'no readable GPU load node',
    );
  }

  static double? _parsePercentLike(String? raw) {
    if (raw == null || raw.trim().isEmpty) return null;
    final v = _numFromText(raw);
    if (v == null) return null;
    return v.clamp(0, 100).toDouble();
  }

  /// Parses Android `top -b -n 1` output across toolbox layouts (`S[%CPU]`
  /// single-header or `S` + `%CPU` two-column header). Returns processes
  /// sorted by CPU share descending (up to 60 entries).
  static List<TopProcessInfo> parseTopProcesses(String? text) {
    if (text == null || text.isEmpty) return const [];
    final out = <TopProcessInfo>[];
    var inTable = false;
    for (final rawLine in text.split('\n')) {
      final line = rawLine.trim();
      if (!inTable) {
        if (line.startsWith('PID ') &&
            (line.contains('ARGS') ||
                line.contains('CMD') ||
                line.contains('COMMAND') ||
                line.contains('NAME'))) {
          inTable = true;
        }
        continue;
      }
      if (line.isEmpty) continue;
      final parts = line.split(RegExp(r'\s+'));
      final pid = int.tryParse(parts.first);
      if (pid == null) {
        // Another section or summary footer after the table.
        if (line.startsWith('Tasks:') || line.startsWith('  Mem:')) break;
        continue;
      }
      if (parts.length < 6) continue;
      var stateIdx = -1;
      for (var i = 3; i < parts.length - 2; i++) {
        final token = parts[i];
        if (RegExp(r'^[A-Z]$').hasMatch(token) &&
            double.tryParse(parts[i + 1]) != null) {
          stateIdx = i;
          break;
        }
      }
      if (stateIdx < 0) continue;
      final cpu = double.tryParse(parts[stateIdx + 1]) ?? 0.0;
      final mem = double.tryParse(parts[stateIdx + 2]);
      final res = stateIdx >= 2 ? parts[stateIdx - 2] : null;
      final args = stateIdx + 4 < parts.length
          ? parts.sublist(stateIdx + 4).join(' ').trim()
          : '';
      out.add(
        TopProcessInfo(
          pid: pid,
          name: args.isEmpty ? 'pid $pid' : args,
          user: parts.length > 1 ? parts[1] : '',
          cpuPercent: cpu.clamp(0.0, 800.0).toDouble(),
          memPercent: mem,
          resText: res,
        ),
      );
    }
    out.sort((a, b) {
      final c = b.cpuPercent.compareTo(a.cpuPercent);
      return c != 0 ? c : a.pid.compareTo(b.pid);
    });
    return out.length <= 60 ? out : out.sublist(0, 60);
  }
}

class GpuMonitorInfo {
  const GpuMonitorInfo({this.percent, this.clockMhz, this.detail});

  final double? percent;
  final int? clockMhz;
  final String? detail;
}
