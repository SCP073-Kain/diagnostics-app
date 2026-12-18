import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:phone_intake_flutter/services/device/adb_source.dart';

void main() {
  group('AdbTrackDevicesClient.parseTrackDevices', () {
    test('parses states incl. no permissions text', () {
      final devices = AdbTrackDevicesClient.parseTrackDevices(
        'RF8N20ABCD\tdevice\nEMULATOR29\toffline\n'
        'G7AZCD123\tunauthorized\nABC123\tno permissions (user in plugdev); '
        'usb? will add udev rule\n',
      );
      expect(devices, hasLength(4));
      expect(devices[0].state, 'device');
      expect(devices[1].state, 'offline');
      expect(devices[2].state, 'unauthorized');
      expect(devices[3].state, startsWith('no permissions'));
    });

    test('ignores empty lines and garbage', () {
      expect(
        AdbTrackDevicesClient.parseTrackDevices('\n\nnot-a-tab\n'),
        isEmpty,
      );
    });
  });

  group('AdbTrackDevicesClient.parseDevicesLong', () {
    test('extracts model/product details', () {
      final devices = AdbTrackDevicesClient.parseDevicesLong(
        'List of devices attached\n'
        'RF8N20ABCD\tdevice usb:1-2 product:raven '
        'model:Pixel_6_Pro device:raven transport_id:1\n'
        'G7AZCD123\tunauthorized usb:1-3 transport_id:2\n',
      );
      expect(devices, hasLength(2));
      expect(devices[0].model, 'Pixel_6_Pro');
      expect(devices[0].details?['usb'], '1-2');
      expect(devices[0].state, 'device');
      expect(devices[1].model, isNull);
      expect(devices[1].state, 'unauthorized');
    });

    test('maskSerial hides the middle', () {
      expect(AdbDeviceLine.maskSerial('RF8N20ABCDXYZ'), 'RF8N••••DXYZ');
      expect(AdbDeviceLine.maskSerial('short'), '••••');
    });
  });

  group('AdbTrackDevicesClient frames', () {
    test('parses handshake + hex frames split across packets', () async {
      const payload = 'RF8N20ABCD\tdevice\nG7AZCD123\tunauthorized\n';
      final frame =
          '${payload.length.toRadixString(16).padLeft(4, '0')}'
          '$payload';

      final server = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
      addTearDown(server.close);
      final snapshots = <List<AdbDeviceLine>>[];
      final client = AdbTrackDevicesClient(
        port: server.port,
        onDevices: snapshots.add,
        onUnavailable: (_) {},
      );
      addTearDown(client.dispose);

      server.listen((socket) {
        socket.listen((request) {
          expect(String.fromCharCodes(request), '0012host:track-devices');
          socket.write('OKAY');
          // Split the first frame into two writes to exercise buffering.
          socket.write(frame.substring(0, 6));
          socket.write(frame.substring(6));
          socket.write('0013EMULATOR29\toffline\n');
        });
      });

      await client.connect();
      await Future<void>.delayed(const Duration(milliseconds: 50));
      expect(snapshots, hasLength(2));
      expect(snapshots[0], hasLength(2));
      expect(snapshots[0][1].state, 'unauthorized');
      expect(snapshots[1][0].serial, 'EMULATOR29');
    });
  });
}
