import 'package:oxwald_core/oxwald_core.dart';
import 'package:oxwald_transfer/oxwald_transfer.dart';
import 'package:test/test.dart';

import 'helpers.dart';

CatalogTrack cat(
  int id,
  String path, {
  String title = 'Song',
  String artist = 'Artist',
  String? hash,
  int duration = 200000,
}) => CatalogTrack(id: id, path: path, size: 1, headHash: hash, durationMs: duration, title: title, artist: artist);

Track tgt(
  int id,
  String path, {
  String title = 'Song',
  String artist = 'Artist',
  String? hash,
  int duration = 200000,
}) => mkTrack(path, title: title, artist: artist, headHash: hash, durationMs: duration).copyWith(id: id);

void main() {
  group('TrackMatcher cascade', () {
    test('1. path (with storage aliases), also when the tags differ', () {
      final m = TrackMatcher([tgt(1, '/storage/emulated/0/Music/a.mp3', title: 'Other', hash: 'zz')]);
      final r = m.match([cat(10, '/sdcard/Music/a.mp3', hash: 'h')]);
      expect(r.matches.single.method, MatchMethod.path);
      expect(r.idMap, {10: 1});
    });

    test('a path hit with a clearly different file is not trusted', () {
      final m = TrackMatcher([tgt(1, '/m/a.mp3', hash: 'other', duration: 90000)]);
      final r = m.match([cat(10, '/m/a.mp3', hash: 'h', title: 'Different')]);
      expect(r.unmatched, hasLength(1));
      // ...but equal head hashes make it the same file whatever the duration says.
      final r2 = TrackMatcher([tgt(1, '/m/a.mp3', hash: 'h', duration: 90000)]).match([cat(10, '/m/a.mp3', hash: 'h')]);
      expect(r2.matches.single.method, MatchMethod.path);
    });

    test('2. moved file: head hash + duration within 1 s', () {
      final m = TrackMatcher([tgt(1, '/new/place/a.mp3', hash: 'h', duration: 200800, title: 'Renamed')]);
      final r = m.match([cat(10, '/old/a.mp3', hash: 'h')]);
      expect(r.matches.single.method, MatchMethod.hash);
      final far = m.match([cat(10, '/old/a.mp3', hash: 'h', duration: 202000, title: 'Nope')]);
      expect(far.unmatched, hasLength(1));
    });

    test('3. re-encoded: artist + title (case/ё-insensitive) + duration within 2 s', () {
      final m = TrackMatcher([tgt(1, '/x.ogg', title: 'ЁЛКА', artist: 'Группа', hash: 'new', duration: 201500)]);
      final ok = m.match([cat(10, '/old.mp3', title: 'елка', artist: 'ГРУППА', hash: 'old')]);
      expect(ok.matches.single.method, MatchMethod.tags);
      final late = m.match([cat(10, '/old.mp3', title: 'елка', artist: 'группа', duration: 198000)]);
      expect(late.unmatched, hasLength(1));
      final noTitle = TrackMatcher([tgt(2, '/y.mp3', title: '')]).match([cat(11, '/z.mp3', title: '')]);
      expect(noTitle.unmatched, hasLength(1));
    });

    test('missing track is reported with its identity', () {
      final r = TrackMatcher([tgt(1, '/a.mp3')]).match([cat(10, '/gone.mp3', title: 'Gone', artist: 'X', hash: 'q')]);
      expect(r.matches, isEmpty);
      expect(r.unmatched.single.title, 'Gone');
      expect(r.total, 1);
    });

    test('free candidates are preferred to claimed ones; closest duration wins', () {
      final m = TrackMatcher([
        tgt(1, '/a/1.mp3', hash: 'h', duration: 200000),
        tgt(2, '/a/2.mp3', hash: 'h', duration: 200400),
      ]);
      final r = m.match([
        cat(10, '/o/1.mp3', hash: 'h', duration: 200350),
        cat(11, '/o/2.mp3', hash: 'h', duration: 200350),
      ]);
      expect(r.idMap, {10: 2, 11: 1});
      // Only one candidate: both sources share it rather than being lost.
      final one = TrackMatcher([
        tgt(1, '/a/1.mp3', hash: 'h'),
      ]).match([cat(10, '/o/1.mp3', hash: 'h'), cat(11, '/o/2.mp3', hash: 'h')]);
      expect(one.idMap, {10: 1, 11: 1});
    });

    test('4 830 tracks, 18 missing: the report line', () async {
      final target = [for (var i = 0; i < 4812; i++) tgt(i + 1, '/m/$i.mp3', title: 't$i', hash: 'h$i')];
      final sources = [for (var i = 0; i < 4830; i++) cat(i + 1, '/old/$i.mp3', title: 't$i', hash: 'h$i')];
      final m = TrackMatcher(target).match(sources);
      expect(m.matches, hasLength(4812));
      expect(m.count(MatchMethod.hash), 4812);
      expect(m.unmatched, hasLength(18));
      final report = ImportReport(
        match: m,
        eventsAdded: 0,
        eventsDuplicate: 0,
        eventsUnmatched: 0,
        statsRecomputed: 0,
        ratingsApplied: 0,
        ratingConflicts: 0,
        tagsUpdated: 0,
        flagsUpdated: 0,
        playlistsCreated: 0,
        playlistsMerged: 0,
        playlistItemsAdded: 0,
        booksCreated: 0,
        booksUpdated: 0,
        booksSkipped: 0,
        bookmarksAdded: 0,
        settingsApplied: 0,
        queueRestored: false,
        embeddingsImported: 0,
        audioRestored: 0,
      );
      expect(report.summaryRu, 'Сопоставлено 4 812 из 4 830, 18 не найдено');
    });
  });

  group('import end to end', () {
    test('moved, re-encoded and missing tracks keep their statistics', () async {
      final src = openDb(), dst = openDb();
      addTearDown(src.close);
      addTearDown(dst.close);
      final ids = await src.tracksDao.upsertAll([
        mkTrack('/old/same.mp3', title: 'Same', headHash: 'h1'),
        mkTrack('/old/moved.mp3', title: 'Moved', headHash: 'h2'),
        mkTrack('/old/enc.mp3', title: 'Encoded', artist: 'Band', headHash: 'h3', durationMs: 240000),
        mkTrack('/old/gone.mp3', title: 'Gone', headHash: 'h4'),
      ]);
      await insertEvents(src, [for (var i = 0; i < 4; i++) mkEvent('ev$i', ids[i], startedAt: 5000 + i)]);
      await dst.tracksDao.upsertAll([
        mkTrack('/old/same.mp3', title: 'Same', headHash: 'h1'),
        mkTrack('/new/dir/moved_renamed.mp3', title: 'Moved', headHash: 'h2'),
        mkTrack('/new/enc.m4a', title: 'Encoded', artist: 'Band', headHash: 'other', durationMs: 241500),
        mkTrack('/new/unrelated.mp3', title: 'Unrelated', headHash: 'h9'),
      ]);
      final report = await BackupImporter(dst).import(await readerOf(await exportBytes(src)));
      expect(report.summaryRu, 'Сопоставлено 3 из 4, 1 не найдено');
      expect(
        (
          report.match.count(MatchMethod.path),
          report.match.count(MatchMethod.hash),
          report.match.count(MatchMethod.tags),
        ),
        (1, 1, 1),
      );
      expect(report.unmatched.single.path, '/old/gone.mp3');
      expect(report.eventsAdded, 3);
      expect(report.eventsUnmatched, 1);
      final stats = {
        for (final s in await dst.statsDao.allStats()) (await dst.tracksDao.byId(s.trackId))!.title: s.plays,
      };
      expect(stats, {'Same': 1, 'Moved': 1, 'Encoded': 1});
    });
  });
}
