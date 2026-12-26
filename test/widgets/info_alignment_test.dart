import 'package:flutter_test/flutter_test.dart';
import 'package:phone_intake_flutter/core/locale_controller.dart';
import 'package:phone_intake_flutter/l10n/app_localizations.dart';
import 'package:phone_intake_flutter/models/device.dart';
import 'package:phone_intake_flutter/services/device/android_monitor_service.dart';
import 'package:phone_intake_flutter/theme/app_theme_colors.dart';
import 'package:phone_intake_flutter/theme/liquid_glass_theme.dart';
import 'package:phone_intake_flutter/widgets/device/device_card.dart';
import 'package:phone_intake_flutter/widgets/device/status_banner.dart';
import 'package:phone_intake_flutter/widgets/device/hardware_monitor_panel.dart';
import 'package:phone_intake_flutter/widgets/device/info_row.dart';
import 'package:material_ui/material_ui.dart';

Widget _host(Widget child) => MaterialApp(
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
  home: Scaffold(body: child),
);

void main() {
  testWidgets(
    'InfoRow values share one right edge with and without copy icon, narrow and wide',
    (tester) async {
      for (final width in [320.0, 760.0]) {
        await tester.pumpWidget(
          _host(
            SizedBox(
              width: width,
              child: const Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  InfoRow(
                    label: 'Р—Р°СЂСЏРґРєР°',
                    value: 'РѕС‚ РёСЃС‚РѕС‡РЅРёРєР° РїРёС‚Р°РЅРёСЏ',
                  ),
                  InfoRow(label: 'Р¦РёРєР»С‹', value: '98', copyValue: '98'),
                  InfoRow(label: 'РўРѕРє', value: '0 РјРђ'),
                ],
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        final r1 = tester.getRect(
          find.text('РѕС‚ РёСЃС‚РѕС‡РЅРёРєР° РїРёС‚Р°РЅРёСЏ'),
        );
        final r2 = tester.getRect(find.text('98'));
        final r3 = tester.getRect(find.text('0 РјРђ'));
        expect(
          (r1.right - r2.right).abs(),
          lessThan(1.0),
          reason: 'width $width',
        );
        expect(
          (r1.right - r3.right).abs(),
          lessThan(1.0),
          reason: 'width $width',
        );
        expect(tester.takeException(), isNull);
      }
    },
  );

  testWidgets(
    'wide sensors card splits into separated mini-tables with divider',
    (tester) async {
      tester.view.physicalSize = const Size(1200, 1600);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);

      final sample = AndroidMonitorSample(
        capturedAt: DateTime(2026),
        cpuPercent: 20,
        sensors: [
          for (var i = 0; i < 8; i++)
            DeviceTemperatureSensor(name: 'S$i', celsius: 30.0 + i, type: i),
        ],
      );

      await tester.pumpWidget(
        _host(
          SizedBox(
            width: 1000,
            child: HardwareMonitorPanel(
              device: const DeviceIdentity(
                id: 'SER1',
                platform: DetectedPlatform.android,
                mode: DeviceMode.normal,
                connection: DeviceConnection.usb,
                state: 'device',
              ),
              monitorService: _StaticMon(sample),
              pollInterval: const Duration(minutes: 5),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byKey(const ValueKey('sensors-two-columns')), findsOneWidget);
      expect(
        find.descendant(
          of: find.byKey(const ValueKey('sensors-two-columns')),
          matching: find.byType(VerticalDivider),
        ),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'card groups show pills, battery accent and wrap-friendly rows on narrow',
    (tester) async {
      tester.view.physicalSize = const Size(390, 2200);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);

      const device = DeviceIdentity(
        id: 'AE3UVB6311002931',
        platform: DetectedPlatform.android,
        mode: DeviceMode.normal,
        connection: DeviceConnection.usb,
        state: 'device',
      );
      const stats = DeviceStats(
        manufacturer: 'HONOR',
        batteryLevel: 80,
        batteryHealth: 'good',
        batteryCycles: 98,
        charging: true,
        ramTotalKb: 7724780,
        ramAvailableKb: 2202009,
        storageTotalBytes: 256000000000,
        storageFreeBytes: 107000000000,
        wifiSsid: 'Dio',
        wifiIp: '192.168.10.161',
      );
      await tester.pumpWidget(
        _host(
          SingleChildScrollView(
            child: DeviceCard(
              device: device,
              title: 'LNA-NX1',
              status: const DeviceStatus(
                kind: DeviceStatusKind.ready,
                message: 'Данные получены',
              ),
              stats: stats,
              onRefresh: () {},
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Исправна'), findsOneWidget);
      expect(find.text('device'), findsWidgets);
      expect(find.text('80%'), findsWidgets);
      for (final label in ['свободно 2.1 ГБ', '192.168.10.161']) {
        final widget = tester.widget<Text>(find.textContaining(label).first);
        expect(widget.overflow != TextOverflow.ellipsis, isTrue);
      }
      expect(tester.takeException(), isNull);
    },
  );
}

class _StaticMon extends AndroidMonitorService {
  _StaticMon(this.s);
  final AndroidMonitorSample s;
  @override
  Future<AndroidMonitorSample?> sample(DeviceIdentity device) async => s;
}
