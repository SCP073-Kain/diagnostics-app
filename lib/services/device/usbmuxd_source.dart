import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/foundation.dart' show visibleForTesting;

import 'bplist.dart';

/// One device attached to usbmuxd (normal-mode iPhone/iPad).
class UsbmuxdAttachment {
  const UsbmuxdAttachment({
    required this.deviceId,
    required this.serial,
    required this.usb,
  });

  final int deviceId;

  /// UDID (serial number) as usbmuxd reports it.
  final String serial;

  /// false = network (Wi-Fi) attachment.
  final bool usb;
}

/// Event-driven iPhone channel: subscribes to usbmuxd `Listen` and receives
/// Attached/Detached for every device in normal mode. Pure Dart sockets
/// (unix socket on macOS/Linux, loopback TCP 27015 on Windows); recovery and
/// DFU devices never appear here — the detector covers them through
/// libirecovery. Polling is not needed on this channel.
class UsbmuxdSource {
  UsbmuxdSource({
    required this.onAttached,
    required this.onDetached,
    required this.onUnavailable,
    this.unixSocketPath = '/var/run/usbmuxd',
    this.windowsPort = 27015,
  });

  final void Function(UsbmuxdAttachment device) onAttached;
  final void Function(int deviceId) onDetached;
  final void Function(Object error) onUnavailable;

  final String unixSocketPath;
  final int windowsPort;

  Socket? _socket;
  bool _disposed = false;
  final BytesBuilder _buffer = BytesBuilder();

  Future<void> start() async {
    if (_disposed) return;
    try {
      final Socket socket;
      if (Platform.isWindows) {
        socket = await Socket.connect(
          InternetAddress.loopbackIPv4,
          windowsPort,
        );
      } else {
        socket = await Socket.connect(
          InternetAddress(unixSocketPath, type: InternetAddressType.unix),
          0,
        );
      }
      _bind(socket);
    } on Object catch (error) {
      // No usbmuxd on this machine (or no iPhone subsystem) — degrade to the
      // USB-enumeration fallback instead of failing.
      onUnavailable(error);
    }
  }

  /// Test hook: connect to a plain TCP socket instead of the unix socket.
  @visibleForTesting
  Future<bool> startFake(int port) async {
    try {
      _bind(await Socket.connect(InternetAddress.loopbackIPv4, port));
      return true;
    } on Object {
      return false;
    }
  }

  void _bind(Socket socket) {
    _socket = socket;
    socket.add(frame({'MessageType': 'Listen'}));
    socket.listen(
      _onData,
      onError: (Object error) => onUnavailable(error),
      onDone: () => onUnavailable(const SocketClosedUsbmuxd()),
    );
  }

  /// Frames a plist message with the usbmuxd 16-byte header
  /// (little-endian: total length, version 1, type 8 = plist, tag 0).
  static Uint8List frame(Map<String, Object?> message) {
    final payload = BinaryPlist.encode(message);
    final header = ByteData(16);
    header.setUint32(0, 16 + payload.length, Endian.little);
    header.setUint32(4, 1, Endian.little);
    header.setUint32(8, 8, Endian.little);
    header.setUint32(12, 0, Endian.little);
    final out = BytesBuilder();
    out.add(header.buffer.asUint8List());
    out.add(payload);
    return out.toBytes();
  }

  void _onData(Uint8List data) {
    _buffer.add(data);
    final bytes = _buffer.toBytes();
    var consumed = 0;
    while (bytes.length - consumed >= 16) {
      final view = ByteData.sublistView(bytes, consumed, consumed + 16);
      final length = view.getUint32(0, Endian.little);
      final messageType = view.getUint32(8, Endian.little);
      if (messageType != 8) {
        onUnavailable('unexpected usbmuxd message type $messageType');
        return;
      }
      if (bytes.length - consumed < length) break;
      try {
        final message = BinaryPlist.decode(
          bytes.sublist(consumed + 16, consumed + length),
        ) as Map<String, Object?>?;
        if (message != null) _dispatch(message);
      } on Object catch (error) {
        onUnavailable(error);
        return;
      }
      consumed += length;
    }
    _buffer.clear();
    if (consumed < bytes.length) _buffer.add(bytes.sublist(consumed));
  }

  void _dispatch(Map<String, Object?> message) {
    switch (message['MessageType']) {
      case 'Attached':
        final properties = message['Properties'];
        final serial = properties is Map<String, Object?>
            ? properties['SerialNumber']
            : null;
        onAttached(
          UsbmuxdAttachment(
            deviceId: (message['DeviceID'] as num?)?.toInt() ?? -1,
            serial: serial is String ? serial : '',
            usb:
                properties is Map<String, Object?> &&
                properties['ConnectionType'] == 'USB',
          ),
        );
      case 'Detached':
        onDetached((message['DeviceID'] as num?)?.toInt() ?? -1);
      case 'Result':
        // Handshake reply; Number == 1 means subscribed.
        break;
    }
  }

  Future<void> dispose() async {
    _disposed = true;
    _socket?.destroy();
    _socket = null;
  }
}

class SocketClosedUsbmuxd implements Exception {
  const SocketClosedUsbmuxd();
  @override
  String toString() => 'usbmuxd socket closed';
}
