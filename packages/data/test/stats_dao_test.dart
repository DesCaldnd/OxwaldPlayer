import 'package:drift/drift.dart' show Variable;
import 'package:oxwald_core/oxwald_core.dart';
import 'package:oxwald_data/oxwald_data.dart';
import 'package:test/test.dart';

import 'helpers.dart';

void main() {
  late OxwaldDatabase db;
  late StatsDao dao;
  late List<int> ids;
  setUp(() async {
    db = openTestDb();
    dao = db.statsDao;
    ids = await db.tracksDao.upsertAll([track('/1'), track('/2'), track('/3')]);
  });
  tearDown(() => db.close());

  test('rating defaults to none', () async {
    expect(await dao.rating(ids[0]), Rating.none);
    expect(await dao.statsFor(ids[0]), isNull);
  });

  test('setRating creates and updates, keeping counters', () async {
    await dao.setRating(ids[0], Rating.like);
    expect(await dao.rating(ids[0]), Rating.like);
    await db.playEventsDao.insert(event('e', ids[0]));
    await dao.setRating(ids[0], Rating.dislike);
    final s = (await dao.statsFor(ids[0]))!;
    expect(s.rating, Rating.dislike);
    expect(s.plays, 1);
    final raw = await db
        .customSelect('SELECT rating FROM track_stats WHERE track_id = ?',
            variables: [Variable.withInt(ids[0])])
        .getSingle();
    expect(raw.read<int>('rating'), -1);
  });

  test('ratings returns only rated tracks', () async {
    await dao.setRating(ids[0], Rating.like);
    await dao.setRating(ids[1], Rating.none);
    await dao.setRating(ids[2], Rating.dislike);
    expect(await dao.ratings(ids), {
      ids[0]: Rating.like,
      ids[2]: Rating.dislike,
    });
  });

  test('watchStatsFor and allStats', () async {
    final exp = expectLater(
      dao.watchStatsFor(ids[0]).map((s) => s?.rating),
      emitsInOrder([null, Rating.like]),
    );
    await Future<void>.delayed(const Duration(milliseconds: 20));
    await dao.setRating(ids[0], Rating.like);
    await exp;
    expect(await dao.allStats(), hasLength(1));
  });
}
