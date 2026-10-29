import 'dart:typed_data';

import 'package:oxwald_core/oxwald_core.dart';
import 'package:oxwald_data/oxwald_data.dart';
import 'package:oxwald_infra/oxwald_infra.dart';
import 'package:oxwald_library/oxwald_library.dart';
import 'package:test/test.dart';

import '../helpers.dart';

const day = 24 * 60 * 60 * 1000;
const root = '/storage/emulated/0';

class MemWriter implements PlaylistFileWriter {
  final files = <String, String>{};
  @override
  Future<void> writeString(String path, String content) async => files[path] = content;
}

class FixedMoods implements MoodProfileSource {
  FixedMoods(this.map);
  final Map<int, MoodProfile> map;
  var loads = 0;
  @override
  Future<Map<int, MoodProfile>> load() async {
    loads++;
    return map;
  }
}

void main() {
  final start = DateTime.utc(2026, 6, 1);
  late OxwaldDatabase db;
  late MemWriter writer;
  late PlaylistService svc;

  setUp(() {
    testClock.set(start);
    db = openTestDb();
    writer = MemWriter();
    svc = PlaylistService(db, writer: writer);
  });
  tearDown(() => db.close());

  Future<List<int>> addTracks(List<Track> tracks) => db.tracksDao.upsertAll(tracks);

  Future<int> playAt(int trackId, int startedAt, {bool counted = true}) async {
    await db.playEventsDao.insert(
      PlayEvent(
        id: 'e$trackId-$startedAt',
        trackId: trackId,
        startedAt: startedAt,
        endedAt: startedAt + 60000,
        playedMs: counted ? 60000 : 1000,
        durationMs: 200000,
        endReason: EndReason.completed,
        source: PlaySource.library,
      ),
    );
    return trackId;
  }

  List<int> ids(List<Track> l) => [for (final t in l) t.id];

  group('manual playlists', () {
    test('createFromTracks keeps order, drops unknown ids and repeats', () async {
      final [a, b, c] = await addTracks([track('/a.mp3'), track('/b.mp3'), track('/c.mp3')]);
      final id = await svc.createFromTracks('Mix', [c, a, 999, c, b], cover: '/cover.jpg');
      expect(ids(await svc.tracksOf(id)), [c, a, b]);
      expect((await db.playlistsDao.byId(id))!.cover, '/cover.jpg');
      final empty = await svc.createFromTracks('Empty', [999]);
      expect(await db.playlistsDao.count(empty), 0);
    });

    test('saveQueueAsPlaylist keeps repeats', () async {
      final [a, b] = await addTracks([track('/a.mp3'), track('/b.mp3')]);
      final id = await svc.saveQueueAsPlaylist([a, b, a], 'Очередь');
      expect(ids(await svc.tracksOf(id)), [a, b, a]);
      expect((await db.playlistsDao.byId(id))!.name, 'Очередь');
      expect((await db.playlistsDao.byId(id))!.isAuto, isFalse);
    });

    test('tracksOf skips missing files; unknown playlist is empty', () async {
      final [a, b] = await addTracks([track('/a.mp3'), track('/b.mp3')]);
      final id = await svc.createFromTracks('P', [a, b]);
      await db.tracksDao.markMissing([a], 1);
      expect(ids(await svc.tracksOf(id)), [b]);
      expect(await svc.tracksOf(12345), isEmpty);
    });

    test('duplicate check: «Уже есть 3 из 12»', () async {
      final all = await addTracks([for (var i = 0; i < 12; i++) track('/$i.mp3')]);
      final id = await svc.createFromTracks('P', [all[1], all[4], all[7]]);
      final check = await svc.checkDuplicates(id, [...all, 999]);
      expect(check.alreadyIn, [all[1], all[4], all[7]]);
      expect(check.toAdd, hasLength(9));
      expect(check.total, 12);

      // ask: nothing added, confirmation needed.
      final asked = await svc.addWithDuplicateCheck(id, all);
      expect(asked.needsConfirmation, isTrue);
      expect(asked.addedTrackIds, isEmpty);
      expect(asked.itemIds, isEmpty);
      expect(await db.playlistsDao.count(id), 3);

      // «добавить остальные».
      final rest = await svc.addWithDuplicateCheck(id, all, policy: DuplicatePolicy.skipDuplicates);
      expect(rest.needsConfirmation, isFalse);
      expect(rest.addedTrackIds, check.toAdd);
      expect(rest.itemIds, hasLength(9));
      expect(ids(await svc.tracksOf(id)), [all[1], all[4], all[7], ...check.toAdd]);
    });

    test('ask without duplicates adds directly; addAll adds repeats in input order', () async {
      final [a, b, c] = await addTracks([track('/a.mp3'), track('/b.mp3'), track('/c.mp3')]);
      final id = await svc.createFromTracks('P', [a]);
      final r = await svc.addWithDuplicateCheck(id, [b, b]);
      expect(r.needsConfirmation, isFalse);
      expect(r.addedTrackIds, [b]);
      final all = await svc.addWithDuplicateCheck(id, [c, a, 999, c], policy: DuplicatePolicy.addAll);
      expect(all.addedTrackIds, [c, a]);
      expect(ids(await svc.tracksOf(id)), [a, b, c, a]);
      // Everything already there: nothing to confirm, nothing added.
      final none = await svc.addWithDuplicateCheck(id, [a, b]);
      expect(none.needsConfirmation, isFalse);
      expect(none.addedTrackIds, isEmpty);
    });

    test('adding to an unknown or auto playlist throws', () async {
      final [a] = await addTracks([track('/a.mp3')]);
      expect(() => svc.addWithDuplicateCheck(777, [a]), throwsArgumentError);
      final auto = (await svc.ensureAutoPlaylists())[AutoPlaylistKind.liked]!;
      expect(() => svc.addWithDuplicateCheck(auto, [a]), throwsStateError);
    });
  });

  group('M3U', () {
    test('import resolves entries and reports unresolved ones', () async {
      final [a, b, c] = await addTracks([
        track('$root/Music/Кино/01.mp3', title: 'Группа крови', artist: 'Кино', durationMs: 285000),
        track('$root/Music/Rock/song.mp3', title: 'Song', artist: 'Band', durationMs: 180000),
        track('$root/Download/hidden.mp3', hidden: true),
      ]);
      const text =
          '﻿#EXTM3U\r\n#PLAYLIST:Дорога\r\n'
          '#EXTINF:285,Кино - Группа крови\r\n../Music/Кино/01.mp3\r\n'
          '#EXTINF:181,Band - Song\r\nC:\\Users\\me\\Music\\song.mp3\r\n'
          'file:///sdcard/Download/hidden.mp3\r\n'
          'http://radio/stream\r\n'
          '#EXTINF:100,Nobody - Nothing\r\n/gone/x.mp3\r\n'
          '../Music/Кино/01.mp3\r\n';
      final r = await svc.importM3u('$root/Playlists/road.m3u8', text);
      expect(r.name, 'Дорога');
      expect(r.added, 4);
      expect(r.resolution.trackIds, [a, b, c, a]);
      expect(r.unresolved.map((u) => (u.index, u.reason)), [
        (3, M3uUnresolvedReason.url),
        (4, M3uUnresolvedReason.notFound),
      ]);
      // Hidden tracks stay in manual playlists.
      expect(ids(await svc.tracksOf(r.playlistId)), [a, b, c, a]);
    });

    test('import name: explicit, else file stem; empty result still creates a playlist', () async {
      final r1 = await svc.importM3u('/sdcard/Lists/My list.m3u', 'nothing.mp3\n');
      expect(r1.name, 'My list');
      expect(r1.unresolved, hasLength(1));
      expect(await db.playlistsDao.count(r1.playlistId), 0);
      final r2 = await svc.importM3u('/x/a.m3u', '#PLAYLIST:Inner\n', name: 'Given');
      expect(r2.name, 'Given');
    });

    test('importM3uFile reads through the file-system port', () async {
      final [a] = await addTracks([track('$root/Music/a.mp3')]);
      final fs = FakeFs()..put('$root/Music/list.m3u8', '#EXTM3U\na.mp3\n');
      final r = await svc.importM3uFile('$root/Music/list.m3u8', fs);
      expect(r.resolution.trackIds, [a]);
      expect(r.name, 'list');
      expect(() => svc.importM3uFile('$root/none.m3u', fs), throwsArgumentError);
      expect(() => svc.importM3uFile('$root/Music', fs), throwsArgumentError);
      final big = _BigFs();
      expect(() => svc.importM3uFile('/big.m3u', big), throwsArgumentError);
    });

    test('export writes M3U8 via the writer, relative or absolute', () async {
      final [a, b] = await addTracks([
        track('$root/Music/a.mp3', title: 'A', artist: 'X', durationMs: 61000),
        track('$root/Music/sub/b.mp3', title: 'B'),
      ]);
      final id = await svc.createFromTracks('Rock: best', [a, b]);
      final path = await svc.exportM3u(id, '/sdcard/Playlists/');
      expect(path, '$root/Playlists/Rock_ best.m3u8');
      expect(
        writer.files[path],
        '#EXTM3U\n#PLAYLIST:Rock: best\n#EXTINF:61,X - A\n../Music/a.mp3\n#EXTINF:200,B\n../Music/sub/b.mp3\n',
      );
      final abs = await svc.exportM3u(id, '/', mode: M3uPathMode.absolute);
      expect(abs, '/Rock_ best.m3u8');
      expect(writer.files[abs], contains('\n$root/Music/sub/b.mp3\n'));
      // Round trip.
      final back = await svc.importM3u(path, writer.files[path]!);
      expect(back.resolution.trackIds, [a, b]);
    });

    test('export errors: no writer, unknown playlist', () async {
      expect(() => PlaylistService(db).exportM3u(1, '/x'), throwsStateError);
      expect(() => svc.exportM3u(42, '/x'), throwsArgumentError);
    });

    test('export of an autoplaylist evaluates it', () async {
      final [a] = await addTracks([track('$root/a.mp3')]);
      await svc.rate(a, Rating.like);
      final liked = (await svc.ensureAutoPlaylists())[AutoPlaylistKind.liked]!;
      final path = await svc.exportM3u(liked, root, mode: M3uPathMode.absolute);
      expect(path, '$root/Понравившиеся.m3u8');
      expect(writer.files[path], endsWith('$root/a.mp3\n'));
    });
  });

  group('autoplaylists', () {
    test('ensureAutoPlaylists creates every kind once, idempotently', () async {
      final first = await svc.ensureAutoPlaylists();
      expect(first.keys, AutoPlaylistKind.values);
      final rows = await db.playlistsDao.all();
      expect(rows, hasLength(7));
      expect(rows.every((r) => r.isAuto), isTrue);
      expect(rows.map((r) => r.name).toSet(), PlaylistService.defaultNames.values.toSet());
      for (final MapEntry(key: k, value: id) in first.entries) {
        expect(AutoRule.decode((await db.playlistsDao.byId(id))!.rule), AutoRule.defaults(k));
      }
      expect(await svc.ensureAutoPlaylists(), first);
      expect(await db.playlistsDao.all(), hasLength(7));
    });

    test('custom names and subsets', () async {
      final s = PlaylistService(db, names: {AutoPlaylistKind.liked: 'Liked'});
      final r = await s.ensureAutoPlaylists(kinds: [AutoPlaylistKind.liked, AutoPlaylistKind.moodSad]);
      expect(r.keys, [AutoPlaylistKind.liked, AutoPlaylistKind.moodSad]);
      expect((await db.playlistsDao.byId(r[AutoPlaylistKind.liked]!))!.name, 'Liked');
      expect((await db.playlistsDao.byId(r[AutoPlaylistKind.moodSad]!))!.name, 'Грустное');
    });

    test('old rules are re-encoded keeping parameters; duplicates removed; unreadable left alone', () async {
      final old = await db.playlistsDao.create('Часто', isAuto: true, rule: '{"type":"frequent","days":30}');
      final dup = await db.playlistsDao.create('Часто 2', isAuto: true, rule: '{"v":1,"type":"frequent"}');
      final future = await db.playlistsDao.create('Future', isAuto: true, rule: '{"v":9,"type":"liked"}');
      final manual = await db.playlistsDao.create('Manual', rule: '{"v":1,"type":"liked"}');
      final r = await svc.ensureAutoPlaylists();
      expect(r[AutoPlaylistKind.frequent], old);
      final rule = AutoRule.decode((await db.playlistsDao.byId(old))!.rule)!;
      expect((rule.days, rule.minPlays, rule.limit), (30, 3, 100));
      expect((await db.playlistsDao.byId(old))!.rule, rule.encode());
      expect(await db.playlistsDao.byId(dup), isNull);
      expect((await db.playlistsDao.byId(future))!.rule, '{"v":9,"type":"liked"}');
      expect(r[AutoPlaylistKind.liked], isNot(anyOf(future, manual)));
      expect(await svc.tracksOf(future), isEmpty);
    });

    test('liked: newest like first, unlikes drop out', () async {
      final [a, b, c, book] = await addTracks([
        track('/a.mp3'),
        track('/b.mp3'),
        track('/c.mp3'),
        track('/book.mp3', kind: TrackKind.book),
      ]);
      final liked = (await svc.ensureAutoPlaylists())[AutoPlaylistKind.liked]!;
      await svc.rate(b, Rating.like);
      testClock.advance(const Duration(hours: 1));
      await svc.rate(a, Rating.like);
      testClock.advance(const Duration(hours: 1));
      await svc.rate(c, Rating.like);
      await svc.rate(book, Rating.like);
      expect(ids(await svc.tracksOf(liked)), [c, a, b]);
      await svc.rate(a, Rating.none);
      expect(ids(await svc.tracksOf(liked)), [c, b]);
      expect(await db.statsDao.rating(a), Rating.none);
    });

    test('liked: likes set elsewhere are dated when first seen; stale times are dropped', () async {
      final [a, b] = await addTracks([track('/a.mp3'), track('/b.mp3')]);
      final liked = (await svc.ensureAutoPlaylists())[AutoPlaylistKind.liked]!;
      await svc.rate(a, Rating.like);
      testClock.advance(const Duration(hours: 1));
      await db.statsDao.setRating(b, Rating.like); // e.g. from another screen
      expect(ids(await svc.tracksOf(liked)), [b, a]);
      testClock.advance(const Duration(hours: 1));
      await svc.rate(a, Rating.like); // re-like → newest
      expect(ids(await svc.tracksOf(liked)), [a, b]);
      await db.statsDao.setRating(a, Rating.dislike);
      expect(ids(await svc.tracksOf(liked)), [b]);
      expect(await db.settingsDao.getString(PlaylistService.likedAtKey), isNot(contains('"$a"')));
    });

    test('liked: corrupt like-time storage is tolerated', () async {
      final [a] = await addTracks([track('/a.mp3')]);
      final liked = (await svc.ensureAutoPlaylists())[AutoPlaylistKind.liked]!;
      await db.statsDao.setRating(a, Rating.like);
      await db.settingsDao.setString(PlaylistService.likedAtKey, 'garbage');
      expect(ids(await svc.tracksOf(liked)), [a]);
      await db.settingsDao.setString(PlaylistService.likedAtKey, '{"x":1,"$a":"no"}');
      expect(ids(await svc.tracksOf(liked)), [a]);
    });

    test('recently added, frequent and never played', () async {
      final now = testClock.nowMs();
      final [oldT, newT, hot, warm, cold, book] = await addTracks([
        track('/old.mp3').copyWith(addedAt: now - 40 * day),
        track('/new.mp3').copyWith(addedAt: now - 2 * day),
        track('/hot.mp3').copyWith(addedAt: now - 100 * day),
        track('/warm.mp3').copyWith(addedAt: now - 100 * day),
        track('/cold.mp3').copyWith(addedAt: now - 100 * day),
        track('/book.mp3', kind: TrackKind.book).copyWith(addedAt: now - day),
      ]);
      for (var i = 0; i < 4; i++) {
        await playAt(hot, now - i * day);
      }
      for (var i = 0; i < 3; i++) {
        await playAt(warm, now - (i + 1) * day);
      }
      await playAt(warm, now - 200 * day);
      for (var i = 0; i < 5; i++) {
        await playAt(cold, now - (100 + i) * day); // outside 90 days
      }
      await playAt(newT, now, counted: false);
      final r = await svc.ensureAutoPlaylists();
      expect(ids(await svc.tracksOf(r[AutoPlaylistKind.recentlyAdded]!)), [newT]);
      expect(ids(await svc.tracksOf(r[AutoPlaylistKind.frequent]!)), [hot, warm]);
      expect(ids(await svc.tracksOf(r[AutoPlaylistKind.neverPlayed]!)), [newT, oldT]);
      expect(book, isPositive);
    });

    test('mood playlists use the mood source only when needed', () async {
      final [calm, loud, sad] = await addTracks([track('/calm.mp3'), track('/loud.mp3'), track('/sad.mp3')]);
      final moods = FixedMoods({
        calm: const MoodProfile(valence: 5, arousal: 2, relaxed: 0.9),
        loud: const MoodProfile(valence: 6, arousal: 8, party: 0.9),
        sad: const MoodProfile(valence: 2, arousal: 5, sad: 0.9),
      });
      final s = PlaylistService(db, moods: moods);
      final r = await s.ensureAutoPlaylists();
      expect(ids(await s.tracksOf(r[AutoPlaylistKind.moodCalm]!)), [calm]);
      expect(ids(await s.tracksOf(r[AutoPlaylistKind.moodEnergetic]!)), [loud]);
      expect(ids(await s.tracksOf(r[AutoPlaylistKind.moodSad]!)), [sad]);
      expect(moods.loads, 3);
      await s.tracksOf(r[AutoPlaylistKind.liked]!);
      expect(moods.loads, 3);
      // Without a source mood playlists are empty.
      expect(await svc.tracksOf(r[AutoPlaylistKind.moodCalm]!), isEmpty);
    });
  });

  group('covers', () {
    test('custom cover, collage of items, autoplaylist collage, unknown playlist', () async {
      final [a, b] = await addTracks([
        track('/a.mp3', album: 'A', coverRef: 'ca'),
        track('/b.mp3', album: 'B', coverRef: 'cb'),
      ]);
      final p = await svc.createFromTracks('P', [a, b, a]);
      expect(await svc.coverOf(p), const PlaylistCover.collage(['ca', 'cb']));
      await db.playlistsDao.setCover(p, '/img.png');
      expect(await svc.coverOf(p), const PlaylistCover.custom('/img.png'));
      await db.playlistsDao.setCover(p, '');
      expect((await svc.coverOf(p)).refs, ['ca', 'cb']);
      await svc.rate(b, Rating.like);
      final liked = (await svc.ensureAutoPlaylists())[AutoPlaylistKind.liked]!;
      expect((await svc.coverOf(liked)).refs, ['cb']);
      expect((await svc.coverOf(999)).isEmpty, isTrue);
    });
  });

  group('EmbeddingMoodSource', () {
    Uint8List halves(List<int> bits) {
      final b = ByteData(bits.length * 2);
      for (var i = 0; i < bits.length; i++) {
        b.setUint16(i * 2, bits[i], Endian.little);
      }
      return b.buffer.asUint8List();
    }

    Future<void> put(int trackId, List<int> mood, {String ver = 'm1', double v = 3, double a = 7}) =>
        db.embeddingsDao.put(
          EmbeddingRow(
            trackId: trackId,
            backbone: Uint8List(0),
            mood: halves(mood),
            style: Uint8List(0),
            valence: v,
            arousal: a,
            modelVer: ver,
            analyzedAt: 1,
          ),
        );

    test('decodes heads by layout; out-of-range or absent indices are null', () async {
      final [a, b] = await addTracks([track('/a.mp3'), track('/b.mp3')]);
      await put(a, [0x3800, 0x3C00, 0x3400]); // 0.5, 1.0, 0.25
      await put(b, [0x3A00], ver: 'm0'); // 0.75
      final src = EmbeddingMoodSource(
        db,
        layout: const MoodHeadLayout(relaxed: 0, sad: 1, happy: 2, aggressive: 5, party: -1),
      );
      final m = await src.load();
      expect(m.keys, unorderedEquals([a, b]));
      final pa = m[a]!;
      expect((pa.valence, pa.arousal), (3, 7));
      expect((pa.relaxed, pa.sad, pa.happy, pa.aggressive, pa.party), (0.5, 1.0, 0.25, null, null));
      expect(m[b]!.relaxed, 0.75);
      expect(m[b]!.sad, isNull);
      final only = await EmbeddingMoodSource(db, modelVer: 'm1').load();
      expect(only.keys, [a]);
      expect(only[a]!.relaxed, isNull);
      expect(only[a]!.valence, 3);
    });

    test('float16 decoding', () {
      expect(halfToDouble(0x0000), 0);
      expect(halfToDouble(0x8000), isZero);
      expect(halfToDouble(0x3C00), 1);
      expect(halfToDouble(0xC000), -2);
      expect(halfToDouble(0x7BFF), 65504);
      expect(halfToDouble(0x0400), closeTo(6.103515625e-5, 1e-12));
      expect(halfToDouble(0x0001), closeTo(5.960464477539063e-8, 1e-15));
      expect(halfToDouble(0x7C00), double.infinity);
      expect(halfToDouble(0xFC00), double.negativeInfinity);
      expect(halfToDouble(0x7E00).isNaN, isTrue);
      expect(decodeFloat16Le(Uint8List.fromList([0x00, 0x3C, 0x00, 0xC0, 0x7])), [1.0, -2.0]);
    });
  });
}

class _BigFs extends FakeFs {
  @override
  Future<FsStat?> stat(String path) async => const FsStat(size: PlaylistService.maxImportBytes + 1, mtimeMs: 1);
}
