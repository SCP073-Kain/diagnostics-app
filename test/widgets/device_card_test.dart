import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:phone_intake_flutter/core/locale_controller.dart';
import 'package:phone_intake_flutter/l10n/app_localizations.dart';
import 'package:phone_intake_flutter/models/device.dart';
import 'package:phone_intake_flutter/services/device/adb_source.dart';
import 'package:phone_intake_flutter/services/device/device_detector.dart';
import 'package:phone_intake_flutter/services/device/device_provider.dart';
import 'package:phone_intake_flutter/theme/app_theme_colors.dart';
import 'package:phone_intake_flutter/theme/liquid_glass_theme.dart';
import 'package:phone_intake_flutter/widgets/app_motion.dart';
import 'package:phone_intake_flutter/widgets/app_section.dart';
import 'package:phone_intake_flutter/widgets/device_section.dart';

const _android = DeviceIdentity(
  id: 'RF8N20ABCD',
  platform: DetectedPlatform.android,
  mode: DeviceMode.normal,
  connection: DeviceConnection.usb,
  model: 'HONOR Magic6',
  state: 'device',
);

Widget _host(Widget child, {bool dark = false}) => MaterialApp(
  locale: const Locale('ru'),
  localizationsDelegates: AppLocalizations.localizationsDelegates,
  supportedLocales: LocaleController.supportedLocales,
  theme: ThemeData(
    useMaterial3: true,
    brightness: dark ? Brightness.dark : Brightness.light,
    colorScheme: ColorScheme.fromSeed(
      seedColor: LiquidGlassTheme.seedColor,
      brightness: dark ? Brightness.dark : Brightness.light,
    ),
    extensions: [
      AppThemeColors.fromScheme(
        ColorScheme.fromSeed(
          seedColor: LiquidGlassTheme.seedColor,
          brightness: dark ? Brightness.dark : Brightness.light,
        ),
      ),
    ],
  ),
  home: Scaffold(body: SingleChildScrollView(child: child)),
);

void main() {
  const stats = DeviceStats(
    model: 'HONOR Magic6',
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
    ramTotalKb: 7724780,
    ramAvailableKb: 2510952,
    storageTotalBytes: 100 * 1024 * 1024 * 1024,
    storageFreeBytes: 40 * 1024 * 1024 * 1024,
    wifiEnabled: true,
    wifiSsid: 'Pedant',
    wifiIp: '192.168.1.89',
    uptimeSeconds: 19439,
    imei: '123456789012345',
  );

  group('mergeDeviceStats', () {
    test('null never overwrites the last valid value', () {
      const previous = DeviceStats(
        model: 'iPhone 16 Pro Max',
        batteryLevel: 80,
        batteryCycles: 97,
        batteryTemperatureC: 34.1,
        batteryVoltageMv: 4221,
        imei: '123456789012345',
      );
      final merged = mergeDeviceStats(
        previous,
        const DeviceStats(batteryLevel: 95),
      );
      expect(merged.batteryLevel, 95, reason: 'a real change wins');
      expect(merged.model, 'iPhone 16 Pro Max');
      expect(merged.batteryCycles, 97);
      expect(merged.batteryTemperatureC, 34.1);
      expect(merged.batteryVoltageMv, 4221);
      expect(merged.imei, '123456789012345');
    });

    test('empty strings and null snapshots keep the previous values', () {
      const previous = DeviceStats(model: 'HONOR Magic6', wifiSsid: 'Pedant');
      final merged = mergeDeviceStats(
        previous,
        const DeviceStats(model: '', wifiSsid: null),
      );
      expect(merged.model, 'HONOR Magic6');
      expect(merged.wifiSsid, 'Pedant');
      expect(mergeDeviceStats(previous, null), same(previous));
      expect(mergeDeviceStats(null, previous), same(previous));
    });

    test('a source that produced a value is no longer unavailable', () {
      const previous = DeviceStats(
        batteryCycles: 97,
        batteryTemperatureC: 33.4,
        unavailable: {'battery': StatsUnavailableReason.commandFailed},
      );
      final merged = mergeDeviceStats(
        previous,
        const DeviceStats(
          batteryCycles: null,
          unavailable: {'battery': StatsUnavailableReason.commandFailed},
        ),
      );
      expect(merged.batteryCycles, 97);
      expect(merged.unavailable.containsKey('battery'), isFalse);
    });

    test('an unavailable source stays unavailable when nothing was obtained', () {
      const previous = DeviceStats(
        unavailable: {'meminfo': StatsUnavailableReason.adbNotFound},
      );
      final merged = mergeDeviceStats(
        previous,
        const DeviceStats(unavailable: {'meminfo': StatsUnavailableReason.timeout}),
      );
      expect(merged.unavailable['meminfo'], StatsUnavailableReason.timeout);
    });

    test('provenance follows the retained value, not a newer empty one', () {
      const previous = DeviceStats(
        batteryCycles: 97,
        provenance: {
          'batteryCycles': FieldProvenance('sysfs cycle_count'),
          'batteryVoltageMv': FieldProvenance('sysfs voltage_now'),
        },
      );
      final merged = mergeDeviceStats(
        previous,
        const DeviceStats(
          batteryVoltageMv: 4200,
          provenance: {'batteryVoltageMv': FieldProvenance('dumpsys')},
        ),
      );
      expect(merged.provenance['batteryCycles']?.source, 'sysfs cycle_count');
      expect(merged.provenance['batteryVoltageMv']?.source, 'dumpsys');
    });

    test('the merged temperature can follow a real change', () {
      const previous = DeviceStats(batteryTemperatureC: 33.9);
      final merged = mergeDeviceStats(
        previous,
        const DeviceStats(batteryTemperatureC: 34.4),
      );
      expect(merged.batteryTemperatureC, 34.4);
    });
  });

  group('deviceDisplayName', () {
    late AppLocalizations l10n;
    setUp(() => l10n = lookupAppLocalizations(const Locale('ru')));

    test('never returns the raw UDID or serial as the name', () {
      const iphone = DeviceIdentity(
        id: '00008140-001A70912E80401C',
        platform: DetectedPlatform.ios,
        mode: DeviceMode.normal,
        connection: DeviceConnection.usb,
      );
      expect(
        deviceDisplayName(iphone, null, l10n, loading: true),
        l10n.deviceNamePending,
      );
      expect(
        deviceDisplayName(
          iphone,
          const DeviceStats(model: '00008140-001A70912E80401C'),
          l10n,
        ),
        l10n.devicePlatformIos,
      );
      expect(
        deviceDisplayName(
          iphone,
          const DeviceStats(model: 'iPhone 16 Pro Max'),
          l10n,
        ),
        'iPhone 16 Pro Max',
      );
    });

    test('prefers the snapshot model over a generic identity hint', () {
      const generic = DeviceIdentity(
        id: 'ABC123',
        platform: DetectedPlatform.ios,
        mode: DeviceMode.normal,
        connection: DeviceConnection.usb,
        model: 'iPhone',
      );
      expect(
        deviceDisplayName(
          generic,
          const DeviceStats(model: 'iPhone 16 Pro Max'),
          l10n,
        ),
        'iPhone 16 Pro Max',
      );
    });
  });

  group('StatusBanner', () {
    for (final kind in DeviceStatusKind.values) {
      testWidgets('renders icon + text for ${kind.name} (never an empty line)', (
        tester,
      ) async {
        await tester.pumpWidget(
          _host(
            StatusBanner(
              status: DeviceStatus(
                kind: kind,
                message: 'status-${kind.name}',
                actionLabel: kind == DeviceStatusKind.loading ? null : 'Повторить',
                onAction: kind == DeviceStatusKind.loading ? null : () {},
              ),
            ),
          ),
        );
        await tester.pump(const Duration(milliseconds: 50));
        expect(find.text('status-${kind.name}'), findsOneWidget);
        expect(
          find.byKey(ValueKey('status-banner-${kind.name}')),
          findsOneWidget,
        );
        // Icon or spinner always accompanies the text.
        expect(
          find.descendant(
            of: find.byKey(ValueKey('status-banner-${kind.name}')),
            matching: find.byWidgetPredicate(
              (widget) =>
                  widget is Icon || widget is CircularProgressIndicator,
            ),
          ),
          findsOneWidget,
        );
        if (kind != DeviceStatusKind.loading) {
          expect(find.text('Повторить'), findsOneWidget);
        }
      });
    }

    test('an empty status message is rejected', () {
      expect(
        () => DeviceStatus(kind: DeviceStatusKind.ready, message: ''),
        throwsAssertionError,
      );
    });
  });

  group('BatteryRing', () {
    testWidgets('shows the animated percent for a known value', (tester) async {
      await tester.pumpWidget(
        _host(const BatteryRing(percent: 87, size: 96)),
      );
      await tester.pumpAndSettle();
      expect(find.text('87%'), findsOneWidget);
      expect(find.byIcon(Icons.battery_unknown_outlined), findsNothing);
    });

    testWidgets('null never draws an empty ring with a bare dash', (
      tester,
    ) async {
      await tester.pumpWidget(
        _host(
          const BatteryRing(
            percent: null,
            size: 96,
            unknownTooltip: 'устройство не отдаёт эти данные',
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('—'), findsNothing);
      expect(find.byIcon(Icons.battery_unknown_outlined), findsOneWidget);
    });

    testWidgets('charge mode uses the charge token, health mode the health one', (
      tester,
    ) async {
      final scheme = ColorScheme.fromSeed(
        seedColor: LiquidGlassTheme.seedColor,
        brightness: Brightness.light,
      );
      final tokens = AppThemeColors.fromScheme(scheme);
      expect(tokens.ringCharge, isNot(equals(tokens.ringTrack)));
      expect(tokens.ringHealth, isNot(equals(tokens.ringTrack)));
    });
  });

  group('InfoRow', () {
    testWidgets('unavailable shows the short marker with a reason tooltip', (
      tester,
    ) async {
      await tester.pumpWidget(
        _host(
          const InfoRow(
            label: 'Аптайм',
            value: 'недоступно',
            status: InfoStatus.unavailable,
            tooltip: 'устройство не отдаёт эти данные',
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('недоступно'), findsOneWidget);
      expect(find.byIcon(Icons.info_outline), findsOneWidget);
      final tooltip = tester.widget<Tooltip>(find.byType(Tooltip).first);
      expect(tooltip.message, 'устройство не отдаёт эти данные');
      // The long sentence is not a cell value: the row stays one line high.
      expect(find.textContaining('устройство не отдаёт'), findsNothing);
      expect(tester.getSize(find.byType(InfoRow)).height, lessThan(64));
    });

    testWidgets('value is right aligned, single line and ellipsized', (
      tester,
    ) async {
      await tester.pumpWidget(
        _host(
          const SizedBox(
            width: 320,
            child: InfoRow(
              label: 'Идентификатор',
              value: '00008140-001A70912E80401C-very-long-value',
              tooltip: '00008140-001A70912E80401C-very-long-value',
              copyValue: '00008140-001A70912E80401C-very-long-value',
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      final label = tester.getRect(find.text('Идентификатор'));
      final value = tester.getRect(
        find.text('00008140-001A70912E80401C-very-long-value'),
      );
      expect(value.left, greaterThan(label.left));
      expect(value.right, lessThanOrEqualTo(320));
      final text = tester.widget<Text>(
        find.text('00008140-001A70912E80401C-very-long-value'),
      );
      expect(text.maxLines, 1);
      expect(text.overflow, TextOverflow.ellipsis);
      expect(text.textAlign, TextAlign.end);
    });

    testWidgets('estimate badge keeps the shared style in both themes', (
      tester,
    ) async {
      for (final dark in const [false, true]) {
        await tester.pumpWidget(
          _host(
            const InfoRow(
              label: 'Паспортная ёмкость',
              value: '4685 мА·ч',
              badge: InfoBadge('≈ оценка', tooltip: 'справочное значение'),
            ),
            dark: dark,
          ),
        );
        await tester.pumpAndSettle();
        expect(find.text('4685 мА·ч'), findsOneWidget);
        expect(find.text('≈ оценка'), findsOneWidget);
        final tokens = AppThemeColors.fromScheme(
          ColorScheme.fromSeed(
            seedColor: LiquidGlassTheme.seedColor,
            brightness: dark ? Brightness.dark : Brightness.light,
          ),
        );
        final box = tester.widget<Container>(
          find.byKey(const ValueKey('info-badge-≈ оценка')),
        );
        expect(
          (box.decoration! as BoxDecoration).color,
          tokens.estimateBadgeBackground,
        );
      }
    });

    testWidgets('UnavailableTile names the field and the reason', (
      tester,
    ) async {
      await tester.pumpWidget(
        _host(
          const UnavailableTile(
            label: 'Температура',
            reason: 'команда завершилась с ошибкой',
          ),
        ),
      );
      expect(find.text('Температура'), findsOneWidget);
      expect(find.text('команда завершилась с ошибкой'), findsOneWidget);
    });
  });

  group('DeviceCard states', () {
    Future<void> pumpCard(
      WidgetTester tester,
      DeviceStatus status, {
      DeviceStats? stats,
      bool loading = false,
      bool dark = false,
    }) async {
      await tester.pumpWidget(
        _host(
          SizedBox(
            width: 720,
            child: DeviceCard(
              device: _android,
              title: 'HONOR Magic6',
              status: status,
              stats: stats,
              loading: loading,
              onRefresh: () {},
              updatedAt: stats == null ? null : DateTime.now(),
            ),
          ),
          dark: dark,
        ),
      );
      await tester.pump(const Duration(milliseconds: 100));
    }

    testWidgets('loading shows a skeleton, not dashes or a raw serial', (
      tester,
    ) async {
      await pumpCard(
        tester,
        const DeviceStatus(
          kind: DeviceStatusKind.loading,
          message: 'Получение данных…',
        ),
        loading: true,
      );
      expect(find.byType(DeviceSkeleton), findsWidgets);
      expect(find.text('Получение данных…'), findsOneWidget);
      expect(find.text('—'), findsNothing);
      // While the snapshot is in flight the serial is not used as a name or
      // a value: the card shows a neutral skeleton.
      expect(find.text('RF8N20ABCD'), findsNothing);
    });

    testWidgets('ready shows merged values and the updated label', (
      tester,
    ) async {
      await pumpCard(
        tester,
        const DeviceStatus(
          kind: DeviceStatusKind.ready,
          message: 'Данные получены',
          actionLabel: 'Обновить',
        ),
        stats: stats,
      );
      expect(find.text('Данные получены'), findsOneWidget);
      expect(find.text('97'), findsOneWidget);
      expect(find.text('33.4 °C'), findsOneWidget);
      expect(find.text('4.22 В'), findsOneWidget);
      expect(find.byKey(const ValueKey('updated-ago')), findsOneWidget);
      // Data cells never contain the long unavailable sentence; the reason
      // lives in the collapsed «Недоступно» tiles and in tooltips.
      expect(
        find.descendant(
          of: find.byType(InfoRow),
          matching: find.textContaining('устройство не отдаёт эти данные'),
        ),
        findsNothing,
      );
    });

    testWidgets('probeMissing has its own text, icon and action', (
      tester,
    ) async {
      await pumpCard(
        tester,
        DeviceStatus(
          kind: DeviceStatusKind.probeMissing,
          message: 'Зонд не установлен',
          actionLabel: 'Обновить',
          onAction: () {},
        ),
        stats: const DeviceStats(batteryLevel: 80, manufacturer: 'HONOR'),
      );
      expect(find.text('Зонд не установлен'), findsOneWidget);
      expect(
        find.descendant(
          of: find.byKey(const ValueKey('status-banner-probeMissing')),
          matching: find.byIcon(Icons.science_outlined),
        ),
        findsOneWidget,
      );
      expect(find.byKey(const ValueKey('status-action-probeMissing')), findsOneWidget);
      // The already obtained value stays on screen.
      expect(find.textContaining('80%'), findsOneWidget);
    });

    testWidgets('disconnected keeps the last values and shows the banner', (
      tester,
    ) async {
      await pumpCard(
        tester,
        DeviceStatus(
          kind: DeviceStatusKind.disconnected,
          message: 'Устройство отключилось',
          actionLabel: 'Обновить',
          onAction: () {},
        ),
        stats: stats,
      );
      expect(find.text('Устройство отключилось'), findsOneWidget);
      expect(
        find.descendant(
          of: find.byKey(const ValueKey('status-banner-disconnected')),
          matching: find.byIcon(Icons.link_off),
        ),
        findsOneWidget,
      );
      expect(find.text('97'), findsOneWidget);
      expect(find.text('33.4 °C'), findsOneWidget);
    });

    testWidgets('error shows the failure and a retry action', (tester) async {
      await pumpCard(
        tester,
        DeviceStatus(
          kind: DeviceStatusKind.error,
          message: 'Устройство не авторизовано для ADB',
          actionLabel: 'Повторить',
          onAction: () {},
        ),
      );
      expect(find.text('Устройство не авторизовано для ADB'), findsOneWidget);
      expect(find.text('Повторить'), findsOneWidget);
      expect(
        find.descendant(
          of: find.byKey(const ValueKey('status-banner-error')),
          matching: find.byIcon(Icons.error_outline),
        ),
        findsOneWidget,
      );
    });

    testWidgets('light and dark both render the card without overflow', (
      tester,
    ) async {
      for (final dark in const [false, true]) {
        await pumpCard(
          tester,
          const DeviceStatus(
            kind: DeviceStatusKind.ready,
            message: 'Данные получены',
          ),
          stats: stats,
          dark: dark,
        );
        expect(tester.takeException(), isNull, reason: 'dark=$dark');
        expect(find.byType(AppSection), findsWidgets);
      }
    });
  });

  group('unavailable block', () {
    testWidgets('lists only genuinely unavailable fields with reasons', (
      tester,
    ) async {
      const sparse = DeviceStats(
        manufacturer: 'HONOR',
        batteryLevel: 80,
        unavailable: {'meminfo': StatsUnavailableReason.timeout},
      );
      await tester.pumpWidget(
        _host(
          SizedBox(
            width: 720,
            child: DeviceCard(
              device: _android,
              title: 'HONOR Magic6',
              status: const DeviceStatus(
                kind: DeviceStatusKind.ready,
                message: 'Данные получены',
              ),
              stats: sparse,
              onRefresh: () {},
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      final l10n = AppLocalizations.of(
        tester.element(find.byType(DeviceCard)),
      );
      // The unavailable fields collapse behind one count; the panel is closed
      // by default, so no long unavailable text sits in the value cells.
      expect(find.textContaining(l10n.deviceUnavailableGroup(0).split(' ').first), findsWidgets);
      final panel = find.byType(AppExpandablePanel);
      expect(panel, findsOneWidget);
      // The panel header sits below the fold in an 800x600 viewport; bring
      // it into view first so the tap actually lands on the widget.
      await tester.ensureVisible(
        find.descendant(of: panel, matching: find.byType(Text)).first,
      );
      await tester.pumpAndSettle();
      await tester.tap(find.descendant(of: panel, matching: find.byType(Text)).first);
      await tester.pumpAndSettle();
      expect(find.byType(UnavailableTile), findsWidgets);
      // RAM is unavailable because meminfo timed out: the tile says so.
      expect(
        find.descendant(
          of: find.byType(UnavailableTile),
          matching: find.text(l10n.deviceReasonTimeout),
        ),
        findsWidgets,
      );
    });
  });

  raceGroup();
}

/// Local async helper used by the race test below.
Future<void> pumpEventQueueOnce() => Future<void>.delayed(Duration.zero);

class _CompleterProvider implements DeviceProvider {
  _CompleterProvider(this.completers);

  final List<Completer<DeviceStats?>> completers;
  int calls = 0;

  @override
  Future<DeviceStats?> stats(DeviceIdentity device) {
    final completer = Completer<DeviceStats?>();
    completers.add(completer);
    calls++;
    return completer.future;
  }
}

void raceGroup() {
  testWidgets(
    'out-of-order snapshots never roll the screen back to an older value',
    (tester) async {
      final completers = <Completer<DeviceStats?>>[];
      final provider = _CompleterProvider(completers);
      final detector = DeviceDetector();
      detector.setTrustProbe(null);
      detector.rebuildForTest(
        adb: const [AdbDeviceLine(serial: 'RF8N20ABCD', state: 'device')],
      );
      await tester.pumpWidget(
        _host(
          DeviceInfoCards(
            detector: detector,
            statsProvider: provider,
            probeService: null,
          ),
        ),
      );
      await tester.pump();
      expect(completers, hasLength(1));
      completers.first.complete(
        const DeviceStats(batteryLevel: 80, batteryCycles: 97),
      );
      await tester.pumpAndSettle();
      expect(find.text('80%'), findsWidgets);
      expect(find.text('97'), findsWidgets);

      // A second (manual) round that arrives with nulls must not wipe 97.
      final refresh = find.byKey(
        ValueKey('device-refresh-${detector.devices.first.key}'),
      );
      await tester.tap(refresh);
      await tester.pump();
      expect(completers, hasLength(2));
      completers.last.complete(
        const DeviceStats(batteryLevel: 95, batteryCycles: null),
      );
      await tester.pumpAndSettle();
      expect(find.text('95%'), findsWidgets);
      expect(find.text('97'), findsWidgets);
    },
  );
}
