import 'dart:convert';
import 'dart:typed_data';

import 'package:drift/drift.dart' show OrderingTerm;
import 'package:oxwald_core/oxwald_core.dart';
import 'package:oxwald_data/oxwald_data.dart';
import 'package:oxwald_library/oxwald_library.dart';

import 'estimate.dart';
import 'format.dart';
import 'ports.dart';
import 'zip.dart';

/// What to put into the archive besides the data.
class ExportOptions {
  const ExportOptions({
    this.audioFolders = const [],
    this.appVersion = '0.0.0',
    this.device = 'unknown',
    this.includeEmbeddings = true,
  });

  /// Folders whose audio files are copied into `audio/` (empty = no audio).
  final List<String> audioFolders;
  final String appVersion;
  final String device;
  final bool includeEmbeddings;
}

/// Everything the archive carries, in memory (without audio).
class BackupData {
  const BackupData({
    required this.tracks,
    required this.events,
    required this.ratings,
    required this.playlists,
    required this.books,
    required this.settings,
    required this.embeddings,
    this.queue,
  });

  final List<CatalogTrack> tracks;
  final List<PlayEvent> events;

  /// Source track id → rating (-1 / 1); unrated tracks are absent.
  final Map<int, int> ratings;
  final List<BackupPlaylist> playlists;
  final List<BackupBook> books;
  final BackupQueue? queue;
  final BackupSettings settings;
  final List<BackupEmbedding> embeddings;
}

/// Every track row (hidden and missing included), by id. (`TracksDao.all` with
/// `hidden: null, includeMissing: true` has no condition left and fails.)
Future<List<Track>> loadAllTracks(OxwaldDatabase db) async =>
    (await (db.select(db.tracks)..orderBy([(t) => OrderingTerm.asc(t.id)])).get()).map((r) => r.toModel()).toList();

/// Writes `.oxbak` archives (§11.2.1). See the package docs for the layout.
class BackupExporter {
  BackupExporter(this.db, {this.audio, this.clock = const SystemClock(), this.paths = const PathNormalizer()});

  final OxwaldDatabase db;

  /// Needed only when [ExportOptions.audioFolders] is not empty.
  final AudioProvider? audio;
  final Clock clock;
  final PathNormalizer paths;

  /// Reads the whole exportable state from the database.
  Future<BackupData> collect({Map<int, String> audioEntries = const {}, bool includeEmbeddings = true}) async {
    final tracks = await loadAllTracks(db);
    final events = await db.playEventsDao.eventsBetween(0, 1 << 62);
    final ratings = <int, int>{
      for (final s in await db.statsDao.allStats())
        if (s.rating != Rating.none) s.trackId: s.rating.value,
    };
    final playlists = <BackupPlaylist>[];
    for (final p in await db.playlistsDao.all()) {
      playlists.add(
        BackupPlaylist(
          name: p.name,
          isAuto: p.isAuto,
          createdAt: p.createdAt,
          updatedAt: p.updatedAt,
          cover: p.cover,
          rule: p.rule,
          trackIds: [for (final i in await db.playlistsDao.items(p.id)) i.trackId],
        ),
      );
    }
    final books = <BackupBook>[];
    for (final b in await db.booksDao.allBooks()) {
      books.add(
        BackupBook(
          title: b.title,
          author: b.author,
          totalMs: b.totalMs,
          speed: b.speed,
          status: b.status,
          positionMs: b.positionMs,
          chapterIdx: b.chapterIdx,
          updatedAt: b.updatedAt,
          cover: b.cover,
          chapters: [
            for (final c in await db.booksDao.chapters(b.id))
              BackupChapter(idx: c.idx, title: c.title, startMs: c.startMs, endMs: c.endMs, trackId: c.trackId),
          ],
          bookmarks: [
            for (final m in await db.booksDao.bookmarksOf(b.id))
              BackupBookmark(positionMs: m.positionMs, note: m.note, createdAt: m.createdAt),
          ],
        ),
      );
    }
    final q = await db.queueStateDao.load();
    final all = await db.settingsDao.all();
    return BackupData(
      tracks: [for (final t in tracks) CatalogTrack.fromTrack(t, audio: audioEntries[t.id])],
      events: events,
      ratings: ratings,
      playlists: playlists,
      books: books,
      queue: q == null
          ? null
          : BackupQueue(
              itemsJson: q.itemsJson,
              shuffleItemsJson: q.shuffleItemsJson,
              currentIdx: q.currentIdx,
              seedsJson: q.seedsJson,
              seenUntil: q.seenUntil,
              modesJson: q.modesJson,
              positionMs: q.positionMs,
            ),
      settings: BackupSettings(
        values: {
          for (final e in all.entries)
            if (!isDeviceSetting(e.key)) e.key: e.value,
        },
        deviceHints: {
          for (final e in all.entries)
            if (isDeviceSetting(e.key) && !isInternalDeviceSetting(e.key)) e.key: e.value,
        },
      ),
      embeddings: includeEmbeddings
          ? [
              for (final e in await db.embeddingsDao.all())
                BackupEmbedding(
                  trackId: e.trackId,
                  backbone: e.backbone,
                  mood: e.mood,
                  style: e.style,
                  valence: e.valence,
                  arousal: e.arousal,
                  modelVer: e.modelVer,
                  analyzedAt: e.analyzedAt,
                ),
            ]
          : const [],
    );
  }

  /// Tracks selected for audio export with their file sizes.
  Future<Map<int, int>> _audioSizes(ExportOptions o) async {
    if (o.audioFolders.isEmpty) return const {};
    final provider = audio;
    if (provider == null) throw StateError('audio folders given but no AudioProvider');
    final roots = [for (final f in o.audioFolders) paths.normalize(f)];
    final sizes = <int, int>{};
    for (final t in await db.tracksDao.all(const TrackFilter(hidden: null))) {
      final p = paths.normalize(t.path);
      if (!roots.any((r) => isSameOrUnder(p, r))) continue;
      final s = await provider.sizeOf(t.path);
      if (s != null) sizes[t.id] = s;
    }
    return sizes;
  }

  /// Estimated archive size and transfer time without writing anything.
  Future<SizeEstimate> estimate(ExportOptions options, {int bytesPerSecond = defaultBytesPerSecond}) async {
    final sizes = await _audioSizes(options);
    Future<int> count(String sql) async => (await db.customSelect(sql).getSingle()).read<int>('n');
    return SizeEstimate.of(
      tracks: await count('SELECT COUNT(*) AS n FROM track'),
      events: await count('SELECT COUNT(*) AS n FROM play_event'),
      embeddings: options.includeEmbeddings ? await count('SELECT COUNT(*) AS n FROM embedding') : 0,
      audioBytes: sizes.values.fold(0, (a, b) => a + b),
      bytesPerSecond: bytesPerSecond,
    );
  }

  /// Streams the archive into [sink] and closes it. [onProgress] gets the
  /// number of bytes written after each entry.
  Future<Manifest> export(
    ByteSink sink, {
    ExportOptions options = const ExportOptions(),
    void Function(String entry, int bytesWritten)? onProgress,
  }) async {
    final sizes = await _audioSizes(options);
    final entryOf = <int, String>{};
    final tracksById = <int, Track>{};
    if (sizes.isNotEmpty) {
      for (final t in await db.tracksDao.byIds(sizes.keys.toList(), includeMissing: true)) {
        tracksById[t.id] = t;
        entryOf[t.id] = '$audioPrefix${t.id}/${t.fileName}';
      }
    }
    final data = await collect(audioEntries: entryOf, includeEmbeddings: options.includeEmbeddings);

    final zip = ZipWriter(sink, modified: clock.now().toUtc());
    final infos = <ManifestEntry>[];
    Future<void> put(String name, Uint8List bytes, {bool deflate = true}) async {
      final i = await zip.addBytes(name, bytes, deflate: deflate);
      infos.add(ManifestEntry(name: name, size: i.size, sha256: i.sha256));
      onProgress?.call(name, zip.position);
    }

    Uint8List json(Object? o) => Uint8List.fromList(utf8.encode(jsonEncode(o)));

    await put(tracksEntry, json([for (final t in data.tracks) t.toJson()]));
    await put(eventsEntry, json([for (final e in data.events) eventToJson(e)]));
    await put(
      ratingsEntry,
      json([
        for (final e in data.ratings.entries) [e.key, e.value],
      ]),
    );
    await put(playlistsEntry, json([for (final p in data.playlists) p.toJson()]));
    await put(queueEntry, json(data.queue?.toJson()));
    await put(booksEntry, json([for (final b in data.books) b.toJson()]));
    await put(settingsEntry, json(data.settings.toJson()));
    if (data.embeddings.isNotEmpty) {
      final index = {for (var i = 0; i < data.tracks.length; i++) data.tracks[i].id: i};
      final known = [
        for (final e in data.embeddings)
          if (index.containsKey(e.trackId)) e,
      ];
      await put(embeddingsEntry, encodeEmbeddings(known, index), deflate: false);
    }

    var audioFiles = 0, audioBytes = 0;
    for (final MapEntry(key: id, value: name) in entryOf.entries) {
      final i = await zip.addStream(name, audio!.open(tracksById[id]!.path), expectedSize: sizes[id]);
      infos.add(ManifestEntry(name: name, size: i.size, sha256: i.sha256));
      audioFiles++;
      audioBytes += i.size;
      onProgress?.call(name, zip.position);
    }

    final manifest = Manifest(
      formatVersion: oxbakFormatVersion,
      appVersion: options.appVersion,
      createdAt: clock.nowMs(),
      device: options.device,
      counts: {
        'tracks': data.tracks.length,
        'events': data.events.length,
        'ratings': data.ratings.length,
        'playlists': data.playlists.length,
        'playlistItems': data.playlists.fold(0, (a, p) => a + p.trackIds.length),
        'books': data.books.length,
        'bookmarks': data.books.fold(0, (a, b) => a + b.bookmarks.length),
        'embeddings': infos.any((e) => e.name == embeddingsEntry) ? data.embeddings.length : 0,
        'settings': data.settings.values.length,
        'audioFiles': audioFiles,
        'audioBytes': audioBytes,
      },
      entries: infos,
    );
    await zip.addBytes(manifestEntry, Uint8List.fromList(utf8.encode(jsonEncode(manifest.toJson()))), deflate: true);
    onProgress?.call(manifestEntry, zip.position);
    await zip.finish();
    return manifest;
  }
}
