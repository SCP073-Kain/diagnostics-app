import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:phone_intake_flutter/models/gpu_load.dart';
import 'package:phone_intake_flutter/services/device/adb_binary.dart';
import 'package:phone_intake_flutter/services/device/gpu_provider.dart';
import 'package:phone_intake_flutter/services/device/process_runner.dart';

/// Tiny protobuf wire encoder for test fixtures (mirrors official tags).
class Pb {
  static List<int> varint(int value) {
    final out = <int>[];
    var v = value;
    while (v >= 0x80) {
      out.add((v & 0x7f) | 0x80);
      v >>= 7;
    }
    out.add(v);
    return out;
  }

  static List<int> tag(int field, int wire) => varint((field << 3) | wire);

  static List<int> fieldVarint(int field, int value) => [
    ...tag(field, 0),
    ...varint(value),
  ];

  static List<int> fieldBytes(int field, List<int> bytes) => [
    ...tag(field, 2),
    ...varint(bytes.length),
    ...bytes,
  ];
}

List<int> buildSyntheticPerfettoTrace({
  required List<int> freqsKhz,
  List<int> counterValues = const [],
}) {
  final packets = <List<int>>[];
  if (freqsKhz.isNotEmpty) {
    final events = <int>[];
    var ts = 1000000000;
    for (final f in freqsKhz) {
      ts += 10000000;
      final gf = Pb.fieldVarint(2, f); // GpuFrequencyFtraceEvent.state = 2
      final ev = [
        ...Pb.fieldVarint(1, ts), // FtraceEvent.timestamp = 1
        ...Pb.fieldBytes(332, gf), // FtraceEvent.gpu_frequency = 332
      ];
      events.addAll(Pb.fieldBytes(2, ev)); // FtraceEventBundle.event = 2
    }
    final bundle = events; // ftrace_events bundle bytes
    final packet = Pb.fieldBytes(1, bundle); // TracePacket.ftrace_events = 1
    packets.add(Pb.fieldBytes(1, packet)); // Trace.packet = 1
  }
  if (counterValues.isNotEmpty) {
    final counters = <int>[];
    for (var i = 0; i < counterValues.length; i++) {
      final c = [
        ...Pb.fieldVarint(1, i + 1), // counter_id
        ...Pb.fieldVarint(2, counterValues[i]), // int_value
      ];
      counters.addAll(Pb.fieldBytes(2, c)); // GpuCounterEvent.counters = 2
    }
    final packet = Pb.fieldBytes(
      52,
      counters,
    ); // TracePacket.gpu_counter_event = 52
    packets.add(Pb.fieldBytes(1, packet));
  }
  return [for (final p in packets) ...p];
}

class _FakeTraceRunner implements ProcessRunner {
  _FakeTraceRunner(this.bytesOnPull, {this.failPull = false});

  final List<int>? bytesOnPull;
  final bool failPull;

  @override
  void Function(ProcessRunRecord record)? get observer => null;
  @override
  Map<String, String> get environment => const {};
  @override
  Duration get timeout => const Duration(seconds: 5);

  @override
  Future<String?> run(
    String executable,
    List<String> arguments, {
    void Function(Object error)? onError,
  }) async => null;

  @override
  Future<ProcessResultInfo?> runDetailed(
    String executable,
    List<String> arguments, {
    void Function(Object error)? onError,
  }) async {
    if (arguments.isNotEmpty && arguments.first == 'pull') {
      if (failPull || bytesOnPull == null) {
        return const ProcessResultInfo(
          stdout: '',
          stderr: 'pull failed',
          exitCode: 1,
        );
      }
      final dest = arguments.last;
      File(dest).writeAsBytesSync(bytesOnPull!);
      return const ProcessResultInfo(stdout: 'pulled', stderr: '', exitCode: 0);
    }
    return const ProcessResultInfo(stdout: '', stderr: '', exitCode: 0);
  }

  @override
  Future<ProcessRunRecord> runRecorded(
    String executable,
    List<String> arguments,
  ) async => ProcessRunRecord(
    executable: executable,
    arguments: arguments,
    outcome: ProcessOutcome.ok,
    durationMs: 1,
  );
}

void main() {
  group('GPU classification (Step 2)', () {
    test('classifies HONOR Mali-G610 on mt6858 as Mali', () {
      expect(
        AndroidGpuProvider.classifyGpu(
          gles: 'GLES: ARM, Mali-G610 MC2, OpenGL ES 3.2 v1.r54p1',
          hardware: 'mt6858',
          platform: 'mt6858',
        ),
        GpuVendor.mali,
      );
    });

    test('classifies Adreno / Snapdragon as Adreno and garbage as unknown', () {
      expect(
        AndroidGpuProvider.classifyGpu(
          gles: 'GLES: Qualcomm, Adreno (TM) 730, OpenGL ES 3.2',
          hardware: 'qcom',
          platform: 'sm8550',
        ),
        GpuVendor.adreno,
      );
      expect(
        AndroidGpuProvider.classifyGpu(
          gles: '',
          hardware: 'sm8550',
          platform: 'sm8550',
        ),
        GpuVendor.adreno,
      );
      expect(
        AndroidGpuProvider.classifyGpu(
          gles: 'VMware',
          hardware: 'unknown',
          platform: 'generic',
        ),
        GpuVendor.unknown,
      );
    });
  });

  group('Parsers: gpubusy, Mali utilization, Perfetto, gfxinfo', () {
    test('parseGpubusy first/total * 100 and rejects invalid/zero totals', () {
      expect(AndroidGpuProvider.parseGpubusy('200 1000'), 20);
      expect(AndroidGpuProvider.parseGpubusy('150 300\n'), 50);
      expect(AndroidGpuProvider.parseGpubusy('900 1000'), 90);
      expect(AndroidGpuProvider.parseGpubusy('10 0'), isNull);
      expect(AndroidGpuProvider.parseGpubusy(null), isNull);
      expect(AndroidGpuProvider.parseGpubusy('garbage'), isNull);
    });

    test('parseMaliUtilization accepts %, pair and plain integers', () {
      expect(AndroidGpuProvider.parseMaliUtilizationValue('42'), 42);
      expect(AndroidGpuProvider.parseMaliUtilizationValue('38.5%'), 38.5);
      expect(AndroidGpuProvider.parseMaliUtilizationValue('40 100'), 40);
      expect(
        AndroidGpuProvider.parseMaliUtilizationValue('Permission denied'),
        isNull,
      );
      expect(AndroidGpuProvider.parseMaliUtilizationValue('999'), isNull);
    });

    test(
      'parseMaliUtilizationOutput reports Permission denied vs missing node',
      () {
        final ok = AndroidGpuProvider.parseMaliUtilizationOutput(
          'OK|/sys/class/devfreq/mali/load|33',
        );
        expect(ok.reading?.kind, GpuLoadKind.utilization);
        expect(ok.reading?.value, 33);
        expect(ok.reading?.source, contains('/sys/class/devfreq/mali/load'));

        final denied = AndroidGpuProvider.parseMaliUtilizationOutput(
          'EACCES|/sys/devices/platform/19000000.mali/utilization|Permission denied',
        );
        expect(denied.reading, isNull);
        expect(denied.failReason, contains('Permission denied'));

        final missing = AndroidGpuProvider.parseMaliUtilizationOutput('');
        expect(missing.reading, isNull);
        expect(missing.failReason, contains('нет узла'));
      },
    );

    test('PerfettoGpuParser parses binary protobuf trace with exact tags', () {
      final trace = buildSyntheticPerfettoTrace(
        freqsKhz: [680000, 850000, 650000],
        counterValues: [42],
      );
      final parsed = PerfettoGpuParser.parseTraceBytes(trace);
      expect(parsed.frequenciesKhz, [680000, 850000, 650000]);
      expect(parsed.counters, contains(42));

      // Truncated/corrupted bytes never throw.
      expect(
        PerfettoGpuParser.parseTraceBytes([0x0a, 0xff, 0xff, 0x01, 0x12])
            .frequenciesKhz,
        isEmpty,
      );
      expect(
        PerfettoGpuParser.parseTraceBytes(const []).frequenciesKhz,
        isEmpty,
      );
    });

    test('PerfettoGpuParser parses text examples of Perfetto output', () {
      const sample = '''
power/gpu_frequency state=680000
gpu_frequency: freq=850000
gpu utilization value=42
noise line without gpu
''';
      final parsed = PerfettoGpuParser.parseTextOutput(sample);
      expect(parsed.frequenciesKhz, [680000, 850000]);
      expect(parsed.counters, [42]);
      expect(PerfettoGpuParser.parseTextOutput(null).frequenciesKhz, isEmpty);
      expect(PerfettoGpuParser.parseTextOutput('junk').frequenciesKhz, isEmpty);
    });

    test('parseGfxInfo extracts frame stats without calling it GPU load', () {
      const gfx = '''
Total frames rendered: 137140
Janky frames: 80290 (58.55%)
50th percentile: 16ms
90th percentile: 21ms
Number Missed Vsync: 392
''';
      final r = AndroidGpuProvider.parseGfxInfo(
        gfx,
        'org.example.app',
        DateTime(2026),
      );
      expect(r, isNotNull);
      expect(r!.kind, GpuLoadKind.frameStats);
      expect(r.value, closeTo(58.55, 0.001));
      expect(r.reason, contains('не общая загрузка GPU'));
      expect(r.extra['p50Ms'], 16);
      expect(r.source, contains('org.example.app'));
      expect(
        AndroidGpuProvider.parseGfxInfo('bad', 'x', DateTime(2026)),
        isNull,
      );
    });
  });

  group('Modular chain, isolation, cleanup and rate limits', () {
    late Directory tempDir;
    late String dummyAdb;
    setUp(() {
      tempDir = Directory.systemTemp.createTempSync('gpu_chain_test');
      dummyAdb = File('${tempDir.path}/adb.exe').path;
      File(dummyAdb).writeAsStringSync('');
    });
    tearDown(() {
      if (tempDir.existsSync()) tempDir.deleteSync(recursive: true);
    });

    AndroidGpuProvider buildProvider({
      required Map<String, String> shellAnswers,
      List<String>? callLog,
      List<int>? perfettoBytes,
      bool perfettoOk = true,
    }) {
      return AndroidGpuProvider(
        adb: AdbBinaryResolver(
          bundleCandidates: [dummyAdb],
          sdkRoot: null,
          home: null,
        ),
        enableRootFallback: false,
        localTempDir: tempDir.path,
        log: (_) {},
        shellRunner: (args, timeout) async {
          final cmd = args.length >= 4 ? args[3] : '';
          callLog?.add(cmd);
          for (final entry in shellAnswers.entries) {
            if (cmd.contains(entry.key)) {
              return ProcessResultInfo(
                stdout: entry.value,
                stderr: '',
                exitCode: 0,
              );
            }
          }
          // rm -f cleanup and su probes succeed silently.
          return const ProcessResultInfo(stdout: '', stderr: '', exitCode: 0);
        },
        traceRunner: _FakeTraceRunner(perfettoBytes, failPull: !perfettoOk),
        perfettoStarter: (adbPath, remote, cfg) async {
          callLog?.add('PERFETTO:$cfg');
          return ProcessResultInfo(
            stdout: '',
            stderr: perfettoOk ? '' : 'perfetto error Permission denied',
            exitCode: perfettoOk ? 0 : 1,
          );
        },
      );
    }

    test('Adreno sysfs wins first and skips Perfetto/gfxinfo', () async {
      final log = <String>[];
      final p = buildProvider(
        callLog: log,
        shellAnswers: {
          'GLES:': 'GLES: Qualcomm, Adreno 740\n===HW===\nqcom\n===PLAT===\nsm8550\n',
          'gpubusy': 'gpubusy=200 1000\ngpuclk=680000\nmax_gpuclk=900000\n',
        },
      );
      final r = await p.read('SER1');
      expect(r.kind, GpuLoadKind.utilization);
      expect(r.value, 20);
      expect(r.source, contains('adreno'));
      expect(log.any((l) => l.startsWith('PERFETTO:')), isFalse);
      expect(log.any((l) => l.contains('gfxinfo')), isFalse);
    });

    test(
      'Mali sysfs wins when Adreno absent and returns utilization %',
      () async {
        final p = buildProvider(
          shellAnswers: {
            'gpubusy': 'MISSING_NODE\n',
            '/sys/class/misc/mali0':
                'OK|/sys/class/misc/mali0/device/utilization|37\n',
          },
        );
        final r = await p.read('SER2');
        expect(r.kind, GpuLoadKind.utilization);
        expect(r.value, 37);
        expect(r.source, contains('mali'));
      },
    );

    test('Perfetto gpu_frequency returns frequency (NOT load %) and cleans up temp trace', () async {
      final log = <String>[];
      final bytes = buildSyntheticPerfettoTrace(freqsKhz: [385000, 680000]);
      final p = buildProvider(
        callLog: log,
        perfettoBytes: bytes,
        shellAnswers: {
          'gpubusy': 'MISSING_NODE\n',
          '/sys/class/misc/mali0': '', // no mali nodes
        },
      );
      final r = await p.read('SER3');
      expect(r.kind, GpuLoadKind.frequency);
      expect(r.value, 680, reason: '680000 kHz -> 680 MHz, never 680% load');
      expect(r.reason, 'нагрузка недоступна');
      expect(r.source, 'perfetto:power/gpu_frequency');
      expect(
        log.any((l) => l.startsWith('rm -f ') || l.contains('rm -f ')),
        isTrue,
      );
      expect(
        tempDir.listSync().where((e) => e.path.contains('diag_gpu_')),
        isEmpty,
        reason: 'local temp trace removed in finally',
      );
    });

    test(
      'falls back to gfxinfo frame stats when GPU load & frequency unavailable',
      () async {
        final p = buildProvider(
          perfettoOk: false,
          perfettoBytes: null,
          shellAnswers: {
            'gpubusy': 'MISSING_NODE\n',
            '/sys/class/misc/mali0':
                'EACCES|/sys/mali/util|Permission denied\n',
            'mCurrentFocus': 'mCurrentFocus=Window{abc u0 com.example.game/.MainActivity}\n===\n',
            'dumpsys gfxinfo': 'Total frames rendered: 100\nJanky frames: 12 (12.0%)\n50th percentile: 16ms\n',
          },
        );
        final r = await p.read('SER4');
        expect(r.kind, GpuLoadKind.frameStats);
        expect(r.value, closeTo(12.0, 0.01));
        expect(r.source, contains('com.example.game'));
        expect(r.reason, contains('не общая загрузка GPU'));
      },
    );

    test(
      'gfxinfo shell exit code is zero even without mResumedActivity line',
      () async {
        final p = buildProvider(
          perfettoOk: false,
          perfettoBytes: null,
          shellAnswers: {
            'gpubusy': 'MISSING_NODE\n',
            '/sys/class/misc/mali0': '',
            'mCurrentFocus': 'mCurrentFocus=Window{abc u0 com.example.app/.MainActivity}\n===\n',
            'dumpsys gfxinfo': 'Total frames rendered: 6\nJanky frames: 2 (33.33%)\n50th percentile: 11ms\n90th percentile: 85ms\n',
          },
        );
        final r = await p.read('SER_GFX');
        expect(r.kind, GpuLoadKind.frameStats);
        expect(r.value, closeTo(33.33, 0.01));
      },
    );

    test('honest unavailable with reason when every source fails', () async {
      final p = buildProvider(
        perfettoOk: false,
        perfettoBytes: null,
        shellAnswers: {
          'gpubusy': 'MISSING_NODE\n',
          '/sys/class/misc/mali0': '',
        },
      );
      final r = await p.read('SER5');
      expect(r.kind, GpuLoadKind.unavailable);
      expect(r.value, isNull);
      expect(r.reason, isNotNull);
      expect(r.reason, isNotEmpty);
    });

    test(
      'single-flight and >=1.5s rate limit never run Perfetto concurrently',
      () async {
        var perfettoRuns = 0;
        final bytes = buildSyntheticPerfettoTrace(freqsKhz: [700000]);
        final p = AndroidGpuProvider(
          adb: AdbBinaryResolver(
            bundleCandidates: [dummyAdb],
            sdkRoot: null,
            home: null,
          ),
          enableRootFallback: false,
          localTempDir: tempDir.path,
          log: (_) {},
          shellRunner: (args, timeout) async =>
              const ProcessResultInfo(stdout: '', stderr: '', exitCode: 0),
          traceRunner: _FakeTraceRunner(bytes),
          perfettoStarter: (adbPath, remote, cfg) async {
            perfettoRuns++;
            await Future<void>.delayed(const Duration(milliseconds: 40));
            return const ProcessResultInfo(stdout: '', stderr: '', exitCode: 0);
          },
        );
        final results = await Future.wait([
          p.read('S1'),
          p.read('S1'),
          p.read('S1'),
        ]);
        expect(
          perfettoRuns,
          1,
          reason: 'concurrent reads share one in-flight run',
        );
        expect(results.every((r) => r.kind == GpuLoadKind.frequency), isTrue);
        final again = await p.read('S1');
        expect(perfettoRuns, 1, reason: 'rate limit blocks immediate re-poll');
        expect(again.value, 700);
      },
    );
  });
}
