import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:liquid_glass_widgets/liquid_glass_widgets.dart';
import 'package:material_ui/material_ui.dart';
import 'package:phone_intake_flutter/core/locale_controller.dart';
import 'package:phone_intake_flutter/l10n/app_localizations.dart';
import 'package:phone_intake_flutter/services/device/adb_source.dart';
import 'package:phone_intake_flutter/services/device/device_detector.dart';
import 'package:phone_intake_flutter/models/device.dart';
import 'package:phone_intake_flutter/services/device/device_provider.dart';
import 'package:phone_intake_flutter/theme/liquid_glass_theme.dart'
    show LiquidGlassMode;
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

/// Golden coverage for the «Устройство» layout: the adaptive rail (summary
/// + «Прошивка») and the stacked groups, rendered in the `off` glass mode
/// so the geometry (not the shader) is what the baseline pins.
///
/// Baselines live in `test/goldens/` and are **only** generated on an
/// approved visual state:
///
/// ```sh
/// flutter test test/device_layout_golden_test.dart --update-goldens
/// ```
///
/// Until a baseline exists the matching test is skipped, so the suite stays
/// green without silently inventing reference images.
void main() {
  const goldensDir = 'test/goldens';

  bool hasGolden(String name) => File('$goldensDir/$name.png').existsSync();

  // Baselines are rasterized by the host engine, so they are only comparable
  // on the machine that generated them. The build machine is macOS; CI runs
  // Linux, where these would fail for font reasons rather than UI reasons.
  final goldensSupported = Platform.isMacOS;

  bool skipGolden(String name) =>
      !goldensSupported || (!autoUpdateGoldenFiles && !hasGolden(name));

  Widget host(Widget child) => LiquidGlassWidgets.wrap(
    brightnessResolver: Theme.maybeBrightnessOf,
    theme: const GlassThemeData.ios26(),
    child: MaterialApp(
      debugShowCheckedModeBanner: false,
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: LocaleController.supportedLocales,
      theme: ThemeData(useMaterial3: true),
      home: Scaffold(
        body: GlassModeScope(
          mode: LiquidGlassMode.off,
          child: SingleChildScrollView(child: child),
        ),
      ),
    ),
  );

  DeviceDetector detectorWithDevices() {
    final detector = DeviceDetector();
    detector.setTrustProbe(null);
    detector.rebuildForTest(
      adb: const [AdbDeviceLine(serial: 'RF8N20ABCD', state: 'device')],
    );
    return detector;
  }

  testWidgets(
    'device layout matches golden — narrow (summary right, groups stacked)',
    skip: skipGolden('device-layout-narrow-off-light'),
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(1100, 900));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await tester.pumpWidget(
        host(
          DeviceInfoCards(
            detector: detectorWithDevices(),
            statsProvider: const _GoldenStubProvider(),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await expectLater(
        find.byType(DeviceInfoCards),
        matchesGoldenFile('goldens/device-layout-narrow-off-light.png'),
      );
    },
  );

  testWidgets(
    'device layout matches golden — wide rail (summary + firmware aside, '
    'groups in a row)',
    skip: skipGolden('device-layout-rail-off-light'),
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(1900, 1200));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await tester.pumpWidget(
        host(
          DeviceInfoCards(
            detector: detectorWithDevices(),
            statsProvider: const _GoldenStubProvider(),
            firmwareAside: const Text('firmware-rail-stub'),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await expectLater(
        find.byType(DeviceInfoCards),
        matchesGoldenFile('goldens/device-layout-rail-off-light.png'),
      );
    },
  );
}
