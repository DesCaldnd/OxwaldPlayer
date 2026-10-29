import 'dart:convert';
import 'dart:io' show ZLibCodec;
import 'dart:typed_data';

import 'package:archive/archive.dart' show getCrc32;
import 'package:crypto/crypto.dart';

import 'ports.dart';

/// Malformed or truncated ZIP container.
class ZipFormatException implements Exception {
  const ZipFormatException(this.message);

  final String message;

  @override
  String toString() => 'ZipFormatException: $message';
}

/// One entry of the central directory.
class ZipEntryInfo {
  const ZipEntryInfo({
    required this.name,
    required this.size,
    required this.compressedSize,
    required this.crc32,
    required this.offset,
    required this.method,
    this.sha256 = '',
  });

  final String name;

  /// Uncompressed size.
  final int size;
  final int compressedSize;
  final int crc32;

  /// Offset of the local header.
  final int offset;

  /// 0 = stored, 8 = deflate.
  final int method;

  /// Hex SHA-256 of the uncompressed content; known to the writer only.
  final String sha256;
}

const _sigLocal = 0x04034b50;
const _sigCentral = 0x02014b50;
const _sigEocd = 0x06054b50;
const _sigEocd64 = 0x06064b50;
const _sigLoc64 = 0x07064b50;
const _sigDesc = 0x08074b50;
const _max32 = 0xFFFFFFFF;
const _max16 = 0xFFFF;
final _deflate = ZLibCodec(raw: true, level: 6);

/// Streaming ZIP writer over a [ByteSink]: entries are written as they come,
/// the central directory at [finish]. Large entries use ZIP64. Nothing but the
/// directory is kept in memory, so 38 GB of audio never has to fit in RAM.
class ZipWriter {
  ZipWriter(this._sink, {DateTime? modified}) : _modified = modified ?? DateTime.utc(2026);

  final ByteSink _sink;
  final DateTime _modified;
  final List<ZipEntryInfo> entries = [];
  final Set<String> _streamed = {};
  int _pos = 0;
  bool _finished = false;

  /// Bytes written so far.
  int get position => _pos;

  Future<void> _write(List<int> b) async {
    _pos += b.length;
    await _sink.add(b);
  }

  int get _dosTime => (_modified.hour << 11) | (_modified.minute << 5) | (_modified.second ~/ 2);
  int get _dosDate => ((_modified.year.clamp(1980, 2107) - 1980) << 9) | (_modified.month << 5) | _modified.day;

  /// Adds a whole in-memory entry, optionally deflated.
  Future<ZipEntryInfo> addBytes(String name, Uint8List data, {bool deflate = false}) async {
    _check();
    final nameBytes = utf8.encode(name);
    final crc = getCrc32(data);
    final body = deflate ? Uint8List.fromList(_deflate.encode(data)) : data;
    final method = deflate ? 8 : 0;
    final z64 = body.length >= _max32 || data.length >= _max32;
    final extra = z64 ? _zip64Extra([data.length, body.length]) : Uint8List(0);
    final h = ByteData(30);
    h.setUint32(0, _sigLocal, Endian.little);
    h.setUint16(4, z64 ? 45 : 20, Endian.little);
    h.setUint16(6, 0x0800, Endian.little);
    h.setUint16(8, method, Endian.little);
    h.setUint16(10, _dosTime, Endian.little);
    h.setUint16(12, _dosDate, Endian.little);
    h.setUint32(14, crc, Endian.little);
    h.setUint32(18, z64 ? _max32 : body.length, Endian.little);
    h.setUint32(22, z64 ? _max32 : data.length, Endian.little);
    h.setUint16(26, nameBytes.length, Endian.little);
    h.setUint16(28, extra.length, Endian.little);
    final offset = _pos;
    await _write(h.buffer.asUint8List());
    await _write(nameBytes);
    await _write(extra);
    await _write(body);
    final info = ZipEntryInfo(
      name: name,
      size: data.length,
      compressedSize: body.length,
      crc32: crc,
      offset: offset,
      method: method,
      sha256: sha256.convert(data).toString(),
    );
    entries.add(info);
    return info;
  }

  /// Adds a stored (uncompressed) entry from a stream; sizes and checksums
  /// follow the data (data descriptor). [expectedSize] (e.g. from `stat`)
  /// decides whether ZIP64 structures are needed.
  Future<ZipEntryInfo> addStream(String name, Stream<List<int>> data, {int? expectedSize}) async {
    _check();
    final nameBytes = utf8.encode(name);
    final z64 = (expectedSize ?? 0) >= _max32 - 1;
    final extra = z64 ? _zip64Extra([0, 0]) : Uint8List(0);
    final h = ByteData(30);
    h.setUint32(0, _sigLocal, Endian.little);
    h.setUint16(4, z64 ? 45 : 20, Endian.little);
    h.setUint16(6, 0x0808, Endian.little);
    h.setUint16(10, _dosTime, Endian.little);
    h.setUint16(12, _dosDate, Endian.little);
    if (z64) {
      h.setUint32(18, _max32, Endian.little);
      h.setUint32(22, _max32, Endian.little);
    }
    h.setUint16(26, nameBytes.length, Endian.little);
    h.setUint16(28, extra.length, Endian.little);
    final offset = _pos;
    await _write(h.buffer.asUint8List());
    await _write(nameBytes);
    await _write(extra);

    var crc = 0, size = 0;
    final digest = DigestCatcher();
    final hasher = sha256.startChunkedConversion(digest);
    await for (final chunk in data) {
      crc = getCrc32(chunk, crc);
      hasher.add(chunk);
      size += chunk.length;
      await _write(chunk);
    }
    hasher.close();
    if (!z64 && size >= _max32) throw StateError('entry $name grew beyond 4 GiB without expectedSize');
    final d = ByteData(z64 ? 24 : 16);
    d.setUint32(0, _sigDesc, Endian.little);
    d.setUint32(4, crc, Endian.little);
    if (z64) {
      d.setUint64(8, size, Endian.little);
      d.setUint64(16, size, Endian.little);
    } else {
      d.setUint32(8, size, Endian.little);
      d.setUint32(12, size, Endian.little);
    }
    await _write(d.buffer.asUint8List());
    final info = ZipEntryInfo(
      name: name,
      size: size,
      compressedSize: size,
      crc32: crc,
      offset: offset,
      method: 0,
      sha256: digest.value.toString(),
    );
    entries.add(info);
    _streamed.add(name);
    return info;
  }

  /// Writes the central directory and closes the sink.
  Future<void> finish() async {
    _check();
    _finished = true;
    final cdStart = _pos;
    for (final e in entries) {
      final nameBytes = utf8.encode(e.name);
      final fields = <int>[
        if (e.size >= _max32) e.size,
        if (e.compressedSize >= _max32) e.compressedSize,
        if (e.offset >= _max32) e.offset,
      ];
      final z64 = fields.isNotEmpty;
      final extra = z64 ? _zip64Extra(fields) : Uint8List(0);
      final h = ByteData(46);
      h.setUint32(0, _sigCentral, Endian.little);
      h.setUint16(4, 0x032D, Endian.little);
      h.setUint16(6, z64 ? 45 : 20, Endian.little);
      h.setUint16(8, _streamed.contains(e.name) ? 0x0808 : 0x0800, Endian.little);
      h.setUint16(10, e.method, Endian.little);
      h.setUint16(12, _dosTime, Endian.little);
      h.setUint16(14, _dosDate, Endian.little);
      h.setUint32(16, e.crc32, Endian.little);
      h.setUint32(20, e.compressedSize >= _max32 ? _max32 : e.compressedSize, Endian.little);
      h.setUint32(24, e.size >= _max32 ? _max32 : e.size, Endian.little);
      h.setUint16(28, nameBytes.length, Endian.little);
      h.setUint16(30, extra.length, Endian.little);
      h.setUint32(42, e.offset >= _max32 ? _max32 : e.offset, Endian.little);
      await _write(h.buffer.asUint8List());
      await _write(nameBytes);
      await _write(extra);
    }
    final cdSize = _pos - cdStart;
    final n = entries.length;
    final needZ64 = cdStart >= _max32 || cdSize >= _max32 || n >= _max16;
    if (needZ64) {
      final eocd64Offset = _pos;
      final r = ByteData(56);
      r.setUint32(0, _sigEocd64, Endian.little);
      r.setUint64(4, 44, Endian.little);
      r.setUint16(12, 45, Endian.little);
      r.setUint16(14, 45, Endian.little);
      r.setUint64(24, n, Endian.little);
      r.setUint64(32, n, Endian.little);
      r.setUint64(40, cdSize, Endian.little);
      r.setUint64(48, cdStart, Endian.little);
      await _write(r.buffer.asUint8List());
      final l = ByteData(20);
      l.setUint32(0, _sigLoc64, Endian.little);
      l.setUint64(8, eocd64Offset, Endian.little);
      l.setUint32(16, 1, Endian.little);
      await _write(l.buffer.asUint8List());
    }
    final e = ByteData(22);
    e.setUint32(0, _sigEocd, Endian.little);
    e.setUint16(8, needZ64 ? _max16 : n, Endian.little);
    e.setUint16(10, needZ64 ? _max16 : n, Endian.little);
    e.setUint32(12, needZ64 ? _max32 : cdSize, Endian.little);
    e.setUint32(16, needZ64 ? _max32 : cdStart, Endian.little);
    await _write(e.buffer.asUint8List());
    await _sink.close();
  }

  void _check() {
    if (_finished) throw StateError('ZIP already finished');
  }

  static Uint8List _zip64Extra(List<int> values) {
    final b = ByteData(4 + 8 * values.length);
    b.setUint16(0, 1, Endian.little);
    b.setUint16(2, 8 * values.length, Endian.little);
    for (var i = 0; i < values.length; i++) {
      b.setUint64(4 + 8 * i, values[i], Endian.little);
    }
    return b.buffer.asUint8List();
  }
}

/// Collects the single digest of a chunked hash conversion.
class DigestCatcher implements Sink<Digest> {
  late Digest value;

  @override
  void add(Digest data) => value = data;

  @override
  void close() {}
}

/// Random-access ZIP reader over a [ByteSource] (central directory first).
class ZipReader {
  ZipReader._(this._source, this.entries);

  final ByteSource _source;

  /// Entries in directory order.
  final List<ZipEntryInfo> entries;

  static Future<ZipReader> open(ByteSource source) async {
    final len = await source.length();
    if (len < 22) throw const ZipFormatException('too short for a ZIP');
    final tailLen = len < 22 + _max16 ? len : 22 + _max16;
    final tailStart = len - tailLen;
    final tail = await source.read(tailStart, tailLen);
    final tb = ByteData.sublistView(tail);
    var eocd = -1;
    for (var i = tailLen - 22; i >= 0; i--) {
      if (tb.getUint32(i, Endian.little) == _sigEocd) {
        eocd = i;
        break;
      }
    }
    if (eocd < 0) throw const ZipFormatException('end of central directory not found');
    var count = tb.getUint16(eocd + 10, Endian.little);
    var cdSize = tb.getUint32(eocd + 12, Endian.little);
    var cdOffset = tb.getUint32(eocd + 16, Endian.little);
    if (count == _max16 || cdSize == _max32 || cdOffset == _max32) {
      final locAt = tailStart + eocd - 20;
      if (locAt < 0) throw const ZipFormatException('ZIP64 locator missing');
      final loc = ByteData.sublistView(await source.read(locAt, 20));
      if (loc.lengthInBytes < 20 || loc.getUint32(0, Endian.little) != _sigLoc64) {
        throw const ZipFormatException('ZIP64 locator missing');
      }
      final z = ByteData.sublistView(await source.read(loc.getUint64(8, Endian.little), 56));
      if (z.lengthInBytes < 56 || z.getUint32(0, Endian.little) != _sigEocd64) {
        throw const ZipFormatException('ZIP64 end record missing');
      }
      count = z.getUint64(32, Endian.little);
      cdSize = z.getUint64(40, Endian.little);
      cdOffset = z.getUint64(48, Endian.little);
    }
    if (cdOffset + cdSize > len) throw const ZipFormatException('central directory out of range');
    final cd = await source.read(cdOffset, cdSize);
    if (cd.length != cdSize) throw const ZipFormatException('central directory truncated');
    final b = ByteData.sublistView(cd);
    final list = <ZipEntryInfo>[];
    var p = 0;
    for (var i = 0; i < count; i++) {
      if (p + 46 > cd.length || b.getUint32(p, Endian.little) != _sigCentral) {
        throw const ZipFormatException('bad central directory entry');
      }
      final method = b.getUint16(p + 10, Endian.little);
      final crc = b.getUint32(p + 16, Endian.little);
      var csize = b.getUint32(p + 20, Endian.little);
      var usize = b.getUint32(p + 24, Endian.little);
      final nameLen = b.getUint16(p + 28, Endian.little);
      final extraLen = b.getUint16(p + 30, Endian.little);
      final commentLen = b.getUint16(p + 32, Endian.little);
      var off = b.getUint32(p + 42, Endian.little);
      if (p + 46 + nameLen + extraLen + commentLen > cd.length) {
        throw const ZipFormatException('bad central directory entry');
      }
      final name = utf8.decode(cd.sublist(p + 46, p + 46 + nameLen));
      var e = p + 46 + nameLen;
      final extraEnd = e + extraLen;
      while (e + 4 <= extraEnd) {
        final id = b.getUint16(e, Endian.little);
        final sz = b.getUint16(e + 2, Endian.little);
        if (id == 1) {
          var q = e + 4;
          if (usize == _max32) {
            usize = b.getUint64(q, Endian.little);
            q += 8;
          }
          if (csize == _max32) {
            csize = b.getUint64(q, Endian.little);
            q += 8;
          }
          if (off == _max32) off = b.getUint64(q, Endian.little);
        }
        e += 4 + sz;
      }
      list.add(ZipEntryInfo(name: name, size: usize, compressedSize: csize, crc32: crc, offset: off, method: method));
      p += 46 + nameLen + extraLen + commentLen;
    }
    return ZipReader._(source, list);
  }

  ZipEntryInfo? entry(String name) {
    for (final e in entries) {
      if (e.name == name) return e;
    }
    return null;
  }

  Future<int> _dataOffset(ZipEntryInfo e) async {
    final h = await _source.read(e.offset, 30);
    if (h.length < 30 || ByteData.sublistView(h).getUint32(0, Endian.little) != _sigLocal) {
      throw ZipFormatException('bad local header of ${e.name}');
    }
    final b = ByteData.sublistView(h);
    return e.offset + 30 + b.getUint16(26, Endian.little) + b.getUint16(28, Endian.little);
  }

  /// Uncompressed content in chunks of at most [chunkSize]; the CRC-32 is
  /// checked at the end of the stream.
  Stream<Uint8List> stream(ZipEntryInfo e, {int chunkSize = 1 << 20}) async* {
    final start = await _dataOffset(e);
    if (e.method == 0) {
      var crc = 0;
      for (var done = 0; done < e.size; done += chunkSize) {
        final n = e.size - done < chunkSize ? e.size - done : chunkSize;
        final part = await _source.read(start + done, n);
        if (part.length != n) throw ZipFormatException('${e.name} is truncated');
        crc = getCrc32(part, crc);
        yield part;
      }
      if (crc != e.crc32) throw ZipFormatException('CRC mismatch in ${e.name}');
    } else if (e.method == 8) {
      final packed = await _source.read(start, e.compressedSize);
      if (packed.length != e.compressedSize) throw ZipFormatException('${e.name} is truncated');
      final Uint8List raw;
      try {
        raw = Uint8List.fromList(_deflate.decode(packed));
      } on Object {
        throw ZipFormatException('${e.name} cannot be inflated');
      }
      if (getCrc32(raw) != e.crc32) throw ZipFormatException('CRC mismatch in ${e.name}');
      yield raw;
    } else {
      throw ZipFormatException('unsupported compression ${e.method} in ${e.name}');
    }
  }

  /// Whole uncompressed content (for small entries).
  Future<Uint8List> readAll(ZipEntryInfo e) async {
    final out = BytesBuilder(copy: false);
    await for (final c in stream(e)) {
      out.add(c);
    }
    return out.toBytes();
  }
}
