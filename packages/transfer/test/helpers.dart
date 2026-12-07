import 'dart:convert';
import 'dart:typed_data';

import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:oxwald_core/oxwald_core.dart';
import 'package:oxwald_data/oxwald_data.dart';
import 'package:oxwald_transfer/oxwald_transfer.dart';

final testClock = FakeClock(DateTime.utc(2026, 10, 29, 12));

OxwaldDatabase openDb() {
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
  return OxwaldDatabase(NativeDatabase.memory(), clock: testClock);
}

Track mkTrack(
  String path, {
  String title = 'T',
  String artist = 'A',
  String album = 'Al',
  String? headHash,
  int durationMs = 200000,
  int size = 1000,
  TrackKind kind = TrackKind.music,
  int? folderId,
}) => Track(
  id: 0,
  path: path,
  size: size,
  mtime: 10,
  durationMs: durationMs,
  title: title,
  artist: artist,
  album: album,
  headHash: headHash,
  kind: kind,
  folderId: folderId,
  addedAt: 1,
);

PlayEvent mkEvent(
  String id,
  int trackId, {
  int startedAt = 1000,
  int playedMs = 60000,
  int durationMs = 200000,
  EndReason reason = EndReason.completed,
  bool ctx = false,
}) => PlayEvent(
  id: id,
  trackId: trackId,
  startedAt: startedAt,
  endedAt: startedAt + playedMs,
  playedMs: playedMs,
  durationMs: durationMs,
  endReason: reason,
  source: PlaySource.playlist,
  speed: 1.25,
  exitPositionMs: 5,
  context: ctx
      ? const ListeningContext(
          dayPart: DayPart.evening,
          hour: 20,
          dayType: DayType.weekend,
          season: Season.autumn,
          dayOfYear: 300,
          weather: Weather.rain,
          temperatureBucket: 2,
          isDark: true,
          place: Place.home,
          output: AudioOutput.headphones,
        )
      : null,
);

/// Inserts events with a single batch (fast) and recomputes stats of their tracks.
Future<void> insertEvents(OxwaldDatabase db, List<PlayEvent> events) async {
  await db.batch((b) => b.insertAll(db.playEvents, [for (final e in events) e.toCompanion()]));
  for (final t in {for (final e in events) e.trackId}) {
    await db.playEventsDao.recomputeStats(t);
  }
}

Future<Uint8List> exportBytes(
  OxwaldDatabase db, {
  ExportOptions options = const ExportOptions(),
  AudioProvider? audio,
}) async {
  final sink = MemorySink();
  await BackupExporter(db, audio: audio, clock: testClock).export(sink, options: options);
  return sink.toBytes();
}

Future<BackupReader> readerOf(Uint8List bytes) => BackupReader.open(MemorySource(bytes));

class MemoryAudio implements AudioProvider {
  MemoryAudio(this.files);

  final Map<String, Uint8List> files;

  @override
  Future<int?> sizeOf(String path) async => files[path]?.length;

  @override
  Stream<List<int>> open(String path) async* {
    final b = files[path]!;
    for (var i = 0; i < b.length; i += 7) {
      yield b.sublist(i, i + 7 > b.length ? b.length : i + 7);
    }
  }
}

class MemoryRestorer implements AudioRestorer {
  final Map<String, MemorySink> out = {};
  final Set<String> skip = {};

  @override
  Future<ByteSink?> create(String originalPath) async {
    if (skip.contains(originalPath)) return null;
    return out[originalPath] = MemorySink();
  }
}

Uint8List utf(String s) => Uint8List.fromList(utf8.encode(s));

const musicRoot = '/storage/emulated/0/Music';

/// A small but complete source library. Returns track ids in creation order.
Future<List<int>> seedSource(OxwaldDatabase db, {bool reverse = false}) async {
  final list = <Track>[
    for (var i = 0; i < 30; i++)
      mkTrack(
        '$musicRoot/a${i % 3}/t$i.mp3',
        title: 'Song $i',
        artist: 'Artist ${i % 5}',
        album: 'Album ${i % 3}',
        headHash: 'h$i',
        durationMs: 180000 + i * 1000,
      ),
    for (var c = 1; c <= 3; c++)
      mkTrack(
        '/storage/emulated/0/Books/b/ch$c.mp3',
        title: 'Chapter $c',
        artist: 'Auth',
        album: 'Book One',
        headHash: 'bh$c',
        durationMs: 600000,
        kind: TrackKind.book,
      ),
  ];
  final ordered = reverse ? list.reversed.toList() : list;
  final ids = await db.tracksDao.upsertAll(ordered);
  final byPath = {for (var i = 0; i < ordered.length; i++) ordered[i].path: ids[i]};
  return [for (final t in list) byPath[t.path]!];
}

/// Statistics, flags, playlists, books, queue, settings, embeddings on top of [seedSource].
Future<void> seedState(OxwaldDatabase db, List<int> ids) async {
  final events = <PlayEvent>[];
  for (var t = 0; t < 20; t++) {
    for (var k = 0; k < 3; k++) {
      events.add(
        mkEvent(
          'e$t-$k',
          ids[t],
          startedAt: 1000000 + t * 10000 + k * 100,
          playedMs: k == 2 ? 5000 : 120000,
          reason: k == 2 ? EndReason.next : EndReason.completed,
          ctx: k == 0,
        ),
      );
    }
  }
  await insertEvents(db, events);
  await db.statsDao.setRating(ids[0], Rating.like);
  await db.statsDao.setRating(ids[1], Rating.dislike);
  await db.tracksDao.setHidden([ids[2]], true);
  await db.tracksDao.setKindManual([ids[3]], TrackKind.book);

  final pl = await db.playlistsDao.create('Road');
  await db.playlistsDao.addTracks(pl, [ids[4], ids[5], ids[6], ids[5]]);
  await db.playlistsDao.create('Mood', isAuto: true, rule: '{"mood":"calm"}');

  final bookId = await db.booksDao.insertBook(
    const Book(
      id: 0,
      title: 'Book One',
      author: 'Auth',
      totalMs: 1800000,
      speed: 1.25,
      status: BookStatus.listening,
      positionMs: 700000,
      chapterIdx: 1,
      updatedAt: 5000,
    ),
  );
  await db.booksDao.setChapters(bookId, [
    for (var c = 0; c < 3; c++)
      BookChapter(bookId: bookId, idx: c, title: 'Ch ${c + 1}', trackId: ids[30 + c], startMs: 0, endMs: 600000),
  ]);
  await db.booksDao.addBookmark(bookId, 1000, note: 'start');
  await db.booksDao.addBookmark(bookId, 650000, note: 'quote');

  await db.queueStateDao.save(
    SavedQueue(
      itemsJson: jsonEncode([
        for (var i = 0; i < 3; i++) {'uid': i + 1, 'track_id': ids[10 + i], 'origin': 'user'},
      ]),
      shuffleItemsJson: jsonEncode([
        for (final i in [2, 0, 1]) {'uid': i + 1, 'track_id': ids[10 + i], 'origin': 'user'},
      ]),
      currentIdx: 1,
      seedsJson: jsonEncode([ids[10], ids[11]]),
      seenUntil: 1,
      modesJson: jsonEncode({'version': 1, 'repeat': 'off'}),
      positionMs: 4242,
    ),
  );

  await db.settingsDao.setString('ui.theme_mode', 'light');
  await db.settingsDao.setString('playback.crossfade_sec', '4');
  await db.settingsDao.setString('library.scan_roots', '["/sdcard/Music"]');
  for (var i = 0; i < 5; i++) {
    await db.embeddingsDao.put(
      EmbeddingRow(
        trackId: ids[i],
        backbone: Uint8List.fromList(List.generate(40, (j) => (i * 7 + j) & 255)),
        mood: Uint8List.fromList(List.generate(6, (j) => i + j)),
        style: Uint8List.fromList(List.generate(4, (j) => i * j)),
        valence: 0.25 + i / 10,
        arousal: 0.5,
        modelVer: 'm1',
        analyzedAt: 777 + i,
      ),
    );
  }
}

/// Everything user-visible, keyed by path so ids do not matter.
Future<Map<String, Object?>> snapshot(OxwaldDatabase db) async {
  final tracks = await loadAllTracks(db);
  final path = {for (final t in tracks) t.id: t.path};
  final stats = {for (final s in await db.statsDao.allStats()) path[s.trackId]!: s};
  final events = await db.playEventsDao.eventsBetween(0, 1 << 62);
  return {
    'tracks': tracks.length,
    'flags': [for (final t in tracks) '${t.path}|${t.hidden}|${t.kindManual}|${t.kind.name}'..toString()]..sort(),
    'stats': [
      for (final e in stats.entries)
        '${e.key}|${e.value.plays}|${e.value.quickSkips}|${e.value.totalMs}|${e.value.firstPlayed}|'
            '${e.value.lastPlayed}|${e.value.rating.value}',
    ]..sort(),
    'events': [
      for (final e in events)
        '${e.id}|${path[e.trackId]}|${e.startedAt}|${e.endedAt}|${e.playedMs}|${e.durationMs}|${e.exitPositionMs}|'
            '${e.endReason.name}|${e.source.name}|${e.speed}|${e.context?.hour}|${e.context?.weather.name}|'
            '${e.context?.isDark}',
    ]..sort(),
    'playlists': [
      for (final p in await db.playlistsDao.all())
        '${p.name}|${p.isAuto}|${p.rule}|${(await db.playlistsDao.items(p.id)).map((i) => path[i.trackId]).join(',')}',
    ],
    'books': [
      for (final b in await db.booksDao.allBooks())
        '${b.title}|${b.author}|${b.positionMs}|${b.chapterIdx}|${b.status.name}|${b.speed}|${b.updatedAt}|'
            '${(await db.booksDao.chapters(b.id)).map((c) => '${c.idx}:${path[c.trackId]}').join(',')}|'
            '${(await db.booksDao.bookmarksOf(b.id)).map((m) => '${m.positionMs}:${m.note}:${m.createdAt}').join(',')}',
    ],
    'settings': {
      for (final entry in (await db.settingsDao.all()).entries)
        if (!isInternalDeviceSetting(entry.key)) entry.key: entry.value,
    },
    'embeddings': [
      for (final e in await db.embeddingsDao.all())
        '${path[e.trackId]}|${e.backbone.join(',')}|${e.mood.join(',')}|${e.style.join(',')}|${e.valence}|'
            '${e.arousal}|${e.modelVer}|${e.analyzedAt}',
    ]..sort(),
  };
}

Future<String?> queueOf(OxwaldDatabase db) async {
  final q = await db.queueStateDao.load();
  if (q == null) return null;
  final path = {for (final t in await loadAllTracks(db)) t.id: t.path};
  final items = (jsonDecode(q.itemsJson) as List).map((i) => path[(i as Map)['track_id']]).join(',');
  final sh = q.shuffleItemsJson == null
      ? ''
      : (jsonDecode(q.shuffleItemsJson!) as List).map((i) => '${(i as Map)['uid']}').join(',');
  final seeds = (jsonDecode(q.seedsJson!) as List).map((i) => path[i]).join(',');
  return '$items|$sh|${q.currentIdx}|$seeds|${q.seenUntil}|${q.modesJson}|${q.positionMs}';
}
