import 'dart:convert';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';

import 'exporter.dart';
import 'format.dart';
import 'ports.dart';
import 'zip.dart';

/// Outcome of [BackupReader.verify].
class VerifyResult {
  const VerifyResult({required this.checked, required this.bytes, required this.corrupt, required this.missing});

  /// Entries read and compared.
  final int checked;
  final int bytes;

  /// Entries whose checksum (or CRC) does not match.
  final List<String> corrupt;

  /// Entries listed in the manifest but absent from the archive.
  final List<String> missing;

  bool get ok => corrupt.isEmpty && missing.isEmpty;
}

/// Reads `.oxbak` archives (§11.2.2). Every entry is checked against the
/// SHA-256 of the manifest when it is read.
class BackupReader {
  BackupReader._(this._zip, this.manifest);

  final ZipReader _zip;
  final Manifest manifest;

  /// Opens [source], reads and validates the manifest.
  static Future<BackupReader> open(ByteSource source) async {
    final ZipReader zip;
    try {
      zip = await ZipReader.open(source);
    } on ZipFormatException catch (e) {
      throw BackupFormatException('not a valid archive: ${e.message}');
    }
    final e = zip.entry(manifestEntry);
    if (e == null) throw const BackupFormatException('manifest.json is missing');
    final Object? j;
    try {
      j = jsonDecode(utf8.decode(await zip.readAll(e)));
    } on ZipFormatException catch (x) {
      throw BackupCorruptException(manifestEntry, x.message);
    } on FormatException {
      throw const BackupFormatException('manifest.json is not valid JSON');
    }
    if (j is! Map || j['format'] != 'oxbak') throw const BackupFormatException('not an .oxbak archive');
    final version = j['formatVersion'];
    if (version is! int) throw const BackupFormatException('manifest.json has no formatVersion');
    if (version > oxbakFormatVersion) throw UnsupportedBackupVersion(version);
    return BackupReader._(zip, Manifest.fromJson(j.cast<String, Object?>()));
  }

  /// Uncompressed content of a (small) entry, checked against the manifest.
  Future<Uint8List> readEntry(String name) async {
    final z = _zip.entry(name);
    final m = manifest.entry(name);
    if (z == null || m == null) throw BackupFormatException('entry $name is missing');
    try {
      final bytes = await _zip.readAll(z);
      if (bytes.length != m.size || sha256.convert(bytes).toString() != m.sha256) {
        throw BackupCorruptException(name, 'checksum mismatch');
      }
      return bytes;
    } on ZipFormatException catch (e) {
      throw BackupCorruptException(name, e.message);
    }
  }

  Future<Object?> _json(String name) async {
    final bytes = await readEntry(name);
    try {
      return jsonDecode(utf8.decode(bytes));
    } on FormatException {
      throw BackupFormatException('$name is not valid JSON');
    }
  }

  /// Loads all data entries (not the audio).
  Future<BackupData> readData() async {
    try {
      final tracks = [
        for (final t in (await _json(tracksEntry))! as List<Object?>)
          CatalogTrack.fromJson((t! as Map).cast<String, Object?>()),
      ];
      final events = [
        for (final e in (await _json(eventsEntry))! as List<Object?>)
          eventFromJson((e! as Map).cast<String, Object?>()),
      ];
      final ratings = {
        for (final r in (await _json(ratingsEntry))! as List<Object?>) (r! as List)[0] as int: (r as List)[1] as int,
      };
      final playlists = [
        for (final p in (await _json(playlistsEntry))! as List<Object?>)
          BackupPlaylist.fromJson((p! as Map).cast<String, Object?>()),
      ];
      final q = await _json(queueEntry);
      final books = [
        for (final b in (await _json(booksEntry))! as List<Object?>)
          BackupBook.fromJson((b! as Map).cast<String, Object?>()),
      ];
      final settings = BackupSettings.fromJson(((await _json(settingsEntry))! as Map).cast<String, Object?>());
      final embeddings = manifest.entry(embeddingsEntry) == null
          ? <BackupEmbedding>[]
          : decodeEmbeddings(await readEntry(embeddingsEntry), (i) => tracks[i].id, tracks.length);
      return BackupData(
        tracks: tracks,
        events: events,
        ratings: ratings,
        playlists: playlists,
        books: books,
        settings: settings,
        embeddings: embeddings,
        queue: q == null ? null : BackupQueue.fromJson((q as Map).cast<String, Object?>()),
      );
    } on TypeError {
      throw const BackupFormatException('archive data has an unexpected shape');
    } on NoSuchMethodError {
      throw const BackupFormatException('archive data has an unexpected shape');
    }
  }

  /// Reads every entry (audio too unless [audio] is false) and compares it
  /// with the manifest.
  Future<VerifyResult> verify({bool audio = true, void Function(String entry, int bytes)? onProgress}) async {
    final corrupt = <String>[], missing = <String>[];
    var checked = 0, bytes = 0;
    for (final m in manifest.entries) {
      if (!audio && m.name.startsWith(audioPrefix)) continue;
      final z = _zip.entry(m.name);
      if (z == null) {
        missing.add(m.name);
        continue;
      }
      final digest = DigestCatcher();
      final conv = sha256.startChunkedConversion(digest);
      var size = 0;
      try {
        await for (final c in _zip.stream(z)) {
          conv.add(c);
          size += c.length;
        }
        conv.close();
        if (size != m.size || digest.value.toString() != m.sha256) corrupt.add(m.name);
      } on ZipFormatException {
        corrupt.add(m.name);
      }
      checked++;
      bytes += size;
      onProgress?.call(m.name, bytes);
    }
    return VerifyResult(checked: checked, bytes: bytes, corrupt: corrupt, missing: missing);
  }

  /// Copies audio files of [tracks] (all with an `audio` entry when null)
  /// to [restorer]. Returns the original paths that were restored.
  Future<List<String>> restoreAudio(AudioRestorer restorer, {Iterable<CatalogTrack>? tracks}) async {
    final list = tracks ?? (await readData()).tracks;
    final restored = <String>[];
    for (final t in list) {
      final name = t.audio;
      if (name == null) continue;
      final z = _zip.entry(name);
      final m = manifest.entry(name);
      if (z == null || m == null) throw BackupFormatException('audio entry $name is missing');
      final sink = await restorer.create(t.path);
      if (sink == null) continue;
      final digest = DigestCatcher();
      final conv = sha256.startChunkedConversion(digest);
      try {
        await for (final c in _zip.stream(z)) {
          conv.add(c);
          await sink.add(c);
        }
      } on ZipFormatException catch (e) {
        await sink.close();
        throw BackupCorruptException(name, e.message);
      }
      await sink.close();
      conv.close();
      if (digest.value.toString() != m.sha256) throw BackupCorruptException(name, 'checksum mismatch');
      restored.add(t.path);
    }
    return restored;
  }
}
