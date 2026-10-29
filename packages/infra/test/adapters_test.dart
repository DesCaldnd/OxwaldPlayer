import 'package:oxwald_core/oxwald_core.dart';
import 'package:oxwald_data/oxwald_data.dart';
import 'package:oxwald_infra/oxwald_infra.dart';
import 'package:oxwald_player/oxwald_player.dart';
import 'package:test/test.dart';

import 'helpers.dart';

void main() {
  late OxwaldDatabase db;
  setUp(() => db = openTestDb());
  tearDown(() => db.close());

  Future<int> book({int totalMs = 100000}) =>
      db.booksDao.insertBook(Book(id: 0, title: 'B', totalMs: totalMs, updatedAt: 1));

  group('DbPlayEventSink', () {
    test('inserts events and updates stats; drops unknown tracks and duplicates', () async {
      final id = (await db.tracksDao.upsertAll([track('/a.mp3')])).single;
      final sink = DbPlayEventSink(db);
      await sink.add(event('e1', id));
      await sink.add(event('e1', id));
      await sink.add(event('e2', 999));
      expect(await db.playEventsDao.byId('e1'), isNotNull);
      expect(await db.playEventsDao.byId('e2'), isNull);
      expect((await db.statsDao.statsFor(id))!.plays, 1);
    });

    test('works as the PlayTracker sink', () async {
      final id = (await db.tracksDao.upsertAll([track('/a.mp3')])).single;
      final clock = FakeClock(DateTime.utc(2026));
      final tracker = PlayTracker(sink: DbPlayEventSink(db), clock: clock, idGenerator: () => 'x');
      tracker.trackStarted(trackId: id, durationMs: 200000, source: PlaySource.library);
      for (var s = 1; s <= 40; s++) {
        clock.advance(const Duration(seconds: 1));
        tracker.position(s * 1000);
      }
      tracker.ended(EndReason.completed);
      await tracker.flushOnShutdown();
      expect((await db.statsDao.statsFor(id))!.plays, 1);
    });
  });

  group('DbSpeedStore', () {
    test('music speed and keep pitch in settings, book speed in book table', () async {
      final store = DbSpeedStore(db);
      expect(await store.musicSpeed(), isNull);
      expect(await store.keepPitch(), isNull);
      await store.setMusicSpeed(1.25);
      await store.setKeepPitch(false);
      expect(await store.musicSpeed(), 1.25);
      expect(await store.keepPitch(), isFalse);

      final b = await book();
      expect(await store.bookSpeed(b), 1.0);
      expect(await store.bookSpeed(404), isNull);
      await store.setBookSpeed(b, 1.75);
      await store.setBookSpeed(404, 2);
      expect(await store.bookSpeed(b), 1.75);
      expect((await db.booksDao.bookById(b))!.speed, 1.75);
    });

    test('SpeedController over the store: book speed independent of music', () async {
      final b = await book();
      final c = SpeedController(DbSpeedStore(db));
      await c.setSpeed(const SpeedTarget.music(), 1.5);
      expect(await c.effectiveSpeedFor(SpeedTarget.book(b)), 1.0);
      await c.increment(SpeedTarget.book(b));
      c.invalidate();
      expect(await c.effectiveSpeedFor(SpeedTarget.book(b)), 1.05);
      expect(await c.effectiveSpeedFor(const SpeedTarget.music()), 1.5);
      expect(await c.keepPitch(), isTrue);
      await c.dispose();
    });
  });

  group('DbBookProgressStore', () {
    BookProgress at(int bookId, int pos, {int ch = 0}) =>
        BookProgress(bookId: bookId, positionMs: pos, chapterIdx: ch, savedAt: 0);

    test('saves position and derives status', () async {
      final b = await book();
      final store = DbBookProgressStore(db);
      await store.save(at(b, 0));
      expect((await db.booksDao.bookById(b))!.status, BookStatus.listening);
      await store.save(at(b, 50000, ch: 2));
      var s = (await db.booksDao.bookById(b))!;
      expect((s.positionMs, s.chapterIdx, s.status), (50000, 2, BookStatus.listening));
      await store.save(at(b, 98000, ch: 3));
      expect((await db.booksDao.bookById(b))!.status, BookStatus.finished);
      await store.save(at(b, 0));
      s = (await db.booksDao.bookById(b))!;
      expect((s.positionMs, s.status), (0, BookStatus.finished), reason: 'position 0 never demotes');
      await store.save(at(b, 10000));
      expect((await db.booksDao.bookById(b))!.status, BookStatus.listening, reason: 're-listening');
      await store.save(at(404, 1));
    });

    test('book with unknown length stays listening', () async {
      final b = await book(totalMs: 0);
      await DbBookProgressStore(db).save(at(b, 5000));
      expect((await db.booksDao.bookById(b))!.status, BookStatus.listening);
    });

    test('works with BookAutosave', () async {
      final b = await book();
      final auto = BookAutosave(store: DbBookProgressStore(db));
      auto.playing(b, positionMs: 1000);
      await auto.exit(positionMs: 99000, chapterIdx: 1);
      final s = (await db.booksDao.bookById(b))!;
      expect((s.positionMs, s.chapterIdx, s.status), (99000, 1, BookStatus.finished));
    });
  });
}
