import 'dart:io';

import 'package:flutter/services.dart' show FontLoader, rootBundle;
import 'package:flutter_test/flutter_test.dart';
import 'package:liquid_glass_widgets/liquid_glass_widgets.dart';
import 'package:material_ui/material_ui.dart';
import 'package:phone_intake_flutter/core/locale_controller.dart';
import 'package:phone_intake_flutter/l10n/app_localizations.dart';
import 'package:phone_intake_flutter/services/device/adb_source.dart';
import 'package:phone_intake_flutter/services/device/device_detector.dart';
import 'package:phone_intake_flutter/models/device.dart';
import 'package:phone_intake_flutter/services/device/device_provider.dart';
import 'package:phone_intake_flutter/theme/app_theme_colors.dart';
import 'package:phone_intake_flutter/theme/liquid_glass_theme.dart'
    show LiquidGlassMode, LiquidGlassTheme;
import 'package:phone_intake_flutter/widgets/device_section.dart';
import 'package:phone_intake_flutter/widgets/glass_surface.dart'
    show GlassModeScope;

/// Deterministic provider for the golden fixtures (same data shape as the
/// widget-test stub; private classes cannot cross test libraries).
class _GoldenStubProvider implements DeviceProvider {
  const _GoldenStubProvider();

  @override
  Future<DeviceStats?> stats(DeviceIdentity device) async {
    if (device.platform == DetectedPlatform.ios) {
      return const DeviceStats(
        model: 'iPhone 14 Pro Max',
        manufacturer: 'Apple',
        osVersion: '17.5.1',
        batteryLevel: 87,
      );
    }
    return const DeviceStats(
      manufacturer: 'HONOR',
      osVersion: '16',
      osSdk: '36',
      batteryLevel: 80,
      batteryHealth: 'good',
      batteryTemperatureC: 33.4,
      batteryCapacityMah: 5216,
      charging: false,
      chargeStatus: 'discharging',
      ramTotalKb: 7724780,
      ramAvailableKb: 2510952,
      storageTotalBytes: 100 * 1024 * 1024 * 1024,
      storageFreeBytes: 40 * 1024 * 1024 * 1024,
      wifiEnabled: true,
      wifiSsid: 'Pedant',
      wifiIp: '192.168.1.89',
      uptimeSeconds: 19439,
    );
  }
}

/// Golden coverage for the «Устройство» layout at the three breakpoints:
/// * < 900 — one column: summary → cards → firmware;
/// * 900–1280 — main column + 320 dp rail;
/// * > 1280 — main column + 380 dp rail (groups in a row when the main
///   column is wide enough);
/// plus a dark-theme golden and the pinned-rail behaviour.
///
/// Baselines live in `test/goldens/` and are generated on macOS only:
///
/// ```sh
/// flutter test test/device_layout_golden_test.dart --update-goldens
/// ```
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  // Load the bundled app font so the goldens are readable screenshots (the
  // default test font draws every glyph as a box) and match the real app.
  setUpAll(() async {
    final loader = FontLoader('NotoSans')
      ..addFont(rootBundle.load('assets/fonts/NotoSans-Regular.ttf'))
      ..addFont(rootBundle.load('assets/fonts/NotoSans-Bold.ttf'));
    await loader.load();
  });

  const goldensDir = 'test/goldens';

  bool hasGolden(String name) => File('$goldensDir/$name.png').existsSync();
  final goldensSupported = Platform.isMacOS;

  bool skipGolden(String name) =>
      !goldensSupported || (!autoUpdateGoldenFiles && !hasGolden(name));

  Widget host(Widget child, {bool dark = false}) {
    final scheme = ColorScheme.fromSeed(
      seedColor: LiquidGlassTheme.seedColor,
      brightness: dark ? Brightness.dark : Brightness.light,
    );
    return LiquidGlassWidgets.wrap(
      brightnessResolver: Theme.maybeBrightnessOf,
      theme: const GlassThemeData.ios26(),
      child: MaterialApp(
        debugShowCheckedModeBanner: false,
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: LocaleController.supportedLocales,
        locale: const Locale('ru'),
        theme: ThemeData(
          useMaterial3: true,
          colorScheme: scheme,
          fontFamily: LiquidGlassTheme.fontFamily,
          extensions: [AppThemeColors.fromScheme(scheme)],
        ),
        home: Scaffold(
          body: GlassModeScope(
            mode: LiquidGlassMode.off,
            child: child,
          ),
        ),
      ),
    );
  }

  Widget scrollable(Widget child) => SingleChildScrollView(child: child);

  DeviceDetector detectorWithDevices() {
    final detector = DeviceDetector();
    detector.setTrustProbe(null);
    detector.rebuildForTest(
      adb: const [AdbDeviceLine(serial: 'RF8N20ABCD', state: 'device')],
    );
    return detector;
  }

  Future<void> pumpAt(
    WidgetTester tester,
    Size size,
    Widget child, {
    bool dark = false,
  }) async {
    await tester.binding.setSurfaceSize(size);
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(host(child, dark: dark));
    // Fixed frames, not pumpAndSettle: the loading skeleton's shimmer is a
    // repeating controller, so settling would never return.
    for (var frame = 0; frame < 10; frame++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
  }

  testWidgets(
    'device layout golden — narrow (<900): one column summary→cards→firmware',
    skip: skipGolden('device-layout-narrow-off-light'),
    (tester) async {
      await pumpAt(
        tester,
        const Size(760, 1300),
        scrollable(
          DeviceInfoCards(
            detector: detectorWithDevices(),
            statsProvider: const _GoldenStubProvider(),
            firmwareAside: const SizedBox(
              height: 80,
              child: Center(child: Text('firmware-rail-stub')),
            ),
          ),
        ),
      );
      await expectLater(
        find.byType(DeviceInfoCards),
        matchesGoldenFile('goldens/device-layout-narrow-off-light.png'),
      );
    },
  );

  testWidgets(
    'device layout golden — medium (900–1280): main column + fixed rail',
    skip: skipGolden('device-layout-medium-off-light'),
    (tester) async {
      await pumpAt(
        tester,
        const Size(1100, 1300),
        scrollable(
          DeviceInfoCards(
            detector: detectorWithDevices(),
            statsProvider: const _GoldenStubProvider(),
            firmwareAside: const SizedBox(
              height: 80,
              child: Center(child: Text('firmware-rail-stub')),
            ),
          ),
        ),
      );
      await expectLater(
        find.byType(DeviceInfoCards),
        matchesGoldenFile('goldens/device-layout-medium-off-light.png'),
      );
    },
  );

  testWidgets(
    'device layout golden — wide (>1280): 380 dp rail, groups in a row',
    skip: skipGolden('device-layout-rail-off-light'),
    (tester) async {
      await pumpAt(
        tester,
        const Size(1900, 1300),
        scrollable(
          DeviceInfoCards(
            detector: detectorWithDevices(),
            statsProvider: const _GoldenStubProvider(),
            firmwareAside: const SizedBox(
              height: 80,
              child: Center(child: Text('firmware-rail-stub')),
            ),
          ),
        ),
      );
      await expectLater(
        find.byType(DeviceInfoCards),
        matchesGoldenFile('goldens/device-layout-rail-off-light.png'),
      );
    },
  );

  testWidgets(
    'device layout golden — medium, dark theme',
    skip: skipGolden('device-layout-medium-off-dark'),
    (tester) async {
      await pumpAt(
        tester,
        const Size(1100, 1300),
        scrollable(
          DeviceInfoCards(
            detector: detectorWithDevices(),
            statsProvider: const _GoldenStubProvider(),
            firmwareAside: const SizedBox(
              height: 80,
              child: Center(child: Text('firmware-rail-stub')),
            ),
          ),
        ),
        dark: true,
      );
      await expectLater(
        find.byType(DeviceInfoCards),
        matchesGoldenFile('goldens/device-layout-medium-off-dark.png'),
      );
    },
  );

  testWidgets('golden — DeviceCard states in light and dark', (tester) async {
    const android = DeviceIdentity(
      id: 'RF8N20ABCD',
      platform: DetectedPlatform.android,
      mode: DeviceMode.normal,
      connection: DeviceConnection.usb,
    );
    const stats = DeviceStats(
      manufacturer: 'HONOR',
      osVersion: '16',
      osSdk: '36',
      batteryLevel: 80,
      batteryHealth: 'good',
      batteryTemperatureC: 33.4,
      batteryCycles: 97,
      batteryCapacityMah: 5216,
      batteryVoltageMv: 4221,
      batteryCurrentMa: -350,
      batteryDesignCapacityMah: 5600,
      charging: false,
      chargeStatus: 'discharging',
      uptimeSeconds: 19439,
      ramTotalKb: 7724780,
      ramAvailableKb: 2510952,
      storageTotalBytes: 100 * 1024 * 1024 * 1024,
      storageFreeBytes: 40 * 1024 * 1024 * 1024,
      wifiEnabled: true,
      wifiSsid: 'Pedant',
      wifiIp: '192.168.1.89',
    );
    final states = <String, DeviceStatus>{
      'loading': const DeviceStatus(
        kind: DeviceStatusKind.loading,
        message: 'Получение данных…',
      ),
      'ready': const DeviceStatus(
        kind: DeviceStatusKind.ready,
        message: 'Данные получены',
      ),
      'probe-missing': const DeviceStatus(
        kind: DeviceStatusKind.probeMissing,
        message: 'Зонд не установлен',
      ),
      'disconnected': const DeviceStatus(
        kind: DeviceStatusKind.disconnected,
        message: 'Устройство отключилось',
      ),
      'error': const DeviceStatus(
        kind: DeviceStatusKind.error,
        message: 'Устройство не авторизовано для ADB',
      ),
    };
    for (final entry in states.entries) {
      for (final dark in const [false, true]) {
        final name =
            'device-card-${entry.key}-${dark ? 'dark' : 'light'}';
        if (skipGolden(name)) continue;
        await pumpAt(
          tester,
          const Size(760, 900),
          SingleChildScrollView(
            child: SizedBox(
              width: 720,
              child: DeviceCard(
                device: android,
                title: 'HONOR Magic6',
                status: entry.value,
                stats: entry.key == 'loading' ? null : stats,
                loading: entry.key == 'loading',
                onRefresh: () {},
                updatedAt: entry.key == 'loading' || entry.key == 'probe-missing'
                    ? null
                    : DateTime.now(),
              ),
            ),
          ),
          dark: dark,
        );
        await expectLater(
          find.byType(DeviceCard),
          matchesGoldenFile('goldens/$name.png'),
        );
      }
    }
  });

  testWidgets(
    'pinned rail: scrolling the main column keeps the rail in place',
    (tester) async {
      final controller = ScrollController();
      addTearDown(controller.dispose);
      await tester.binding.setSurfaceSize(const Size(1280, 700));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await tester.pumpWidget(
        host(
          DeviceInfoCards(
            detector: detectorWithDevices(),
            statsProvider: const _GoldenStubProvider(),
            scrollController: controller,
            pinnedRail: true,
            firmwareAside: const SizedBox(
              height: 120,
              child: Center(child: Text('firmware-rail-stub')),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      final railBefore = tester.getTopLeft(
        find.text('firmware-rail-stub'),
      );
      final main = find.byKey(const ValueKey('device-main-scroll'));
      expect(main, findsOneWidget);
      await tester.drag(main, const Offset(0, -320));
      await tester.pumpAndSettle();
      final railAfter = tester.getTopLeft(find.text('firmware-rail-stub'));
      expect(railAfter.dy, closeTo(railBefore.dy, 0.5));
      expect(
        tester.getTopLeft(find.byKey(const ValueKey('device-main-scroll'))).dy,
        0,
      );
      // The main column really scrolled.
      expect(controller.offset, greaterThan(0));
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('narrow layout has no rail and stacks summary first', (
    tester,
  ) async {
    await pumpAt(
      tester,
      const Size(760, 1400),
      scrollable(
        DeviceInfoCards(
          detector: detectorWithDevices(),
          statsProvider: const _GoldenStubProvider(),
          firmwareAside: const SizedBox(height: 80, child: Text('firmware')),
        ),
      ),
    );
    final l10n = AppLocalizations.of(
      tester.element(find.byType(DeviceInfoCards)),
    );
    final summary = tester.getTopLeft(
      find.byKey(const ValueKey('device-summary-panel')),
    );
    final title = tester.getTopLeft(find.text(l10n.deviceSectionTitle));
    final general = tester.getTopLeft(find.text(l10n.deviceGroupGeneral));
    final firmware = tester.getTopLeft(find.text('firmware'));
    expect(title.dy, lessThan(summary.dy));
    expect(summary.dy, lessThan(general.dy));
    expect(general.dy, lessThan(firmware.dy));
    expect(find.byKey(const ValueKey('device-layout-rail')), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('wide layouts use the 320 / 380 dp rails at the breakpoints', (
    tester,
  ) async {
    for (final entry in <double, double>{
      900.0: 320.0,
      1279.0: 320.0,
      1280.0: 380.0,
      1900.0: 380.0,
    }.entries) {
      await pumpAt(
        tester,
        Size(entry.key, 900),
        scrollable(
          DeviceInfoCards(
            detector: detectorWithDevices(),
            statsProvider: const _GoldenStubProvider(),
          ),
        ),
      );
      final panel = find.byKey(const ValueKey('device-summary-panel'));
      expect(panel, findsOneWidget);
      expect(
        tester.getSize(panel).width,
        closeTo(entry.value, 0.5),
        reason: 'width=${entry.key}',
      );
      expect(tester.takeException(), isNull, reason: 'width=${entry.key}');
    }
  });
}
