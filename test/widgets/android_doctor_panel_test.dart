import 'package:flutter_test/flutter_test.dart';
import 'package:liquid_glass_widgets/liquid_glass_widgets.dart'
    show GlassThemeData, LiquidGlassWidgets;
import 'package:material_ui/material_ui.dart';
import 'package:phone_intake_flutter/core/locale_controller.dart';
import 'package:phone_intake_flutter/l10n/app_localizations.dart';
import 'package:phone_intake_flutter/models/device.dart';
import 'package:phone_intake_flutter/services/device/adb_source.dart';
import 'package:phone_intake_flutter/services/device/android_connection_doctor.dart';
import 'package:phone_intake_flutter/services/device/device_detector.dart';
import 'package:phone_intake_flutter/services/device/device_provider.dart';
import 'package:phone_intake_flutter/theme/app_theme_colors.dart';
import 'package:phone_intake_flutter/theme/liquid_glass_theme.dart';
import 'package:phone_intake_flutter/widgets/device/android_doctor_panel.dart';
import 'package:phone_intake_flutter/widgets/device_section.dart';
import 'package:phone_intake_flutter/widgets/glass_surface.dart'
    show GlassModeScope;

class _FakeDoctor extends AndroidConnectionDoctor {
  _FakeDoctor({required this.report}) : super();

  AndroidDoctorReport report;
  AndroidDoctorReport? nextReport;
  int inspectCalls = 0;
  int autoFixCalls = 0;
  int reconnectCalls = 0;
  int repairCalls = 0;

  @override
  Future<AndroidDoctorReport> inspect() async {
    inspectCalls++;
    return report;
  }

  @override
  Future<AndroidDoctorActionResult> autoFix({
    String? preferredInstanceId,
  }) async {
    autoFixCalls++;
    report = nextReport ?? report;
    return AndroidDoctorActionResult(
      status: DoctorActionStatus.success,
      action: AndroidDoctorAction.autoFix,
      report: report,
    );
  }

  @override
  Future<AndroidDoctorActionResult> reconnectDevices({
    AndroidDoctorAction action = AndroidDoctorAction.reconnect,
  }) async {
    reconnectCalls++;
    return AndroidDoctorActionResult(
      status: DoctorActionStatus.success,
      action: action,
      report: report,
    );
  }

  @override
  Future<AndroidDoctorActionResult> repairServer({
    AndroidDoctorAction action = AndroidDoctorAction.repairServer,
  }) async {
    repairCalls++;
    return AndroidDoctorActionResult(
      status: DoctorActionStatus.success,
      action: action,
      report: report,
    );
  }
}

class _CountingStatsProvider implements DeviceProvider {
  int calls = 0;

  @override
  Future<DeviceStats?> stats(DeviceIdentity device) async {
    calls++;
    return const DeviceStats(manufacturer: 'HONOR', batteryLevel: 80);
  }
}

AndroidDoctorReport _report({
  required List<AndroidFinding> findings,
  bool healthy = false,
  int ready = 0,
  int adbCount = 0,
}) => AndroidDoctorReport(
  adbFound: true,
  serverOk: true,
  usbEnumerationOk: true,
  findings: findings,
  healthy: healthy,
  readyCount: ready,
  adbCount: adbCount,
  adbSerials: const ['AE3UVB6311002931'],
  adbVersion: 'Version 37.0.3',
  adbSource: 'bundle',
);

Widget _host(Widget child) => LiquidGlassWidgets.wrap(
  brightnessResolver: Theme.maybeBrightnessOf,
  theme: const GlassThemeData.ios26(),
  child: MaterialApp(
    debugShowCheckedModeBanner: false,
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
      child: Scaffold(body: SingleChildScrollView(child: child)),
    ),
  ),
);

void main() {
  testWidgets('panel shows unauthorized diagnosis and runs auto-fix', (
    tester,
  ) async {
    final detector = DeviceDetector()..setTrustProbe(null);
    final doctor =
        _FakeDoctor(
            report: _report(
              findings: const [
                AndroidFinding(
                  kind: AndroidFindingKind.unauthorized,
                  detail: 'AE3U••••2931',
                ),
              ],
              adbCount: 1,
            ),
          )
          ..nextReport = _report(
            findings: const [AndroidFinding(kind: AndroidFindingKind.healthy)],
            healthy: true,
            ready: 1,
            adbCount: 1,
          );

    await tester.pumpWidget(
      _host(AndroidDoctorPanel(detector: detector, doctor: doctor)),
    );
    await tester.pumpAndSettle();

    expect(doctor.inspectCalls, 1);
    expect(find.text('Подтвердите отладку на экране телефона'), findsWidgets);
    expect(find.text('Исправить автоматически'), findsOneWidget);

    await tester.tap(find.text('Исправить автоматически'));
    await tester.pumpAndSettle();

    expect(doctor.autoFixCalls, 1);
    expect(
      find.textContaining('Готово: телефон определён и авторизован'),
      findsOneWidget,
    );
  });

  testWidgets('DeviceInfoCards auto-opens doctor on trouble and toggles it', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1400, 1200);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    final detector = DeviceDetector()..setTrustProbe(null);
    detector.rebuildForTest(
      adb: const [
        AdbDeviceLine(serial: 'AE3UVB6311002931', state: 'unauthorized'),
      ],
    );
    final doctor = _FakeDoctor(
      report: _report(
        findings: const [AndroidFinding(kind: AndroidFindingKind.unauthorized)],
        adbCount: 1,
      ),
    );
    final provider = _CountingStatsProvider();

    await tester.pumpWidget(
      _host(
        DeviceInfoCards(
          detector: detector,
          statsProvider: provider,
          androidDoctor: doctor,
          refreshInterval: Duration.zero,
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byType(AndroidDoctorPanel), findsNothing);

    // Opening from inside the app mounts the doctor on demand.
    await tester.tap(find.byKey(const ValueKey('android-doctor-toggle')));
    await tester.pumpAndSettle();
    expect(find.byType(AndroidDoctorPanel), findsOneWidget);
    expect(doctor.inspectCalls, greaterThanOrEqualTo(1));

    // Closing the panel and authorizing refreshes stats in place.
    await tester.tap(find.byKey(const ValueKey('android-doctor-toggle')));
    await tester.pumpAndSettle();
    expect(find.byType(AndroidDoctorPanel), findsNothing);
    final before = provider.calls;
    detector.rebuildForTest(
      adb: const [AdbDeviceLine(serial: 'AE3UVB6311002931', state: 'device')],
    );
    await tester.pumpAndSettle();
    expect(provider.calls, greaterThan(before));
  });
}
