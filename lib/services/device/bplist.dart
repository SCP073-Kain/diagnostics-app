import 'dart:convert';
import 'dart:typed_data';

/// Minimal Apple binary property list (bplist00) codec — just enough for the
/// usbmuxd protocol: dictionaries, strings, integers, booleans, arrays.
/// Encoding follows the same rules in reverse; roundtrip-tested.
abstract final class BinaryPlist {
  static const List<int> _header = [
    0x62,
    0x70,
    0x6C,
    0x69,
    0x73,
    0x74,
    0x30,
    0x30,
  ];

  /// Decodes the first plist found in [data] (the usbmuxd frames carry the
  /// plist as the payload right after its 16-byte header, so decoding the
  /// whole buffer is enough).
  ///
  /// Linux usbmuxd answers in binary (bplist00); macOS usbmuxd answers in
  /// XML plists — both are accepted here.
  static Object? decode(Uint8List data) {
    if (data.length >= _header.length && _hasHeader(data)) {
      return _Decoder(data).decodeTop();
    }
    return XmlPlist.decode(utf8.decode(data, allowMalformed: true));
  }

  static bool _hasHeader(Uint8List data) {
    for (var i = 0; i < _header.length; i++) {
      if (data[i] != _header[i]) return false;
    }
    return true;
  }

  /// Encodes [value] (Map/List/String/int/bool/null) into a binary plist.
  static Uint8List encode(Object? value) => _Encoder(value).encode();
}

class BinaryPlistException implements Exception {
  BinaryPlistException(this.message);
  final String message;
  @override
  String toString() => 'BinaryPlist: $message';
}

/// Minimal XML property list parser — the macOS usbmuxd dialect.
///
/// Covers the subset usbmuxd actually sends: `dict`, `key`, `string`,
/// `integer`, `real`, `true`/`false`, `array`, `data` (base64), `date`
/// (kept as the raw string) — machine-generated XML, so a whitespace- and
/// entity-tolerant recursive scanner is enough here; real XML documents are
/// never parsed with this.
abstract final class XmlPlist {
  static Object? decode(String xml) {
    final start = xml.indexOf('<plist');
    if (start < 0) throw BinaryPlistException('not a plist payload');
    return _XmlPlistParser(xml, start).parse();
  }
}

class _XmlPlistParser {
  _XmlPlistParser(this._s, int start) : _pos = start;

  final String _s;
  int _pos = 0;
  bool _selfClosing = false;

  /// Parses `<plist …>` and returns its root value.
  Object? parse() {
    final tag = _tag();
    if (tag != 'plist') throw BinaryPlistException('root tag is <$tag>');
    if (_selfClosing) return null;
    final value = _value();
    if (_atClose('plist')) _consumeClose('plist');
    return value;
  }

  // ── scanning helpers ────────────────────────────────────────────────────

  /// Advances past whitespace, prologs, comments and CDATA wrappers.
  void _skipNoise() {
    while (_pos < _s.length) {
      final rest = _s.substring(_pos);
      if (rest.startsWith('<?')) {
        _pos = _s.indexOf('?>', _pos) + 2;
      } else if (rest.startsWith('<!--')) {
        final end = _s.indexOf('-->', _pos);
        if (end < 0) break;
        _pos = end + 3;
      } else if (rest.startsWith('<!')) {
        _pos = _s.indexOf('>', _pos) + 1;
      } else if (_s[_pos].trim().isEmpty) {
        _pos++;
      } else {
        return;
      }
    }
  }

  /// Reads the next `<tag …>` (attributes ignored) and stops after the `>`.
  String _tag() {
    _skipNoise();
    if (_pos >= _s.length || _s[_pos] != '<') {
      throw BinaryPlistException('expected a tag');
    }
    final close = _s.indexOf('>', _pos);
    if (close < 0) throw BinaryPlistException('unterminated tag');
    final raw = _s.substring(_pos + 1, close).trim();
    _pos = close + 1;
    _selfClosing = raw.endsWith('/');
    final withoutSlash = _selfClosing ? raw.substring(0, raw.length - 1) : raw;
    return withoutSlash.trim().split(RegExp(r'\s+')).first;
  }

  /// Reads the text up to the next `<` and decodes basic entities.
  String _text() {
    final end = _s.indexOf('<', _pos);
    if (end < 0) throw BinaryPlistException('unterminated value');
    final raw = _s.substring(_pos, end);
    _pos = end;
    return raw
        .replaceAll('&amp;', '&')
        .replaceAll('&lt;', '<')
        .replaceAll('&gt;', '>')
        .replaceAll('&quot;', '"')
        .replaceAll('&apos;', "'");
  }

  bool _atClose(String name) {
    _skipNoise();
    return _s.startsWith('</$name>', _pos);
  }

  void _consumeClose(String name) {
    _pos += '</$name>'.length;
  }

  // ── plist values ────────────────────────────────────────────────────────

  Object? _value() {
    final tag = _tag();
    final selfClosing = _selfClosing;
    switch (tag) {
      case 'true':
        return true;
      case 'false':
        return false;
      case 'string':
      case 'key':
        if (selfClosing) return '';
        final value = _text();
        _consumeClose(tag);
        return value;
      case 'integer':
        if (selfClosing) return 0;
        final value = _text().trim();
        _consumeClose('integer');
        // Hex forms are legal in plists; signed decimals too.
        final hex = RegExp(r'^(-?)0[xX](.+)$').firstMatch(value);
        if (hex != null) {
          return int.parse('${hex.group(1)}${hex.group(2)}', radix: 16);
        }
        return int.parse(value);
      case 'real':
        if (selfClosing) return 0.0;
        final value = double.parse(_text().trim());
        _consumeClose('real');
        return value;
      case 'data':
        if (selfClosing) return Uint8List(0);
        final base64 = _text().replaceAll(RegExp(r'\s'), '');
        _consumeClose('data');
        return base64Decode(base64);
      case 'date':
        if (selfClosing) return '';
        final value = _text().trim();
        _consumeClose('date');
        return value;
      case 'array':
        if (selfClosing) return <Object?>[];
        final result = <Object?>[];
        while (!_atClose('array')) {
          result.add(_value());
        }
        _consumeClose('array');
        return result;
      case 'dict':
        if (selfClosing) return <String, Object?>{};
        final result = <String, Object?>{};
        while (!_atClose('dict')) {
          final key = _value();
          final value = _value();
          result[key.toString()] = value;
        }
        _consumeClose('dict');
        return result;
      default:
        throw BinaryPlistException('unsupported plist tag <$tag>');
    }
  }
}

class _Decoder {
  _Decoder(this._data);

  final Uint8List _data;
  late final int _offsetSize;
  late final int _refSize;
  late final int _objectCount;
  late final int _offsetTable;

  Object? decodeTop() {
    if (_data.length < 8 + 32 || !BinaryPlist._hasHeader(_data)) {
      throw BinaryPlistException('not a bplist00 payload');
    }
    final trailer = _data.sublist(_data.length - 32);
    _offsetSize = trailer[6];
    _refSize = trailer[7];
    _objectCount = _readUint(trailer, 8, 8);
    final topObject = _readUint(trailer, 16, 8);
    _offsetTable = _readUint(trailer, 24, 8);
    return _decodeObject(topObject);
  }

  int _objectOffset(int index) =>
      _readUint(_data, _offsetTable + index * _offsetSize, _offsetSize);

  Object? _decodeObject(int index) {
    if (index >= _objectCount) throw BinaryPlistException('bad object ref');
    var offset = _objectOffset(index);
    final marker = _data[offset++];
    final type = marker >> 4;
    var info = marker & 0x0F;
    var length = info;
    if (info == 0x0F) {
      // Extended length: the next object is an integer.
      final sizeMarker = _data[offset++];
      if (sizeMarker >> 4 != 1) {
        throw BinaryPlistException('bad extended length');
      }
      final sizeBytes = 1 << (sizeMarker & 0x0F);
      length = _readUint(_data, offset, sizeBytes);
      offset += sizeBytes;
    }
    switch (type) {
      case 0:
        switch (info) {
          case 0x0:
            return null;
          case 0x8:
            return false;
          case 0x9:
            return true;
          default:
            return null; // fill byte
        }
      case 1:
        return _readUint(_data, offset, 1 << info);
      case 2:
        final view = ByteData.sublistView(
          Uint8List.fromList(_data.sublist(offset, offset + (1 << info))),
        );
        return info == 2 ? view.getFloat32(0) : view.getFloat64(0, Endian.big);
      case 4:
        return Uint8List.fromList(_data.sublist(offset, offset + length));
      case 5:
        return latin1.decode(_data.sublist(offset, offset + length));
      // 0x60 = UTF-16BE string.
      case 6:
        return utf8.decode(_utf16To8(offset, length), allowMalformed: true);
      // BPList markers: 0xA = array, 0xD = dictionary.
      case 0xA:
        return [
          for (var i = 0; i < length; i++)
            _decodeObject(_readUint(_data, offset + i * _refSize, _refSize)),
        ];
      case 0xD:
        final result = <String, Object?>{};
        for (var i = 0; i < length; i++) {
          final key = _decodeObject(
            _readUint(_data, offset + i * _refSize, _refSize),
          );
          final value = _decodeObject(
            _readUint(
              _data,
              offset + length * _refSize + i * _refSize,
              _refSize,
            ),
          );
          result[key.toString()] = value;
        }
        return result;
      case 8:
        return _readUint(_data, offset, info + 1); // UID
      default:
        throw BinaryPlistException('unsupported marker type $type');
    }
  }

  Uint8List _utf16To8(int offset, int charCount) {
    final units = List<int>.generate(
      charCount,
      (i) => (_data[offset + i * 2] << 8) | _data[offset + i * 2 + 1],
    );
    // String.fromCharCodes recomposes surrogate pairs correctly.
    return utf8.encode(String.fromCharCodes(units));
  }

  int _readUint(Uint8List data, int offset, int size) {
    var value = 0;
    for (var i = 0; i < size; i++) {
      value = (value << 8) | data[offset + i];
    }
    return value;
  }
}

class _Encoder {
  _Encoder(Object? root) : _objects = [root];

  final List<Object?> _objects;
  final Map<String, int> _byIdentity = {};

  Uint8List encode() {
    // Flatten: every composite registers its children first (stable order).
    for (var i = 0; i < _objects.length; i++) {
      _flatten(_objects[i]);
    }
    const headerSize = 8;
    final refSize = _byteSize(_objects.length);
    final offsets = <int>[];
    final body = BytesBuilder();
    for (final object in _objects) {
      // BPList offsets are file offsets, header included.
      offsets.add(body.length + headerSize);
      body.add(_encodeObject(object, refSize));
    }
    // The offset-entry size must match what the trailer declares, so bound
    // it by the worst-case table footprint instead of offsets.last.
    final offsetEntrySize = _byteSize(
      headerSize + body.length + offsets.length * 8,
    );
    final offsetTableStart = headerSize + body.length;
    body.add(_offsetTable(offsets, offsetEntrySize));
    body.add(
      _trailer(offsets.length, refSize, offsetEntrySize, offsetTableStart),
    );

    final out = BytesBuilder();
    out.add(BinaryPlist._header);
    out.add(body.toBytes());
    return out.toBytes();
  }

  void _flatten(Object? object) {
    if (object is Map) {
      for (final entry in object.entries) {
        _register(entry.key);
        _register(entry.value);
      }
    } else if (object is List) {
      for (final item in object) {
        _register(item);
      }
    }
  }

  void _register(Object? object) {
    final identity = object is Map || object is List
        ? 'ref:${identityHashCode(object)}'
        : 'val:$object';
    if (_byIdentity.containsKey(identity)) return;
    _objects.add(object);
    _byIdentity[identity] = _objects.length - 1;
    _flatten(object);
  }

  int _refOf(Object? object) {
    final identity = object is Map || object is List
        ? 'ref:${identityHashCode(object)}'
        : 'val:$object';
    final index = _byIdentity[identity];
    if (index == null) throw BinaryPlistException('unregistered object');
    return index;
  }

  Uint8List _encodeObject(Object? object, int refSize) {
    final out = BytesBuilder();
    switch (object) {
      case null:
        out.addByte(0x00);
      case false:
        out.addByte(0x08);
      case true:
        out.addByte(0x09);
      case int():
        out.add(_intBytes(object));
      case double():
        out.addByte(0x22);
        out.add(
          _uintBytesOf(ByteData(8)..setFloat64(0, object, Endian.big), 8),
        );
      case String():
        final units = _utf16Units(object);
        final ascii = units.every((unit) => unit < 0x80);
        final count = ascii ? object.length : units.length;
        // 0x5 = ASCII string, 0x6 = UTF-16BE string.
        out.addByte((ascii ? 0x50 : 0x60) | count.asMarker());
        if (_needsExtended(count)) {
          out.add(_intBytes(count));
        }
        if (ascii) {
          out.add(latin1.encode(object));
        } else {
          for (final unit in units) {
            out.addByte(unit >> 8);
            out.addByte(unit & 0xFF);
          }
        }
      // Uint8List is a List<int>, so it must match before List.
      case Uint8List():
        out.addByte(0x40 | object.length.asMarker());
        if (_needsExtended(object.length)) {
          out.add(_intBytes(object.length));
        }
        out.add(object);
      // BPList array marker is 0xA.
      case List():
        out.addByte(0xA0 | object.length.asMarker());
        if (_needsExtended(object.length)) out.add(_intBytes(object.length));
        for (final item in object) {
          out.add(_uintBytesAsRef(_refOf(item), refSize));
        }
      case Map():
        out.addByte(0xD0 | object.length.asMarker());
        if (_needsExtended(object.length)) out.add(_intBytes(object.length));
        for (final key in object.keys) {
          out.add(_uintBytesAsRef(_refOf(key), refSize));
        }
        for (final value in object.values) {
          out.add(_uintBytesAsRef(_refOf(value), refSize));
        }
      default:
        throw BinaryPlistException('unsupported value: $object');
    }
    return out.toBytes();
  }

  Uint8List _uintBytesOf(ByteData data, int size) =>
      Uint8List.fromList(data.buffer.asUint8List().sublist(0, size));

  Uint8List _intBytes(int value) {
    if (value < 0) {
      final data = ByteData(8)..setInt64(0, value);
      return Uint8List.fromList([0x13, ...data.buffer.asUint8List()]);
    }
    if (value < 0x80) {
      return Uint8List.fromList([0x10, value]);
    }
    if (value < 0x10000) {
      return Uint8List.fromList([0x11, value >> 8, value & 0xFF]);
    }
    if (value <= 0xFFFFFFFF) {
      return Uint8List.fromList([
        0x12,
        value >> 24 & 0xFF,
        value >> 16 & 0xFF,
        value >> 8 & 0xFF,
        value & 0xFF,
      ]);
    }
    final data = ByteData(8)..setUint64(0, value);
    return Uint8List.fromList([0x13, ...data.buffer.asUint8List()]);
  }

  Uint8List _offsetTable(List<int> offsets, int size) {
    final out = BytesBuilder();
    for (final offset in offsets) {
      out.add(_uintBytesAsRef(offset, size));
    }
    return out.toBytes();
  }

  Uint8List _trailer(
    int objectCount,
    int refSize,
    int offsetSize,
    int offsetTableStart,
  ) {
    final data = ByteData(32);
    data.setUint8(6, offsetSize);
    data.setUint8(7, refSize);
    data.setUint64(8, objectCount);
    data.setUint64(16, 0); // top object
    data.setUint64(24, offsetTableStart);
    return data.buffer.asUint8List();
  }

  Uint8List _uintBytesAsRef(int value, int size) {
    final data = ByteData(size);
    switch (size) {
      case 1:
        data.setUint8(0, value);
      case 2:
        data.setUint16(0, value, Endian.big);
      case 4:
        data.setUint32(0, value, Endian.big);
      default:
        data.setUint64(0, value, Endian.big);
    }
    return data.buffer.asUint8List();
  }
}

extension _Marker on int {
  /// Marker low nibble holds counts up to 14; 15 means "extended length".
  int asMarker() => this > 14 ? 0x0F : this;
}

bool _needsExtended(int length) => length > 14;

int _byteSize(int value) {
  if (value < 0x100) return 1;
  if (value < 0x10000) return 2;
  if (value < 0x100000000) return 4;
  return 8;
}

List<int> _utf16Units(String value) {
  final units = <int>[];
  for (final unit in value.codeUnits) {
    units.add(unit);
  }
  return units;
}
