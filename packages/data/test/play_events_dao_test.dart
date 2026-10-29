import 'package:oxwald_core/oxwald_core.dart';
import 'package:oxwald_data/oxwald_data.dart';
import 'package:test/test.dart';

import 'helpers.dart';

void main() {
  late OxwaldDatabase db;
  late PlayEventsDao dao;
  late int t1, t2;
  setUp(() async {
    db = openTestDb();
    dao = db.playEventsDao;
    final ids = await db.tracksDao.upsertAll([track('/1'), track('/2')]);
    t1 = ids[0];
    t2 = ids[1];
  });
  tearDown(() => db.close());

  const ctx = ListeningContext(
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
  );

  test('insert round-trips event with context', () async {
    final e = PlayEvent(
      id: 'u1',
      trackId: t1,
      startedAt: 10,
      endedAt: 20,
      playedMs: 40000,
      durationMs: 100000,
      endReason: EndReason.next,
      source: PlaySource.playlist,
      speed: 1.25,
      exitPositionMs: 40000,
      context: ctx,
    );
    await dao.insert(e);
    final got = (await dao.byId('u1'))!;
    expect(got.trackId, t1);
    expect(got.startedAt, 10);
    expect(got.endedAt, 20);
    expect(got.playedMs, 40000);
    expect(got.durationMs, 100000);
    expect(got.endReason, EndReason.next);
    expect(got.source, PlaySource.playlist);
    expect(got.speed, 1.25);
    expect(got.exitPositionMs, 40000);
    expect(got.context, ctx);
  });

  test('null context stays null; optional ctx fields default', () async {
    await dao.insert(event('n', t1));
    expect((await dao.byId('n'))!.context, isNull);
    await db.customStatement(
      "UPDATE play_event SET ctx_daypart='day', ctx_hour=12, "
      "ctx_daytype='workday', ctx_season='winter', ctx_doy=5 WHERE id='n'",
    );
    final c = (await dao.byId('n'))!.context!;
    expect(c.dayPart, DayPart.day);
    expect(c.weather, Weather.unknown);
    expect(c.place, Place.unknown);
    expect(c.output, AudioOutput.unknown);
    expect(c.isDark, isNull);
    expect(await dao.byId('missing'), isNull);
  });

  test('insert stores counted / quick_skip flags', () async {
    await dao.insert(event('s', t1, playedMs: 5000, endReason: EndReason.next));
    final row = await db
        .customSelect("SELECT counted, quick_skip FROM play_event WHERE id='s'")
        .getSingle();
    expect(row.read<bool>('counted'), isFalse);
    expect(row.read<bool>('quick_skip'), isTrue);
  });

  test('insert updates track_stats', () async {
    await dao.insert(event('a', t1, startedAt: 500, playedMs: 60000));
    await dao.insert(event('b', t1, startedAt: 100, playedMs: 40000));
    await dao.insert(
      event('c', t1, startedAt: 900, playedMs: 3000, endReason: EndReason.next),
    );
    await dao.insert(event('d', t1, startedAt: 700, playedMs: 31000));
    final s = (await db.statsDao.statsFor(t1))!;
    expect(s.plays, 3);
    expect(s.quickSkips, 1);
    expect(s.totalMs, 134000);
    expect(s.firstPlayed, 100);
    expect(s.lastPlayed, 700);
    expect(s.rating, Rating.none);
  });

  test('uncounted first event leaves first/last null', () async {
    await dao.insert(event('a', t1, playedMs: 1000));
    final s = (await db.statsDao.statsFor(t1))!;
    expect(s.plays, 0);
    expect(s.firstPlayed, isNull);
    expect(s.lastPlayed, isNull);
    expect(s.totalMs, 1000);
  });

  test('insert keeps rating and rolls back on duplicate id', () async {
    await db.statsDao.setRating(t1, Rating.like);
    await dao.insert(event('a', t1));
    await expectLater(dao.insert(event('a', t1)), throwsA(anything));
    final s = (await db.statsDao.statsFor(t1))!;
    expect(s.plays, 1);
    expect(s.rating, Rating.like);
  });

  test('recomputeStats rebuilds from events and keeps rating', () async {
    await dao.insert(event('a', t1, startedAt: 100));
    await dao.insert(
      event('b', t1, startedAt: 200, playedMs: 1000, endReason: EndReason.next),
    );
    await db.statsDao.setRating(t1, Rating.dislike);
    await db.customStatement(
      'UPDATE track_stats SET plays = 99, total_ms = 0, quick_skips = 7',
    );
    await dao.recomputeStats(t1);
    final s = (await db.statsDao.statsFor(t1))!;
    expect(s.plays, 1);
    expect(s.quickSkips, 1);
    expect(s.totalMs, 61000);
    expect(s.firstPlayed, 100);
    expect(s.lastPlayed, 100);
    expect(s.rating, Rating.dislike);
  });

  test('recomputeStats with no events zeroes the row', () async {
    await dao.recomputeStats(t2);
    final s = (await db.statsDao.statsFor(t2))!;
    expect(s.plays, 0);
    expect(s.totalMs, 0);
    expect(s.firstPlayed, isNull);
  });

  test('insertAllIgnoringDuplicates merges by id', () async {
    await dao.insert(event('a', t1, startedAt: 1));
    final n = await dao.insertAllIgnoringDuplicates([
      event('a', t1, startedAt: 1),
      event('b', t1, startedAt: 2),
      event('b', t1, startedAt: 2),
      event('c', t2, startedAt: 3),
      event('x', 9999, startedAt: 4),
    ]);
    expect(n, 2);
    expect((await db.statsDao.statsFor(t1))!.plays, 2);
    expect((await db.statsDao.statsFor(t2))!.plays, 1);
    expect(await dao.byId('x'), isNull);
    expect(await dao.insertAllIgnoringDuplicates(const []), 0);
  });

  test('eventsBetween is half-open, ordered, optionally per track', () async {
    await dao.insert(event('c', t1, startedAt: 300));
    await dao.insert(event('a', t1, startedAt: 100));
    await dao.insert(event('b', t2, startedAt: 200));
    await dao.insert(event('d', t2, startedAt: 400));
    expect(
      (await dao.eventsBetween(100, 400)).map((e) => e.id),
      ['a', 'b', 'c'],
    );
    expect(
      (await dao.eventsBetween(0, 1000, trackId: t2)).map((e) => e.id),
      ['b', 'd'],
    );
  });
}
