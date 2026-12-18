import 'package:flutter_test/flutter_test.dart';
import 'package:phone_intake_flutter/services/device/irecovery_source.dart';
import 'package:phone_intake_flutter/services/device/usb_enumerator.dart';
import 'package:phone_intake_flutter/services/device/usb_ids.dart';

void main() {
  group('UsbEnumerator.parseSystemProfiler (macOS)', () {
    test('walks the nested item tree, decimal ids', () {
      const fixture = '''
{
  "SPUSBDataType": [
    {
      "_name": "USB31Bus",
      "_items": [
        {
          "_name": "Apple T2 Controller",
          "idVendor": 1452,
          "idProduct": 8312,
          "serial_num": "C02XYZ"
        },
        {
          "_name": "iPhone",
          "idVendor": 1452,
          "idProduct": 4776,
          "serial_num": "00008101-000A2D3E1AF9002A"
        },
        {
          "_name": "Keyboard Hub",
          "_items": [
            {
              "_name": "Apple Keyboard",
              "idVendor": 1452,
              "idProduct": 591
            }
          ]
        }
      ]
    }
  ]
}
''';
      final devices = UsbEnumerator.parseSystemProfiler(fixture);
      expect(devices, hasLength(3));
      expect(devices[0].vid, 0x05ac);
      // idProduct 8312 decimal = 0x2078 (T2, not a phone).
      expect(devices[0].pid, 8312);
      expect(hintFor(devices[1]), UsbHint.applePhoneCandidate);
      expect(devices[1].serial, '00008101-000A2D3E1AF9002A');
      expect(hintFor(devices[2]), UsbHint.appleAccessory);
    });

    test('empty/garbage input degrades to empty list', () {
      expect(UsbEnumerator.parseSystemProfiler(null), isEmpty);
      expect(UsbEnumerator.parseSystemProfiler('not json'), isEmpty);
    });
  });

  group('UsbEnumerator.parseLsusb (Linux)', () {
    test('parses vid:pid hex lines', () {
      const fixture = '''
Bus 001 Device 004: ID 18d1:4ee7 Google Inc. Pixel
Bus 001 Device 002: ID 8087:0024 Intel Corp. Integrated Rate Matching Hub
Bus 001 Device 006: ID 05ac:1281 Apple, Inc.
''';
      final devices = UsbEnumerator.parseLsusb(fixture);
      expect(devices, hasLength(3));
      expect(devices[0].vid, 0x18d1);
      expect(devices[0].pid, 0x4ee7);
      expect(hintFor(devices[0]), UsbHint.androidVendor);
      expect(hintFor(devices[2]), UsbHint.appleRecovery);
    });
  });

  group('UsbEnumerator.parsePowerShellPnp (Windows)', () {
    test('parses DeviceID registry strings, dedups interfaces', () {
      const fixture = '''
USB\\VID_18D1&PID_4EE7\\RF8N20ABCD
USB\\VID_18D1&PID_4EE7&MI_00\\RF8N20ABCD
USB\\VID_05AC&PID_1281\\CPID8015
''';
      final devices = UsbEnumerator.parsePowerShellPnp(fixture);
      expect(devices, hasLength(2));
      expect(devices[0].vid, 0x18d1);
      expect(devices[0].pid, 0x4ee7);
      expect(devices[0].serial, 'RF8N20ABCD');
      expect(hintFor(devices[1]), UsbHint.appleRecovery);
    });
  });

  group('IrecoveryInfo.parse', () {
    test('parses key/value lines for recovery and dfu', () {
      const recovery = '''
CPID: 8015
BDID: 6
ECID: 001A3BCDEF012345
IPHONE MODEL: D221AP
SECURITY MODE: production
''';
      final info = IrecoveryInfo.parse(recovery);
      expect(info, isNotNull);
      expect(info!.ecid, '001A3BCDEF012345');
      expect(info.model, 'D221AP');

      const dfu = 'CPID: 8010\nECID: 000DEADBEEF\n';
      expect(IrecoveryInfo.parse(dfu)!.model, isNull);
    });

    test('garbage returns null', () {
      expect(IrecoveryInfo.parse(null), isNull);
      expect(IrecoveryInfo.parse('\n\n'), isNull);
      expect(IrecoveryInfo.parse('no colons here'), isNull);
    });
  });
}
