import 'package:flutter_test/flutter_test.dart';
import 'package:liquid_glass_widgets/liquid_glass_widgets.dart'
    show GlassThemeData, LiquidGlassWidgets;
import 'package:material_ui/material_ui.dart';
import 'package:phone_intake_flutter/core/locale_controller.dart';
import 'package:phone_intake_flutter/l10n/app_localizations.dart';
import 'package:phone_intake_flutter/models/device.dart';
import 'package:phone_intake_flutter/services/device/adb_source.dart';
import 'package:phone_intake_flutter/services/device/device_detector.dart';
import 'package:phone_intake_flutter/services/device/device_provider.dart';
import 'package:phone_intake_flutter/services/device/restore/restore_controller.dart';
import 'package:phone_intake_flutter/services/device/irecovery_source.dart';
import 'package:phone_intake_flutter/services/device/usb_ids.dart';
import 'package:phone_intake_flutter/services/device/usbmuxd_source.dart';
import 'package:phone_intake_flutter/theme/liquid_glass_theme.dart';
import 'package:phone_intake_flutter/widgets/app_notice.dart';
import 'package:phone_intake_flutter/widgets/app_section.dart';
import 'package:phone_intake_flutter/widgets/glass_surface.dart'
    show GlassModeScope, GlassSurfaceButton;
import 'package:phone_intake_flutter/widgets/restore_pane.dart';
import 'package:phone_intake_flutter/widgets/device_section.dart';

/// Deterministic provider for card tests — never touches a real adb.
class _StubProvider implements DeviceProvider {
  const _StubProvider();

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

/// Provider reporting adbNotFound for every source.
class _AdbMissingProvider implements DeviceProvider {
  const _AdbMissingProvider();

  @override
  Future<DeviceStats?> stats(DeviceIdentity device) async => const DeviceStats(
    unavailable: {
      'getprop': StatsUnavailableReason.adbNotFound,
      'battery': StatsUnavailableReason.adbNotFound,
      'meminfo': StatsUnavailableReason.adbNotFound,
      'storage': StatsUnavailableReason.adbNotFound,
      'wifi': StatsUnavailableReason.adbNotFound,
      'uptime': StatsUnavailableReason.adbNotFound,
    },
  );
}

/// Provider counting every stats round — the issue-notice refresh test
/// asserts that the notice action triggers a new collection.
class _CountingProvider implements DeviceProvider {
  const _CountingProvider();

  static int calls = 0;

  @override
  Future<DeviceStats?> stats(DeviceIdentity device) async {
    calls++;
    return const DeviceStats(
      manufacturer: 'HONOR',
      osVersion: '16',
      osSdk: '36',
      batteryLevel: 80,
      batteryCycles: 213,
      batteryTemperatureC: 30.2,
      batteryVoltageMv: 4180,
    );
  }
}

Widget _host(Widget child) => MaterialApp(
  locale: const Locale('ru'),
  localizationsDelegates: AppLocalizations.localizationsDelegates,
  supportedLocales: LocaleController.supportedLocales,
  home: Scaffold(body: SingleChildScrollView(child: child)),
);

/// Finds the group/summary section by its stable [AppSection] identity —
/// plain text finders would also match the muted header summaries.
Finder sectionById(String id) =>
    find.byWidgetPredicate((widget) => widget is AppSection && widget.id == id);

void main() {
  testWidgets('device cards render for emulated devices', (tester) async {
    final detector = DeviceDetector();
    // No real lockdown probe: the default probe spawns ideviceinfo and its
    // 5 s timeout timer stays pending in fake_async (environment-dependent).
    detector.setTrustProbe(null);
    detector.rebuildForTest(
      adb: const [AdbDeviceLine(serial: 'RF8N20ABCD', state: 'unauthorized')],
      attached: {
        '00008101-UDID': const UsbmuxdAttachment(
          deviceId: 1,
          serial: '00008101-UDID',
          usb: true,
        ),
      },
    );

    await tester.pumpWidget(
      _host(
        DeviceInfoCards(
          detector: detector,
          statsProvider: const _StubProvider(),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final context = tester.element(find.byType(DeviceInfoCards));
    final l10n = AppLocalizations.of(context);

    // Android card with the confirm-debugging notice; the iPhone card is
    // filled from the lockdown stub (humanized model as the title).
    expect(find.text(l10n.deviceIssueUnauthorized), findsOneWidget);
    // The id appears twice now: the card title (model fallback) and
    // the monospace identifier row.
    expect(find.text('RF8N20ABCD'), findsNWidgets(2));
    // The model is shown on the card title and repeated in «Общее».
    expect(find.text('iPhone 14 Pro Max'), findsNWidgets(2));
    expect(find.text(l10n.deviceModeNormal), findsNWidgets(2));
    expect(find.text('HONOR'), findsOneWidget);
    expect(find.text('16 · API 36'), findsOneWidget);
    expect(find.text('80% · исправна'), findsOneWidget);
    expect(find.text('5216 ${l10n.deviceUnitMah}'), findsOneWidget);
    expect(
      find.text(
        '7.4 ${l10n.deviceUnitGb} · ${l10n.deviceFreePrefix} '
        '2.4 ${l10n.deviceUnitGb}',
      ),
      findsOneWidget,
    );
    expect(find.text('"Pedant" · 192.168.1.89'), findsOneWidget);
    expect(find.textContaining(l10n.deviceUptimeFormat(5, 23)), findsOneWidget);
    expect(find.text('Apple'), findsOneWidget);
    expect(find.text('17.5.1'), findsOneWidget);
    // The ring falls back to the current charge (87%) next to the wear row.
    expect(find.text('87%'), findsNWidgets(2));
    // Unavailable: iPhone charging/cycles/capacity/ram/storage/wifi/uptime
    // (7) + the extended battery rows (design/voltage/current/temperature,
    // 4) + the Android cycle count (1) + the Android extended rows (4). The
    // providers answered (stats != null) but left these empty, so each
    // marker carries the «device does not report it» reason. The wear row
    // has no matching source here and shows the bare «недоступно» instead.
    expect(
      find.text('${l10n.deviceUnavailable} · ${l10n.deviceReasonNotSupported}'),
      findsNWidgets(14),
    );
    expect(find.byType(AppNotice), findsOneWidget);
  });

  testWidgets('an unavailable field shows its reason', (tester) async {
    final detector = DeviceDetector();
    detector.rebuildForTest(
      adb: const [AdbDeviceLine(serial: 'RF8N20ABCD', state: 'unauthorized')],
    );
    await tester.pumpWidget(
      _host(
        DeviceInfoCards(
          detector: detector,
          statsProvider: const _AdbMissingProvider(),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final context = tester.element(find.byType(DeviceInfoCards));
    final l10n = AppLocalizations.of(context);
    // «недоступно · adb не найден в приложении» on every statistics row
    // (9 after the battery/memory regroup; the identification rows use the
    // «—» placeholder instead, and the OS row moved to the header key
    // fields, which show «—» with a tooltip rather than a full marker).
    expect(
      find.text('${l10n.deviceUnavailable} · ${l10n.deviceReasonAdbNotFound}'),
      findsNWidgets(9),
    );
  });

  testWidgets('firmware pane offers the restore flow for Recovery', (
    tester,
  ) async {
    final detector = DeviceDetector();
    final controller = RestoreController(udid: null);
    detector.rebuildForTest(
      usb: const [UsbDeviceInfo(vid: 0x05ac, pid: 0x1281)],
      recovery: const IrecoveryInfo(
        fields: {'ECID': '001A3B', 'IPHONE MODEL': 'D221AP'},
      ),
    );
    await tester.pumpWidget(
      _host(
        DeviceFirmwarePane(
          detector: detector,
          controllerFor: (_) => controller,
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
    await tester.pump(const Duration(milliseconds: 50));
    // The Recovery iPhone gets the idevicerestore flow (without the tool
    // binary the version query degrades to a typed notice).
    expect(find.byType(RestorePane), findsOneWidget);
    expect(find.byType(AppNotice), findsOneWidget);
  });

  testWidgets('export button is visible and hands the report to save', (
    tester,
  ) async {
    final detector = DeviceDetector();
    detector.setTrustProbe(null);
    detector.rebuildForTest(
      adb: const [AdbDeviceLine(serial: 'RF8N20ABCD', state: 'unauthorized')],
    );
    final saved = <(String, String)>[];
    await tester.pumpWidget(
      _host(
        DeviceInfoCards(
          detector: detector,
          statsProvider: const _StubProvider(),
        ),
      ),
    );
    await tester.pumpAndSettle();
    // Replace the default button with an injected save callback: rebuild the
    // widget tree with the same detector and the test double.
    await tester.pumpWidget(
      _host(
        DeviceInfoCards(
          detector: detector,
          statsProvider: const _StubProvider(),
          exportSave: (fileName, content) async {
            saved.add((fileName, content));
            return '/tmp/report.txt';
          },
        ),
      ),
    );
    await tester.pumpAndSettle();
    final context = tester.element(find.byType(DeviceInfoCards));
    final l10n = AppLocalizations.of(context);
    expect(find.byType(DiagnosticsExportButton), findsOneWidget);
    expect(find.text(l10n.deviceExportDiagnostics), findsOneWidget);
    await tester.tap(find.byType(DiagnosticsExportButton));
    await tester.pumpAndSettle();
    expect(saved, hasLength(1));
    expect(saved.single.$1, startsWith('diagnostics-report-'));
    expect(saved.single.$1, endsWith('.txt'));
    expect(saved.single.$2, contains('=== Diagnostics report ==='));
    // The serial never reaches the report unmasked.
    expect(saved.single.$2, contains('RF8N••••ABCD'));
    expect(saved.single.$2, isNot(contains('RF8N20ABCD')));
  });

  testWidgets('empty detector keeps the connect-a-device states', (
    tester,
  ) async {
    final detector = DeviceDetector();
    await tester.pumpWidget(_host(DeviceInfoCards(detector: detector)));
    await tester.pumpAndSettle();
    final context = tester.element(find.byType(DeviceInfoCards));
    final l10n = AppLocalizations.of(context);
    expect(find.text(l10n.deviceEmptyTitle), findsOneWidget);
    expect(find.text(l10n.deviceEmptyBody), findsOneWidget);
  });

  testWidgets('ring falls back to the current charge when wear is unavailable, '
      'and the sysfs error chip hides behind probe-covered tiles', (
    tester,
  ) async {
    final detector = DeviceDetector();
    detector.setTrustProbe(null);
    detector.rebuildForTest(
      adb: const [AdbDeviceLine(serial: 'RF8N20ABCD', state: 'device')],
    );
    await tester.pumpWidget(
      _host(
        DeviceInfoCards(
          detector: detector,
          statsProvider: const _ProbeCoveredProvider(),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final context = tester.element(find.byType(DeviceInfoCards));
    final l10n = AppLocalizations.of(context);

    // The ring shows the charge fallback with its explicit caption.
    expect(find.text(l10n.deviceRingCharge), findsOneWidget);
    expect(find.text('80%'), findsWidgets);
    // Battery tiles carry probe-sourced values — no «ошибка чтения» chip.
    expect(find.text(l10n.deviceChipError), findsNothing);
    expect(find.text(l10n.deviceRetry), findsNothing);
    expect(find.text('97'), findsWidgets); // cycles tile filled
  });

  testWidgets(
    'wear ring keeps its percent and no charge caption; empty battery data '
    'still surfaces the error chip',
    (tester) async {
      final detector = DeviceDetector();
      detector.setTrustProbe(null);
      // Case 1: measured wear exists — ring shows wear, no caption.
      detector.rebuildForTest(
        adb: const [AdbDeviceLine(serial: 'RF8N20ABCD', state: 'device')],
      );
      await tester.pumpWidget(
        _host(
          DeviceInfoCards(
            detector: detector,
            statsProvider: const _WearKnownProvider(),
          ),
        ),
      );
      await tester.pumpAndSettle();
      final context = tester.element(find.byType(DeviceInfoCards));
      final l10n = AppLocalizations.of(context);
      expect(find.text(l10n.deviceRingCharge), findsNothing);
      // Wear ring percent + the «Износ» row share the value.
      expect(find.text('5%'), findsNWidgets(2));

      // Case 2: no battery data at all — the chip and retry return.
      await tester.pumpWidget(
        _host(
          DeviceInfoCards(
            detector: detector,
            statsProvider: const _BatteryBlindProvider(),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text(l10n.deviceChipError), findsOneWidget);
      expect(find.text(l10n.deviceRetry), findsOneWidget);
      // The ring center «—» plus the empty summary tiles share the marker.
      expect(find.text('—'), findsWidgets);
    },
  );

  testWidgets('critical issue notice sits under the header and refreshes', (
    tester,
  ) async {
    _CountingProvider.calls = 0;
    final detector = DeviceDetector();
    detector.setTrustProbe(null);
    detector.rebuildForTest(
      adb: const [AdbDeviceLine(serial: 'RF8N20ABCD', state: 'unauthorized')],
    );
    await tester.pumpWidget(
      _host(
        DeviceInfoCards(
          detector: detector,
          statsProvider: const _CountingProvider(),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final context = tester.element(find.byType(DeviceInfoCards));
    final l10n = AppLocalizations.of(context);
    expect(find.byType(AppNotice), findsOneWidget);

    // The notice (with its refresh action) is ABOVE the first group card —
    // a dropped probe must not hide under the battery groups.
    final noticeTop = tester.getTopLeft(find.byType(AppNotice)).dy;
    final groupTop = tester.getTopLeft(find.text(l10n.deviceGroupGeneral)).dy;
    expect(noticeTop, lessThan(groupTop));

    // The notice carries its own «Обновить» action wired to a stats round.
    final refresh = find.descendant(
      of: find.byType(AppNotice),
      matching: find.text(l10n.deviceRefresh),
    );
    expect(refresh, findsOneWidget);
    final before = _CountingProvider.calls;
    await tester.tap(refresh);
    await tester.pumpAndSettle();
    expect(_CountingProvider.calls, greaterThan(before));
  });

  testWidgets('export actions are glass buttons on the heading row', (
    tester,
  ) async {
    final detector = DeviceDetector();
    detector.setTrustProbe(null);
    detector.rebuildForTest(
      adb: const [AdbDeviceLine(serial: 'RF8N20ABCD', state: 'unauthorized')],
    );
    await tester.pumpWidget(
      _host(
        DeviceInfoCards(
          detector: detector,
          statsProvider: const _StubProvider(),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final context = tester.element(find.byType(DeviceInfoCards));
    final l10n = AppLocalizations.of(context);
    // Both export actions render as glass surfaces, not bare TextButtons.
    expect(find.byType(GlassSurfaceButton), findsNWidgets(2));
    expect(find.text(l10n.deviceExportDiagnostics), findsOneWidget);
    expect(find.text(l10n.deviceExportJson), findsOneWidget);
    // The buttons share the heading line with the pane title, right of it,
    // at 1100 and 1400 px (at phone width the heading wraps by design).
    await tester.binding.setSurfaceSize(const Size(1400, 900));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    for (final width in const [1100.0, 1400.0]) {
      await tester.binding.setSurfaceSize(Size(width, 900));
      await tester.pumpAndSettle();
      final title = tester.getCenter(find.text(l10n.deviceSectionTitle));
      final button = tester.getCenter(find.text(l10n.deviceExportDiagnostics));
      expect(title.dy, closeTo(button.dy, 8), reason: 'width=$width');
      expect(button.dx, greaterThan(title.dx), reason: 'width=$width');
      final json = tester.getCenter(find.text(l10n.deviceExportJson));
      expect(json.dy, closeTo(button.dy, 1), reason: 'width=$width');
      expect(json.dx, greaterThan(button.dx), reason: 'width=$width');
    }
  });

  testWidgets('summary battery cards share one geometry', (tester) async {
    final detector = DeviceDetector();
    detector.setTrustProbe(null);
    detector.rebuildForTest(
      adb: const [AdbDeviceLine(serial: 'RF8N20ABCD', state: 'device')],
      attached: {
        '00008101-UDID': const UsbmuxdAttachment(
          deviceId: 1,
          serial: '00008101-UDID',
          usb: true,
        ),
      },
    );
    await tester.pumpWidget(
      _host(
        DeviceInfoCards(
          detector: detector,
          statsProvider: const _StubProvider(),
        ),
      ),
    );
    await tester.pumpAndSettle();
    // Two devices → two summary cards; both rings render at the same size
    // (the shared token, no per-card drift).
    final rings = find.byWidgetPredicate(
      (widget) => widget.runtimeType.toString() == '_BatteryHealthRing',
    );
    expect(rings, findsNWidgets(2));
    final sizes = tester
        .widgetList(rings)
        .map((widget) => (widget as dynamic).size as double)
        .toSet();
    expect(sizes, hasLength(1));
    // Both cards show the same tile set: every summary card carries the
    // «Циклы / Температура / Напряжение» rows, missing values as «—».
    final context = tester.element(find.byType(DeviceInfoCards));
    final l10n = AppLocalizations.of(context);
    final summarySections = find.byWidgetPredicate(
      (widget) =>
          widget is AppSection && widget.id.startsWith('device-summary'),
    );
    expect(
      find.descendant(
        of: summarySections,
        matching: find.text(l10n.deviceRowCycles),
      ),
      findsNWidgets(2),
    );
    expect(
      find.descendant(
        of: summarySections,
        matching: find.text(l10n.deviceRowTemperature),
      ),
      findsNWidgets(2),
    );
    expect(
      find.descendant(
        of: summarySections,
        matching: find.text(l10n.deviceRowVoltage),
      ),
      findsNWidgets(2),
    );
  });

  testWidgets('very wide window: groups in a row, firmware in the rail', (
    tester,
  ) async {
    final detector = DeviceDetector();
    detector.setTrustProbe(null);
    detector.rebuildForTest(
      adb: const [AdbDeviceLine(serial: 'RF8N20ABCD', state: 'device')],
    );
    await tester.binding.setSurfaceSize(const Size(1900, 1400));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(
      _host(
        DeviceInfoCards(
          detector: detector,
          statsProvider: const _StubProvider(),
          firmwareAside: const Text('firmware-rail-stub'),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final l10n = AppLocalizations.of(
      tester.element(find.byType(DeviceInfoCards)),
    );

    // The three groups of one device share one row: same vertical center.
    // Group sections are found by their [AppSection] title — plain text
    // finders would also match the summary header summaries.
    Finder groupTitle(String title) => find.byWidgetPredicate(
      (widget) => widget is AppSection && widget.title == title,
    );
    final general = tester.getTopLeft(groupTitle(l10n.deviceGroupGeneral));
    final battery = tester.getTopLeft(groupTitle(l10n.deviceGroupBattery));
    final memory = tester.getTopLeft(groupTitle(l10n.deviceGroupMemory));
    // Same top edge: the three sections sit side by side.
    expect(general.dy, closeTo(battery.dy, 0.5));
    expect(general.dy, closeTo(memory.dy, 0.5));
    expect(general.dx, lessThan(battery.dx));
    expect(battery.dx, lessThan(memory.dx));

    // The «Прошивка» pane lives in the right rail, to the right of the
    // summary, instead of stealing half the window.
    final firmware = tester.getCenter(find.text('firmware-rail-stub'));
    final ring = tester.getCenter(find.text(l10n.deviceSectionTitle));
    expect(firmware.dx, greaterThan(ring.dx));
  });

  testWidgets('narrow window keeps the stacked groups and summary strip', (
    tester,
  ) async {
    final detector = DeviceDetector();
    detector.setTrustProbe(null);
    detector.rebuildForTest(
      adb: const [AdbDeviceLine(serial: 'RF8N20ABCD', state: 'device')],
    );
    await tester.binding.setSurfaceSize(const Size(1100, 900));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(
      _host(
        DeviceInfoCards(
          detector: detector,
          statsProvider: const _StubProvider(),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final l10n = AppLocalizations.of(
      tester.element(find.byType(DeviceInfoCards)),
    );
    // Below the wide breakpoint the groups stack vertically.
    Finder groupTitle(String title) => find.byWidgetPredicate(
      (widget) => widget is AppSection && widget.title == title,
    );
    final general = tester.getTopLeft(groupTitle(l10n.deviceGroupGeneral));
    final battery = tester.getTopLeft(groupTitle(l10n.deviceGroupBattery));
    expect(general.dy, lessThan(battery.dy));
    expect(general.dx, closeTo(battery.dx, 0.5));
  });

  testWidgets('device layout keeps one geometry in all four glass modes', (
    tester,
  ) async {
    final detector = DeviceDetector();
    detector.setTrustProbe(null);
    detector.rebuildForTest(
      adb: const [AdbDeviceLine(serial: 'RF8N20ABCD', state: 'device')],
    );
    await tester.binding.setSurfaceSize(const Size(1900, 1200));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    Map<String, Rect>? baseline;
    for (final mode in LiquidGlassMode.values) {
      await tester.pumpWidget(
        _matrixHost(
          DeviceInfoCards(
            detector: detector,
            statsProvider: const _StubProvider(),
            firmwareAside: const Text('firmware-rail-stub'),
          ),
          locale: const Locale('ru'),
          dark: false,
          mode: mode,
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull, reason: 'mode ${mode.name}');
      final origin = tester.getTopLeft(find.byType(DeviceInfoCards));
      final rects = <String, Rect>{
        for (final section in tester.widgetList<AppSection>(
          find.byType(AppSection),
        ))
          section.id: tester.getRect(find.byWidget(section)).shift(-origin),
      };
      expect(rects.keys, isNotEmpty);
      baseline ??= rects;
      expect(rects, baseline, reason: 'mode ${mode.name} reflows the layout');
    }
  });

  testWidgets(
    'device layout fits RU/EN, light/dark at 390–1900 px without overflow',
    (tester) async {
      final detector = DeviceDetector();
      detector.setTrustProbe(null);
      detector.rebuildForTest(
        adb: const [AdbDeviceLine(serial: 'RF8N20ABCD', state: 'device')],
      );
      addTearDown(() => tester.binding.setSurfaceSize(null));
      for (final locale in const [Locale('ru'), Locale('en')]) {
        for (final dark in const [false, true]) {
          for (final width in const [390.0, 900.0, 1100.0, 1400.0, 1900.0]) {
            await tester.binding.setSurfaceSize(Size(width, 1200));
            await tester.pumpWidget(
              _matrixHost(
                DeviceInfoCards(
                  detector: detector,
                  statsProvider: const _StubProvider(),
                  firmwareAside: width >= 1400
                      ? const Text('firmware-rail-stub')
                      : null,
                ),
                locale: locale,
                dark: dark,
                mode: LiquidGlassMode.off,
              ),
            );
            await tester.pumpAndSettle();
            expect(
              tester.takeException(),
              isNull,
              reason: 'locale=${locale.languageCode} dark=$dark width=$width',
            );
          }
        }
      }
    },
  );

  test('rail layout decision: breakpoint and the Recovery/DFU exception', () {
    DeviceIdentity ios(DeviceMode mode) => DeviceIdentity(
      id: 'UDID',
      platform: DetectedPlatform.ios,
      mode: mode,
      connection: DeviceConnection.usb,
    );
    const android = DeviceIdentity(
      id: 'SERIAL',
      platform: DetectedPlatform.android,
      mode: DeviceMode.normal,
      connection: DeviceConnection.usb,
    );
    // Below the token breakpoint the classic two-pane split stays.
    expect(deviceUsesRailLayout(1399, const [android]), isFalse);
    expect(deviceUsesRailLayout(1400, const [android]), isTrue);
    expect(deviceUsesRailLayout(1900, const []), isTrue);
    // A normal iPhone still takes the rail; a Recovery/DFU iPhone keeps the
    // 50/50 split for the restore flow.
    expect(deviceUsesRailLayout(1900, [ios(DeviceMode.normal)]), isTrue);
    expect(deviceUsesRailLayout(1900, [ios(DeviceMode.recovery)]), isFalse);
    expect(deviceUsesRailLayout(1900, [ios(DeviceMode.dfu)]), isFalse);
  });
}

/// Matrix host: real glass-mode scope and theme, so every mode and language
/// renders through the same widgets the app uses.
Widget _matrixHost(
  Widget child, {
  required Locale locale,
  required bool dark,
  required LiquidGlassMode mode,
}) => LiquidGlassWidgets.wrap(
  brightnessResolver: Theme.maybeBrightnessOf,
  theme: const GlassThemeData.ios26(),
  child: MaterialApp(
    debugShowCheckedModeBanner: false,
    locale: locale,
    localizationsDelegates: AppLocalizations.localizationsDelegates,
    supportedLocales: LocaleController.supportedLocales,
    theme: ThemeData(
      useMaterial3: true,
      brightness: dark ? Brightness.dark : Brightness.light,
    ),
    home: Scaffold(
      body: GlassModeScope(
        mode: mode,
        child: SingleChildScrollView(child: child),
      ),
    ),
  ),
);

/// Battery data as the probe delivers it on a locked-down ROM: the adb
/// sysfs source failed (commandFailed), but cycles/temperature/voltage are
/// covered by the probe and wear is unknown (no measured capacities).
class _ProbeCoveredProvider implements DeviceProvider {
  const _ProbeCoveredProvider();

  @override
  Future<DeviceStats?> stats(DeviceIdentity device) async => const DeviceStats(
    batteryLevel: 80,
    batteryTemperatureC: 27.6,
    batteryVoltageMv: 4221,
    batteryCycles: 97,
    batteryCapacityMah: 5216,
    unavailable: {'sysfs': StatsUnavailableReason.commandFailed},
    provenance: {
      'batteryCycles': FieldProvenance('зонд батареи (BATTERY_PROBE)'),
    },
  );
}

/// Measured wear available: the ring shows wear, not the charge fallback.
class _WearKnownProvider implements DeviceProvider {
  const _WearKnownProvider();

  @override
  Future<DeviceStats?> stats(DeviceIdentity device) async => const DeviceStats(
    batteryLevel: 80,
    batteryWearPercent: 5,
    batteryTemperatureC: 27.6,
    batteryVoltageMv: 4221,
    batteryCycles: 97,
  );
}

/// No battery data and a failed source: chip + retry must stay visible.
class _BatteryBlindProvider implements DeviceProvider {
  const _BatteryBlindProvider();

  @override
  Future<DeviceStats?> stats(DeviceIdentity device) async => const DeviceStats(
    unavailable: {'sysfs': StatsUnavailableReason.commandFailed},
  );
}
