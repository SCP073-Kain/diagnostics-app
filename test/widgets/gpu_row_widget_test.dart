import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:phone_intake_flutter/core/locale_controller.dart';
import 'package:phone_intake_flutter/l10n/app_localizations.dart';
import 'package:phone_intake_flutter/models/device.dart';
import 'package:phone_intake_flutter/models/gpu_load.dart';
import 'package:phone_intake_flutter/theme/app_theme_colors.dart';
import 'package:phone_intake_flutter/theme/liquid_glass_theme.dart';
import 'package:phone_intake_flutter/widgets/app_motion.dart';
import 'package:phone_intake_flutter/widgets/device/device_card.dart';
import 'package:phone_intake_flutter/widgets/device/status_banner.dart';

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
  home: Scaffold(body: SingleChildScrollView(child: child)),
);

void main() {
  const device = DeviceIdentity(
    id: 'SER1',
    platform: DetectedPlatform.android,
    mode: DeviceMode.normal,
    connection: DeviceConnection.usb,
    state: 'device',
  );

  DeviceCard card(GpuLoadReading gpu) => DeviceCard(
    device: device,
    title: 'LNA-NX1',
    status: const DeviceStatus(
      kind: DeviceStatusKind.ready,
      message: 'Данные получены',
    ),
    stats: DeviceStats(
      batteryLevel: 80,
      ramTotalKb: 7724780,
      ramAvailableKb: 2000000,
      gpuReading: gpu,
    ),
    onRefresh: () {},
  );

  testWidgets('frequency kind renders Частота GPU with note and muted source', (
    tester,
  ) async {
    await tester.pumpWidget(
      _host(
        card(
          GpuLoadReading(
            kind: GpuLoadKind.frequency,
            value: 385,
            source: 'perfetto:power/gpu_frequency',
            reason: 'нагрузка недоступна',
            timestamp: DateTime(2026),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Частота GPU: 385 МГц'), findsOneWidget);
    expect(find.text('нагрузка недоступна'), findsOneWidget);
    expect(find.text('perfetto:power/gpu_frequency'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('utilization kind renders Загрузка GPU with source', (
    tester,
  ) async {
    await tester.pumpWidget(
      _host(
        card(
          GpuLoadReading(
            kind: GpuLoadKind.utilization,
            value: 42,
            source: 'sysfs:mali:/sys/class/misc/mali0/device/utilization',
            timestamp: DateTime(2026),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Загрузка GPU: 42%'), findsOneWidget);
    expect(find.textContaining('sysfs:mali'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('unavailable GPU row goes into Недоступно block with reason', (
    tester,
  ) async {
    await tester.pumpWidget(
      _host(
        card(
          GpuLoadReading(
            kind: GpuLoadKind.unavailable,
            value: null,
            source: 'unavailable',
            reason: 'Permission denied (mali sysfs); нет события',
            timestamp: DateTime(2026),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final panel = find.byType(AppExpandablePanel);
    await tester.ensureVisible(panel);
    await tester.pumpAndSettle();
    await tester.tap(
      find.descendant(of: panel, matching: find.byType(Text)).first,
    );
    await tester.pumpAndSettle();
    expect(find.text('GPU'), findsWidgets);
    expect(find.textContaining('Permission denied'), findsWidgets);
    expect(tester.takeException(), isNull);
  });
}
