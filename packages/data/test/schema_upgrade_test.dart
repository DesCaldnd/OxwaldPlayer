import 'dart:io';

import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:oxwald_core/oxwald_core.dart';
import 'package:oxwald_data/oxwald_data.dart';
import 'package:test/test.dart';

import 'helpers.dart';

void main() {
  setUpAll(() => driftRuntimeOptions.dontWarnAboutMultipleDatabases = true);

  test('a fresh database starts at the current schema version', () async {
    final db = openTestDb();
    addTearDown(db.close);
    expect(await db.tracksDao.all(), isEmpty);
    final version = await db.customSelect('PRAGMA user_version').getSingle();
    expect(version.read<int>('user_version'), 2);
  });

  for (final (label, hasScanColumns, hasReplayGain) in [
    ('original schema', false, false),
    ('scanner schema', true, false),
    ('0.3.1 schema', true, true),
  ]) {
    test('version 1 $label upgrades in place and retains user data', () async {
      final temp = await Directory.systemTemp.createTemp('oxwald-migration-');
      addTearDown(() => temp.delete(recursive: true));
      final file = File('${temp.path}/oxwald.sqlite');
      final seed = OxwaldDatabase(NativeDatabase(file), clock: testClock);
      final folder = await seed.foldersDao.ensurePath('/Media/Collection');
      final ids = await seed.tracksDao.upsertAll([
        track('/Media/Collection/music.mp3', title: 'Song', artist: 'Artist', album: 'Album', folderId: folder),
        track('/Media/Collection/chapter.m4b', title: 'Chapter', kind: TrackKind.book, folderId: folder),
        track('/Media/Collection/offline.mp3', title: 'Unavailable', folderId: folder),
      ]);
      final book = await seed.booksDao.insertBook(
        Book(
          id: 0,
          title: 'Audiobook',
          author: 'Author',
          folderId: folder,
          totalMs: 200000,
          status: BookStatus.listening,
          positionMs: 70000,
          updatedAt: 1234,
        ),
      );
      await seed.booksDao.setChapters(book, [
        BookChapter(bookId: book, idx: 0, title: 'Chapter', trackId: ids[1], startMs: 0, endMs: 200000),
      ]);
      await seed.booksDao.addBookmark(book, 20000, note: 'Keep');
      final playlist = await seed.playlistsDao.create('Favorites');
      await seed.playlistsDao.addTracks(playlist, [ids.first]);
      await seed.playEventsDao.insert(event('kept', ids.first));
      await seed.statsDao.setRating(ids.first, Rating.like);
      await seed.settingsDao.setString('library.scan_roots', '["/Media"]');
      await seed.queueStateDao.save(
        const SavedQueue(itemsJson: '[]', currentIdx: 0, modesJson: '{}', positionMs: 5000),
      );
      // Earlier builds shared user_version=1 despite adding columns. Rebuild
      // each deployed table shape by removing only the later additions.
      await seed.customStatement('PRAGMA journal_mode = WAL');
      await seed.customStatement('PRAGMA user_version = 1');
      if (hasScanColumns) {
        await seed.foldersDao.setMtime(folder, 20);
        await seed.tracksDao.markMissing([ids.last], 30);
      } else {
        await seed.customStatement('DROP INDEX track_missing_idx');
        await seed.customStatement('ALTER TABLE folder DROP COLUMN mtime');
        await seed.customStatement('ALTER TABLE track DROP COLUMN missing_since');
      }
      if (hasReplayGain) {
        await seed.customStatement('UPDATE track SET rg_track_gain = -3.2 WHERE id = ?', [ids.first]);
      } else {
        for (final field in ['rg_track_gain', 'rg_album_gain', 'rg_track_peak', 'rg_album_peak']) {
          await seed.customStatement('ALTER TABLE track DROP COLUMN $field');
        }
      }
      await seed.close();

      OxwaldDatabase openConnection() => OxwaldDatabase(
        NativeDatabase.createInBackground(file, setup: (connection) => connection.execute('PRAGMA busy_timeout=5000')),
        clock: testClock,
      );
      final db = openConnection();
      final worker = openConnection();
      addTearDown(db.close);
      addTearDown(worker.close);
      final (music, workerMusic) = await (
        db.tracksDao.all(const TrackFilter(kind: TrackKind.music)),
        worker.tracksDao.all(const TrackFilter(kind: TrackKind.music)),
      ).wait;
      expect(workerMusic.map((track) => track.id), music.map((track) => track.id));
      expect(music.map((track) => track.id), unorderedEquals([ids.first, if (!hasScanColumns) ids.last]));
      final song = music.singleWhere((track) => track.id == ids.first);
      expect(
        (song.title, song.artist, song.album, song.rgTrackGain),
        ('Song', 'Artist', 'Album', hasReplayGain ? -3.2 : null),
      );
      final folders = await db.foldersDao.withDirectTrackCounts(kind: TrackKind.music);
      expect(folders.single.folder.id, folder);
      expect(folders.single.folder.mtime, hasScanColumns ? 20 : null);
      expect(await db.tracksDao.missingSince(ids.last), hasScanColumns ? 30 : null);
      expect((await db.booksDao.allBooks()).single.positionMs, 70000);
      expect((await db.booksDao.chapters(book)).single.trackId, ids[1]);
      expect((await db.booksDao.bookmarksOf(book)).single.note, 'Keep');
      expect((await db.playlistsDao.entries(playlist)).single.track.id, ids.first);
      final stats = (await db.statsDao.statsFor(ids.first))!;
      expect((stats.plays, stats.totalMs, stats.rating), (1, 60000, Rating.like));
      expect((await db.playEventsDao.byId('kept'))?.trackId, ids.first);
      expect((await db.queueStateDao.load())?.positionMs, 5000);
      expect(await db.settingsDao.getString('library.scan_roots'), '["/Media"]');
      final integrityErrors = await db.customSelect('PRAGMA foreign_key_check').get();
      expect(integrityErrors, isEmpty);
      final version = await db.customSelect('PRAGMA user_version').getSingle();
      expect(version.read<int>('user_version'), 2);
      final index = await db.customSelect("SELECT name FROM sqlite_master WHERE name = 'track_missing_idx'").get();
      expect(index, hasLength(1));
    });
  }
}
