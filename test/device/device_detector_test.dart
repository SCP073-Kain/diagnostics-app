import 'package:flutter_test/flutter_test.dart';
import 'package:phone_intake_flutter/models/device.dart';
import 'package:phone_intake_flutter/services/device/adb_source.dart';
import 'package:phone_intake_flutter/services/device/device_detector.dart';
import 'package:phone_intake_flutter/services/device/irecovery_source.dart';
import 'package:phone_intake_flutter/services/device/usb_ids.dart';
import 'package:phone_intake_flutter/services/device/usbmuxd_source.dart';

DeviceDetector detector() => DeviceDetector();

void main() {
  group('DeviceDetector cross-matching (emulated USB events)', () {
    test('Android authorized: full card, no issue', () {
      final d = detector();
      d.rebuildForTest(
        adb: [
          const AdbDeviceLine(
            serial: 'RF8N20ABCD',
            state: 'device',
            details: {'model': 'Pixel_6_Pro'},
          ),
        ],
        usb: const [
          UsbDeviceInfo(vid: 0x18d1, pid: 0x4ee7, serial: 'RF8N20ABCD'),
        ],
      );
      expect(d.devices, hasLength(1));
      final device = d.devices.single;
      expect(device.platform, DetectedPlatform.android);
      expect(device.mode, DeviceMode.normal);
      expect(device.issue, isNull);
      expect(device.model, 'Pixel_6_Pro');
      expect(device.id, 'RF8N20ABCD');
    });

    test('Android unauthorized → confirm-debugging hint', () {
      final d = detector();
      d.rebuildForTest(
        adb: const [AdbDeviceLine(serial: 'G7AZCD123', state: 'unauthorized')],
      );
      expect(d.devices.single.issue, DeviceIssue.androidUnauthorized);
    });

    test('Android no permissions (Linux) → udev hint', () {
      final d = detector();
      d.rebuildForTest(
        adb: const [
          AdbDeviceLine(serial: 'ABC123', state: 'no permissions (plugdev)'),
        ],
      );
      expect(d.devices.single.issue, DeviceIssue.androidNoPermissions);
      expect(d.devices.single.state, startsWith('no permissions'));
    });

    test('Android on USB but adb silent → debugging-off hint', () {
      final d = detector();
      d.rebuildForTest(
        usb: const [UsbDeviceInfo(vid: 0x2717, pid: 0x6813, serial: 'XIAO1')],
      );
      final device = d.devices.single;
      expect(device.platform, DetectedPlatform.android);
      expect(device.issue, DeviceIssue.androidDebuggingDisabled);
      expect(device.id, 'XIAO1');
    });

    test('adb binary missing + android on USB → tools-missing hint', () {
      final d = detector();
      d.rebuildForTest(
        adbAvailable: false,
        usb: const [UsbDeviceInfo(vid: 0x18d1, pid: 0x4ee7)],
      );
      expect(d.devices.single.issue, DeviceIssue.toolsMissing);
    });

    test('iPhone normal over usbmuxd (usb and wifi)', () {
      final d = detector();
      d.rebuildForTest(
        attached: {
          '00008101-UDID': const UsbmuxdAttachment(
            deviceId: 3,
            serial: '00008101-UDID',
            usb: true,
          ),
          '00008102-NET': const UsbmuxdAttachment(
            deviceId: 4,
            serial: '00008102-NET',
            usb: false,
          ),
        },
      );
      expect(d.devices, hasLength(2));
      expect(d.devices[0].connection, DeviceConnection.usb);
      expect(d.devices[1].connection, DeviceConnection.wifi);
      expect(
        d.devices.every((device) => device.mode == DeviceMode.normal),
        isTrue,
      );
    });

    test('iPhone recovery: Apple recovery PID + irecovery answer', () {
      final d = detector();
      d.rebuildForTest(
        usb: const [
          UsbDeviceInfo(vid: 0x05ac, pid: 0x1281, serial: 'CPID8015'),
        ],
        recovery: const IrecoveryInfo(
          fields: {'ECID': '001A3B', 'IPHONE MODEL': 'D221AP'},
        ),
      );
      final device = d.devices.single;
      expect(device.platform, DetectedPlatform.ios);
      expect(device.mode, DeviceMode.recovery);
      expect(device.model, 'D221AP');
      expect(device.id, 'CPID8015');
    });

    test('iPhone DFU: PID 0x1227 → dfu mode', () {
      final d = detector();
      d.rebuildForTest(
        usb: const [UsbDeviceInfo(vid: 0x05ac, pid: 0x1227)],
        recovery: const IrecoveryInfo(fields: {'ECID': 'ECID1'}),
      );
      expect(d.devices.single.mode, DeviceMode.dfu);
    });

    test('Apple keyboard is never shown as an iPhone', () {
      final d = detector();
      d.rebuildForTest(
        usb: const [UsbDeviceInfo(vid: 0x05ac, pid: 0x024f, serial: 'KB1')],
      );
      expect(d.devices, isEmpty);
    });

    test('Apple normal-mode PID without usbmuxd is not confirmed', () {
      final d = detector();
      d.rebuildForTest(usb: const [UsbDeviceInfo(vid: 0x05ac, pid: 0x12a8)]);
      expect(d.devices, isEmpty);
    });

    test('offline adb state stays visible with raw state', () {
      final d = detector();
      d.rebuildForTest(
        adb: const [AdbDeviceLine(serial: 'S1', state: 'offline')],
      );
      final device = d.devices.single;
      expect(device.issue, isNull);
      expect(device.state, 'offline');
    });

    test('multiple devices: one card each, android first, stable ids', () {
      final d = detector();
      d.rebuildForTest(
        adb: const [AdbDeviceLine(serial: 'AND1', state: 'device')],
        attached: {
          'UDID1': const UsbmuxdAttachment(
            deviceId: 1,
            serial: 'UDID1',
            usb: true,
          ),
        },
        usb: const [UsbDeviceInfo(vid: 0x05ac, pid: 0x1281)],
        recovery: const IrecoveryInfo(fields: {'ECID': 'EC'}),
      );
      expect(d.devices, hasLength(3));
      expect(d.devices.map((device) => device.platform).toList(), [
        DetectedPlatform.android,
        DetectedPlatform.ios,
        DetectedPlatform.ios,
      ]);
    });

    test('notifyListeners fires only when the snapshot changes', () {
      final d = detector();
      var notified = 0;
      d.addListener(() => notified++);
      const same = AdbDeviceLine(serial: 'S1', state: 'device');
      d.rebuildForTest(adb: [same]);
      d.rebuildForTest(adb: [same]);
      expect(notified, 1);
    });

    test('untrusted iPhone gets the trust hint after the probe', () async {
      final d = detector();
      d.setTrustProbe(
        (udid, {required network}) async => udid.contains('BAD') ? false : true,
      );
      d.rebuildForTest(
        attached: {
          'BAD-UDID': const UsbmuxdAttachment(
            deviceId: 1,
            serial: 'BAD-UDID',
            usb: true,
          ),
          'OK-UDID': const UsbmuxdAttachment(
            deviceId: 2,
            serial: 'OK-UDID',
            usb: true,
          ),
        },
      );
      // The probe verdict lands in a follow-up rebuild.
      await Future<void>.delayed(const Duration(milliseconds: 10));
      final untrusted = d.devices.firstWhere(
        (device) => device.id == 'BAD-UDID',
      );
      final trusted = d.devices.firstWhere((device) => device.id == 'OK-UDID');
      expect(untrusted.issue, DeviceIssue.iosTrustRequired);
      expect(trusted.issue, isNull);
    });

    test('Wi-Fi-paired iPhone without a USB attachment is detected', () async {
      final d = detector();
      final probedNetwork = <bool>[];
      d.setTrustProbe((udid, {required network}) async {
        probedNetwork.add(network);
        return true;
      });
      d.rebuildForTest(
        networkDevices: {
          // usbmuxd-style attachment records (usb: false) come from the
          // `idevice_id -n` lookup.
          '00008140-WIFI': const UsbmuxdAttachment(
            deviceId: -1,
            serial: '00008140-WIFI',
            usb: false,
          ),
        },
      );
      await Future<void>.delayed(const Duration(milliseconds: 10));
      final card = d.devices.firstWhere(
        (device) => device.id == '00008140-WIFI',
      );
      expect(card.platform, DetectedPlatform.ios);
      expect(card.connection, DeviceConnection.wifi);
      expect(card.issue, isNull); // probe answered: trusted
      expect(probedNetwork, [true]); // lockdown probe uses the network flag
    });

    test('a USB attachment outranks the Wi-Fi entry for the same UDID', () {
      final d = detector();
      d.rebuildForTest(
        attached: {
          'SAME-UDID': const UsbmuxdAttachment(
            deviceId: 3,
            serial: 'SAME-UDID',
            usb: true,
          ),
        },
        networkDevices: {
          'SAME-UDID': const UsbmuxdAttachment(
            deviceId: -1,
            serial: 'SAME-UDID',
            usb: false,
          ),
        },
      );
      final card = d.devices.singleWhere((device) => device.id == 'SAME-UDID');
      expect(card.connection, DeviceConnection.usb);
    });
  });
}
