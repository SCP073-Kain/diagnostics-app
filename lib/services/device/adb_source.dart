import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

/// Raw state of one device as adb reports it over the track-devices
/// protocol or `adb devices -l`.
class AdbDeviceLine {
  const AdbDeviceLine({
    required this.serial,
    required this.state,
    this.details,
  });

  final String serial;

  /// `device`, `unauthorized`, `offline`, `no permissions` (Linux), or a
  /// longer `no permissions (reason); …` string on newer adb.
  final String state;

  /// Parsed `key:value` details from `adb devices -l`
  /// (`model:SM-G960F product:… usb:… transport_id:…`).
  final Map<String, String>? details;

  String? get model => details?['model'];

  @override
  String toString() => 'AdbDevice(${maskSerial(serial)} $state)';

  /// Serials never reach logs unmasked.
  static String maskSerial(String serial) {
    if (serial.length <= 8) return '••••';
    return '${serial.substring(0, 4)}••••${serial.substring(serial.length - 4)}';
  }
}

/// Event stream of the adb server: pushes the device list on every change.
///
/// Protocol (adb client protocol v1): connect to 127.0.0.1:5037, send
/// `host:track-devices` with the 4-byte hex length prefix, read `OKAY`,
/// then a stream of `4-byte hex length + payload` frames; the payload is a
/// newline-separated `serial\tstate` list and arrives on every change.
/// Pure Dart sockets — the event-driven Android channel the spec asks for;
/// polling stays a fallback handled by the detector.
class AdbTrackDevicesClient {
  AdbTrackDevicesClient({
    this.host = '127.0.0.1',
    this.port = 5037,
    required this.onDevices,
    required this.onUnavailable,
  });

  final String host;
  final int port;
  final void Function(List<AdbDeviceLine> devices) onDevices;
  final void Function(Object error) onUnavailable;

  Socket? _socket;
  final BytesBuilder _buffer = BytesBuilder();
  bool _handshakeDone = false;
  bool _disposed = false;
  StreamSubscription<Uint8List>? _subscription;

  /// True while the track-devices socket has completed the `OKAY` handshake.
  bool get isConnected => _socket != null && _handshakeDone && !_disposed;

  Future<void> connect() async {
    if (_disposed) return;
    // Reconnects replace any previous socket cleanly (never leak a stale
    // subscription that would keep calling _fail from an old connection).
    await _subscription?.cancel();
    _subscription = null;
    _socket?.destroy();
    _socket = null;
    _handshakeDone = false;
    _buffer.clear();
    try {
      // No artificial connect-timeout Timer here: loopback TCP fails fast
      // when refused, and a Timer registered inside widget tests' FakeAsync
      // would outlive disposed detectors and trip '!timersPending'.
      final socket = await Socket.connect(host, port);
      if (_disposed) {
        socket.destroy();
        return;
      }
      _socket = socket;
      _handshakeDone = false;
      _buffer.clear();
      // `host:track-devices` is 18 bytes = 0x0012; the message goes without
      // a trailing newline (the legacy client protocol adds none).
      socket.add(utf8.encode('0012host:track-devices'));
      _subscription = socket.listen(
        _onData,
        onError: (Object error) => _fail(error),
        onDone: () => _fail(const SocketClosed()),
      );
    } on Object catch (error) {
      // Server not running / connection refused — the caller decides whether
      // to run `adb start-server` and retry.
      _fail(error);
    }
  }

  void _onData(Uint8List data) {
    _buffer.add(data);
    final bytes = _buffer.toBytes();
    var consumed = 0;
    while (true) {
      if (!_handshakeDone) {
        if (bytes.length - consumed < 4) break;
        final reply = latin1.decode(bytes.sublist(consumed, consumed + 4));
        consumed += 4;
        if (reply == 'OKAY') {
          _handshakeDone = true;
        } else {
          _fail('adb track-devices handshake failed: $reply');
          return;
        }
        continue;
      }
      if (bytes.length - consumed < 4) break;
      final frameLength = int.parse(
        latin1.decode(bytes.sublist(consumed, consumed + 4)),
        radix: 16,
      );
      if (bytes.length - consumed - 4 < frameLength) break;
      final payload = utf8.decode(
        bytes.sublist(consumed + 4, consumed + 4 + frameLength),
        allowMalformed: true,
      );
      consumed += 4 + frameLength;
      onDevices(parseTrackDevices(payload));
    }
    // Keep the remainder for the next frame.
    _buffer.clear();
    if (consumed < bytes.length) _buffer.add(bytes.sublist(consumed));
  }

  /// `serial\tstate` lines, e.g. `RF8N20ABCD\tdevice` or
  /// `RF8N20ABCD\tno permissions (user in plugdev); …`.
  static List<AdbDeviceLine> parseTrackDevices(String payload) {
    final devices = <AdbDeviceLine>[];
    for (final line in payload.split('\n')) {
      final trimmed = line.trim();
      if (trimmed.isEmpty) continue;
      final parts = trimmed.split('\t');
      if (parts.length < 2) continue;
      devices.add(AdbDeviceLine(serial: parts[0], state: parts[1].trim()));
    }
    return devices;
  }

  /// Parser for the detail query `adb devices -l`
  /// (`RF8N20ABCD\tdevice usb:1-2 product:… model:SM_G960F device:…`).
  static List<AdbDeviceLine> parseDevicesLong(String payload) {
    final devices = <AdbDeviceLine>[];
    for (final line in payload.split('\n')) {
      final trimmed = line.trim();
      if (trimmed.isEmpty || trimmed.startsWith('List of devices')) {
        continue;
      }
      final parts = trimmed.split(RegExp(r'\s+'));
      if (parts.length < 2) continue;
      final details = <String, String>{};
      for (final part in parts.skip(2)) {
        final colon = part.indexOf(':');
        if (colon <= 0) continue;
        details[part.substring(0, colon)] = part.substring(colon + 1);
      }
      devices.add(
        AdbDeviceLine(serial: parts[0], state: parts[1], details: details),
      );
    }
    return devices;
  }

  void _fail(Object error) {
    if (_disposed) return;
    onUnavailable(error);
  }

  Future<void> dispose() async {
    _disposed = true;
    await _subscription?.cancel();
    _socket?.destroy();
    _socket = null;
  }
}

class SocketClosed implements Exception {
  const SocketClosed();
  @override
  String toString() => 'adb track-devices socket closed';
}
