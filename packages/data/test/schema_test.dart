import 'package:oxwald_core/oxwald_core.dart';
import 'package:oxwald_data/oxwald_data.dart';
import 'package:test/test.dart';

import 'helpers.dart';

void main() {
  late OxwaldDatabase db;
  setUp(() => db = openTestDb());
  tearDown(() => db.close());

  test('schema version 1 and all spec tables exist', () async {
    expect(db.schemaVersion, 1);
    final rows = await db
        .customSelect("SELECT name FROM sqlite_master WHERE type = 'table'")
        .get();
    final names = rows.map((r) => r.read<String>('name')).toSet();
    expect(
      names,
      containsAll([
        'track',
        'folder',
        'embedding',
        'play_event',
        'track_stats',
        'playlist',
        'playlist_item',
        'book',
        'book_chapter',
        'bookmark',
        'queue_state',
        'tag_backup',
        'download_cache',
        'settings',
      ]),
    );
  });

  test('indexes on track columns', () async {
    final rows = await db
        .customSelect(
          "SELECT name FROM sqlite_master WHERE type = 'index' "
          "AND tbl_name = 'track'",
        )
        .get();
    final names = rows.map((r) => r.read<String>('name')).toSet();
    expect(
      names,
      containsAll([
        'track_folder_idx',
        'track_head_hash_idx',
        'track_artist_idx',
        'track_album_idx',
      ]),
    );
  });

  test('foreign keys are enforced', () async {
    final fk = await db.customSelect('PRAGMA foreign_keys').getSingle();
    expect(fk.read<int>('foreign_keys'), 1);
    expect(
      () => db.statsDao.setRating(999, Rating.like),
      throwsA(anything),
    );
  });

  test('queue_state allows only id 1', () async {
    expect(
      () => db.customStatement(
        "INSERT INTO queue_state (id, items_json, current_idx, modes_json, "
        "position_ms) VALUES (2, '[]', 0, '{}', 0)",
      ),
      throwsA(anything),
    );
  });

  test('RatingConverter stores spec values', () {
    const c = RatingConverter();
    expect(c.toSql(Rating.dislike), -1);
    expect(c.toSql(Rating.like), 1);
    expect(c.fromSql(-1), Rating.dislike);
    expect(c.fromSql(0), Rating.none);
  });

  test('normalizeForSearch folds case and ё', () {
    expect(normalizeForSearch('  ЁЛКА Ёж Rock '), 'елка еж rock');
  });
}
