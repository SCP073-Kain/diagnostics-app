import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:phone_intake_flutter/services/device/bplist.dart';
import 'package:phone_intake_flutter/services/device/usbmuxd_source.dart';

void main() {
  group('BinaryPlist roundtrip', () {
    test('dict with strings, ints, bools, nested list', () {
      final value = <String, Object?>{
        'MessageType': 'Attached',
        'Number': 1,
        'DeviceID': 42,
        'Big': 0x12345678,
        'Flags': true,
        'Properties': <String, Object?>{
          'ConnectionType': 'USB',
          'SerialNumber': '00008101-000A2D3E1AF9002A',
          'LocationID': 1398927360,
        },
      };
      final decoded = BinaryPlist.decode(BinaryPlist.encode(value));
      expect(decoded, equals(value));
    });

    test('extended-length strings (>14 chars) and utf8 content', () {
      final value = <String, Object?>{
        'long-string-value-with-many-chars': '00008101-000A2D3E1AF9002A',
        'кириллица': 'подключено',
      };
      final decoded = BinaryPlist.decode(BinaryPlist.encode(value));
      expect(decoded, equals(value));
    });

    test('arrays and empty containers', () {
      final value = <String, Object?>{
        'list': <Object?>['a', 2, false],
        'empty': <String, Object?>{},
      };
      expect(BinaryPlist.decode(BinaryPlist.encode(value)), equals(value));
    });
  });

  group('UsbmuxdSource framing', () {
    test('frame wraps header + plist and parses back', () {
      final frame = UsbmuxdSource.frame({'MessageType': 'Listen'});
      expect(frame.length, greaterThan(16));
      final view = ByteData.sublistView(frame);
      expect(view.getUint32(0, Endian.little), frame.length);
      expect(view.getUint32(4, Endian.little), 1); // version
      expect(view.getUint32(8, Endian.little), 8); // plist message
      expect(view.getUint32(12, Endian.little), 0); // tag
      final decoded = BinaryPlist.decode(frame.sublist(16));
      expect(decoded, equals({'MessageType': 'Listen'}));
    });

    test('attached/detached dispatch through a real socket', () async {
      final server = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
      addTearDown(server.close);
      final attachments = <UsbmuxdAttachment>[];
      final detached = <int>[];
      final source = UsbmuxdSource(
        unixSocketPath: '/nonexistent-usbmuxd',
        onAttached: attachments.add,
        onDetached: detached.add,
        onUnavailable: (_) {},
      );
      addTearDown(source.dispose);

      // The fake usbmuxd answers OK and pushes Attached + Detached.
      server.listen((socket) {
        socket.listen((data) {
          // The client sent a framed Listen; answer with a Result frame and
          // the two event frames.
          socket.add(
            UsbmuxdSource.frame({'MessageType': 'Result', 'Number': 1}),
          );
          socket.add(
            UsbmuxdSource.frame({
              'MessageType': 'Attached',
              'DeviceID': 7,
              'Properties': <String, Object?>{
                'ConnectionType': 'USB',
                'SerialNumber': '00008101-TESTUDID',
              },
            }),
          );
          socket.add(
            UsbmuxdSource.frame({'MessageType': 'Detached', 'DeviceID': 7}),
          );
        });
      });

      // Point the source at the fake server port.
      final connected = await source.startFake(server.port);
      expect(connected, isTrue);
      await Future<void>.delayed(const Duration(milliseconds: 50));
      expect(attachments, hasLength(1));
      expect(attachments.first.serial, '00008101-TESTUDID');
      expect(attachments.first.usb, isTrue);
      expect(detached, [7]);
    });
  });
}
