import 'package:flutter_test/flutter_test.dart';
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
import 'package:phone_intake_flutter/widgets/app_notice.dart';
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

Widget _host(Widget child) => MaterialApp(
  locale: const Locale('ru'),
  localizationsDelegates: AppLocalizations.localizationsDelegates,
  supportedLocales: LocaleController.supportedLocales,
  home: Scaffold(body: SingleChildScrollView(child: child)),
);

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
      adb: const [
        AdbDeviceLine(serial: 'RF8N20ABCD', state: 'unauthorized'),
      ],
    );
    await tester.pumpWidget(
      _host(DeviceInfoCards(
        detector: detector,
        statsProvider: const _AdbMissingProvider(),
      )),
    );
    await tester.pumpAndSettle();
    final context = tester.element(find.byType(DeviceInfoCards));
    final l10n = AppLocalizations.of(context);
    // «недоступно · adb не найден в приложении» on every statistics row
    // (11 after the battery/memory regroup; the identification rows use the
    // «—» placeholder instead).
    expect(
      find.text(
        '${l10n.deviceUnavailable} · ${l10n.deviceReasonAdbNotFound}',
      ),
      findsNWidgets(10),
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
      adb: const [
        AdbDeviceLine(serial: 'RF8N20ABCD', state: 'unauthorized'),
      ],
    );
    final saved = <(String, String)>[];
    await tester.pumpWidget(
      _host(DeviceInfoCards(
        detector: detector,
        statsProvider: const _StubProvider(),
      )),
    );
    await tester.pumpAndSettle();
    // Replace the default button with an injected save callback: rebuild the
    // widget tree with the same detector and the test double.
    await tester.pumpWidget(
      _host(DeviceInfoCards(
        detector: detector,
        statsProvider: const _StubProvider(),
        exportSave: (fileName, content) async {
          saved.add((fileName, content));
          return '/tmp/report.txt';
        },
      )),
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

  testWidgets(
    'ring falls back to the current charge when wear is unavailable, '
    'and the sysfs error chip hides behind probe-covered tiles',
    (tester) async {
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
    },
  );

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
}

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
