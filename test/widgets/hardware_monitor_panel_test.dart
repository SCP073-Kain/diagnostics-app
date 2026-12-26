import 'dart:ui' as ui;

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:phone_intake_flutter/core/locale_controller.dart';
import 'package:phone_intake_flutter/l10n/app_localizations.dart';
import 'package:phone_intake_flutter/models/device.dart';
import 'package:phone_intake_flutter/services/device/android_monitor_service.dart';
import 'package:phone_intake_flutter/theme/app_theme_colors.dart';
import 'package:phone_intake_flutter/theme/liquid_glass_theme.dart';
import 'package:phone_intake_flutter/widgets/device/battery_ring.dart';
import 'package:phone_intake_flutter/widgets/device/hardware_monitor_panel.dart';
import 'package:phone_intake_flutter/widgets/glass_surface.dart'
    show GlassModeScope;

class _StubMonitorService extends AndroidMonitorService {
  final AndroidMonitorSample value = AndroidMonitorSample(
    capturedAt: DateTime(2026),
    cpuPercent: 42.5,
    perCorePercent: const [10, 20, 30, 40, 50, 60, 70, 80],
    freqMinMhz: 650,
    freqMaxMhz: 2400,
    ramUsedKb: 5357568,
    ramTotalKb: 7724780,
    batteryLevel: 80,
    batteryCharging: true,
    sensors: const [
      DeviceTemperatureSensor(name: 'CPU', celsius: 46.3, type: 0),
      DeviceTemperatureSensor(name: 'BATTERY', celsius: 33.9, type: 2),
    ],
    processes: const [
      TopProcessInfo(
        pid: 15981,
        name: 'com.android.settings',
        user: 'system',
        cpuPercent: 37.9,
        memPercent: 1.9,
      ),
    ],
  );

  @override
  Future<AndroidMonitorSample?> sample(DeviceIdentity device) async => value;
}

Widget _host(Widget child, {double width = 900}) => MaterialApp(
  locale: const Locale('ru'),
  localizationsDelegates: AppLocalizations.localizationsDelegates,
  supportedLocales: LocaleController.supportedLocales,
  theme: ThemeData(
    useMaterial3: true,
    colorScheme: ColorScheme.fromSeed(seedColor: LiquidGlassTheme.seedColor),
    extensions: [
      AppThemeColors.fromScheme(
        ColorScheme.fromSeed(seedColor: LiquidGlassTheme.seedColor),
      ),
    ],
  ),
  home: GlassModeScope(
    mode: LiquidGlassMode.off,
    child: Scaffold(
      body: Center(
        child: SizedBox(
          width: width,
          child: SingleChildScrollView(child: child),
        ),
      ),
    ),
  ),
);

void main() {
  test('computeCpuGraphPoints is monotonic, right-aligned and clamped', () {
    const size = Size(300, 100);
    const pad = EdgeInsets.symmetric(horizontal: 6, vertical: 8);
    final pts = computeCpuGraphPoints(
      const [0, 50, 100],
      size,
      30,
      padding: pad,
    );
    expect(pts, hasLength(3));
    for (var i = 1; i < pts.length; i++) {
      expect(pts[i].dx, greaterThan(pts[i - 1].dx));
    }
    expect(pts.last.dx, closeTo(size.width - pad.right, 0.001));
    expect(
      pts.first.dy,
      closeTo(size.height - pad.bottom, 0.001),
      reason: '0% at bottom',
    );
    expect(pts.last.dy, closeTo(pad.top, 0.001), reason: '100% at top');

    final wild = computeCpuGraphPoints(
      const [-50, 250, double.nan],
      size,
      30,
      padding: pad,
    );
    expect(wild, hasLength(3));
    for (final p in wild) {
      expect(p.dx.isNaN, isFalse);
      expect(p.dy.isNaN, isFalse);
      expect(p.dy, inInclusiveRange(pad.top, size.height - pad.bottom));
    }
    expect(computeCpuGraphPoints(const [], size, 30), isEmpty);
  });

  test(
    'smooth curve stays within 0–100% bounds and lerp interpolates cleanly',
    () {
      final pts = computeCpuGraphPoints(
        const [0, 100, 5, 95, 20],
        const Size(400, 136),
        30,
      );
      final path = buildSmoothLinePath(pts, 8, 128);
      final metric = path.computeMetrics().first;
      for (var i = 0; i <= 100; i++) {
        final tangent = metric.getTangentForOffset(metric.length * (i / 100))!;
        expect(tangent.position.dy, inInclusiveRange(7.99, 128.01));
      }
      final a = [10.0, 20.0, 30.0];
      final b = [50.0, 60.0];
      expect(lerpTelemetryHistories(a, b, 1.0), [50.0, 60.0]);
      final mid = lerpTelemetryHistories(a, b, 0.5);
      expect(mid.length, 2);
      for (final v in mid) {
        expect(v.isFinite, isTrue);
      }
    },
  );

  testWidgets(
    'wide layout places sensors and processes side by side; narrow stacks',
    (tester) async {
      Widget buildAt(double width) => _host(
        HardwareMonitorPanel(
          device: const DeviceIdentity(
            id: 'TESTSERIAL123',
            platform: DetectedPlatform.android,
            mode: DeviceMode.normal,
            connection: DeviceConnection.usb,
            state: 'device',
          ),
          monitorService: _StubMonitorService(),
          pollInterval: const Duration(minutes: 5),
        ),
        width: width,
      );

      tester.view.physicalSize = const Size(1600, 2200);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);

      await tester.pumpWidget(buildAt(1200));
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('monitor-sensors-processes-row')),
        findsOneWidget,
      );
      final sensorsRect = tester.getRect(find.text('Температуры'));
      final processesRect = tester.getRect(find.text('Топ процессов'));
      expect(processesRect.left, greaterThan(sensorsRect.left));
      expect((processesRect.top - sensorsRect.top).abs(), lessThan(4));

      await tester.pumpWidget(buildAt(380));
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('monitor-sensors-processes-column')),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
    },
  );

  test('CpuUsageGraphPainter paints 0, 1 and many points without errors', () {
    for (final history in [
      <double>[],
      <double>[55],
      List<double>.generate(40, (i) => (i * 7) % 100),
    ]) {
      final recorder = ui.PictureRecorder();
      final canvas = Canvas(recorder);
      const painter = CpuUsageGraphPainter(
        history: [],
        capacity: 30,
        lineColor: Colors.blue,
        fillColor: Color(0x330000FF),
        gridColor: Color(0x22000000),
        backgroundColor: Color(0x11000000),
      );
      final p = CpuUsageGraphPainter(
        history: history,
        capacity: painter.capacity,
        lineColor: painter.lineColor,
        fillColor: painter.fillColor,
        gridColor: painter.gridColor,
        backgroundColor: painter.backgroundColor,
      );
      p.paint(canvas, const Size(400, 136));
      recorder.endRecording().dispose();
    }
  });

  testWidgets(
    'monitor renders CPU graph, cores and aligned RAM/battery at 390px',
    (tester) async {
      tester.view.physicalSize = const Size(390, 1800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);

      const device = DeviceIdentity(
        id: 'TESTSERIAL123',
        platform: DetectedPlatform.android,
        mode: DeviceMode.normal,
        connection: DeviceConnection.usb,
        state: 'device',
      );
      await tester.pumpWidget(
        _host(
          HardwareMonitorPanel(
            device: device,
            monitorService: _StubMonitorService(),
            pollInterval: const Duration(minutes: 5),
          ),
          width: 360,
        ),
      );
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      expect(find.text('42.5%'), findsOneWidget);
      expect(find.text('650–2400 МГц'), findsOneWidget);
      expect(find.text('Ядра (8)'), findsOneWidget);
      for (var i = 0; i < 8; i++) {
        expect(find.text('cpu$i'), findsOneWidget);
      }
      expect(find.byKey(const ValueKey('monitor-cpu-graph')), findsOneWidget);
      expect(find.text('80%'), findsWidgets); // ring + RAM? battery ring center
      expect(find.byType(BatteryRing), findsOneWidget);
      expect(find.textContaining('/ 7.37 ГБ'), findsOneWidget);
      expect(find.text('Температуры'), findsOneWidget);
      expect(find.text('46.3 °C'), findsOneWidget);
      expect(find.text('Топ процессов'), findsOneWidget);
      expect(find.text('com.android.settings'), findsOneWidget);
      expect(tester.takeException(), isNull);

      await tester.tap(find.byKey(const ValueKey('monitor-start-stop')));
      await tester.pumpAndSettle();
      expect(find.text('Мониторинг остановлен'), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('monitor-start-stop')));
      await tester.pumpAndSettle();
      expect(find.text('Мониторинг остановлен'), findsNothing);
    },
  );
}
