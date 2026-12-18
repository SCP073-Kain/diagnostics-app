import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:phone_intake_flutter/core/locale_controller.dart';
import 'package:phone_intake_flutter/l10n/app_localizations.dart';
import 'package:phone_intake_flutter/services/device/adb_source.dart';import 'package:phone_intake_flutter/services/device/device_detector.dart';
import 'package:phone_intake_flutter/services/device/irecovery_source.dart';
import 'package:phone_intake_flutter/services/device/usb_ids.dart';
import 'package:phone_intake_flutter/services/device/usbmuxd_source.dart';
import 'package:phone_intake_flutter/widgets/app_notice.dart';
import 'package:phone_intake_flutter/widgets/device_section.dart';

Widget _host(Widget child) => MaterialApp(
  locale: const Locale('ru'),
  localizationsDelegates: AppLocalizations.localizationsDelegates,
  supportedLocales: LocaleController.supportedLocales,
  home: Scaffold(body: SingleChildScrollView(child: child)),
);

void main() {
  testWidgets('device cards render for emulated devices', (tester) async {
    final detector = DeviceDetector();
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

    await tester.pumpWidget(_host(DeviceInfoCards(detector: detector)));
    await tester.pumpAndSettle();
    final context = tester.element(find.byType(DeviceInfoCards));
    final l10n = AppLocalizations.of(context);

    // Two cards: Android with the confirm-debugging notice and an iPhone
    // whose model is «недоступно» (no lockdown details in stage C).
    expect(find.text(l10n.deviceIssueUnauthorized), findsOneWidget);
    expect(find.text('RF8N20ABCD'), findsOneWidget);
    expect(find.text(l10n.devicePlatformIos), findsOneWidget);
    expect(find.text(l10n.deviceModeNormal), findsNWidgets(2));
    expect(find.text(l10n.deviceUnavailable), findsNWidgets(4));
    expect(find.byType(AppNotice), findsOneWidget);
  });

  testWidgets('firmware pane reflects recovery and dfu modes', (tester) async {
    final detector = DeviceDetector();
    detector.rebuildForTest(
      usb: const [UsbDeviceInfo(vid: 0x05ac, pid: 0x1281)],
      recovery: const IrecoveryInfo(
        fields: {'ECID': '001A3B', 'IPHONE MODEL': 'D221AP'},
      ),
    );
    await tester.pumpWidget(_host(DeviceFirmwarePane(detector: detector)));
    await tester.pumpAndSettle();
    expect(find.byType(AppNotice), findsOneWidget);
    expect(find.textContaining('Recovery'), findsOneWidget);
    expect(find.textContaining('D221AP'), findsOneWidget);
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
}
