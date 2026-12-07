// drift is a dependency of oxwald_data (same pub workspace); only the test imports it directly.
// ignore_for_file: depend_on_referenced_packages
import 'dart:io';

import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:oxwald_app/integration/playback/playback_service.dart';
import 'package:oxwald_core/oxwald_core.dart';
import 'package:oxwald_data/oxwald_data.dart';
import 'package:oxwald_infra/oxwald_infra.dart';

import 'harness.dart';

BookChapter _ch(int idx, int start, int end, int trackId) =>
    BookChapter(bookId: 0, idx: idx, title: 'Ch $idx', trackId: trackId, startMs: start, endMs: end);

/// Single-file book (200 s) with chapters 0–60 s, 60–150 s, 150–200 s.
Future<({int bookId, int trackId})> _m4b(Harness h, {int savedMs = 0}) async {
  final folder = await h.db.foldersDao.ensurePath('/books/m4b');
  final trackId = (await h.addTracks(['m4b'], kind: TrackKind.book, folderId: folder)).single;
  final bookId = await h.db.booksDao.insertBook(
    Book(id: 0, title: 'M4B', folderId: folder, totalMs: 200000, updatedAt: 1),
  );
  await h.db.booksDao.setChapters(bookId, [
    _ch(0, 0, 60000, trackId),
    _ch(1, 60000, 150000, trackId),
    _ch(2, 150000, 200000, trackId),
  ]);
  if (savedMs > 0) await h.db.booksDao.savePosition(bookId, positionMs: savedMs, chapterIdx: 0);
  return (bookId: bookId, trackId: trackId);
}

void main() {
  late Harness h;

  setUp(() {
    h = Harness();
    h.start();
  });

  tearDown(() => h.close());

  Future<Book> book(int id) async => (await h.db.booksDao.bookById(id))!;

  group('chapters as queue items', () {
    test('M4B chapters become engine clips, played gaplessly with the book source and speed', () async {
      final b = await _m4b(h);
      final music = await h.addTracks(['song']);
      await h.service.playTracks(music);
      await h.service.setSpeed(1.5);
      await h.service.setOrder(QueueOrder.shuffle);

      await h.service.playBook(b.bookId);
      await h.settle();
      final q = h.service.queue.state;
      expect(q.items.map((i) => i.trackId), [b.trackId, b.trackId, b.trackId]);
      expect(q.order, QueueOrder.sequential);
      expect(q.sourceLabel, 'M4B');
      expect(h.engine.current!.startMs, 0);
      expect(h.engine.current!.endMs, 60000);
      expect(h.engine.current!.durationMs, 60000);
      expect(h.engine.next!.startMs, 60000);
      expect(h.engine.next!.endMs, 150000);
      expect(h.service.snapshot.durationMs, 60000);
      expect(h.engine.speed, 1.0, reason: 'books never inherit the music speed');
      await h.service.setSpeed(2.0);
      expect((await book(b.bookId)).speed, 2.0);

      await h.playToEnd();
      expect(h.service.queue.state.currentIndex, 1);
      expect(h.engine.next!.endMs, isNull, reason: 'last chapter runs to the end of the file');
      final ev = (await h.events()).last;
      expect(ev.source, PlaySource.book);
      expect(ev.durationMs, 60000);
      expect(h.engine.speed, 2.0);
    });

    test('a book without chapter rows plays its folder files in natural order', () async {
      final folder = await h.db.foldersDao.ensurePath('/books/multi');
      final ids = await h.addTracks(['p10', 'p2', 'p1'], kind: TrackKind.book, folderId: folder, durationMs: 50000);
      final bookId = await h.db.booksDao.insertBook(
        Book(id: 0, title: 'Multi', folderId: folder, totalMs: 150000, updatedAt: 1),
      );
      await h.service.playBook(bookId, positionMs: 60000);
      await h.settle();
      expect(h.service.queue.state.items.map((i) => i.trackId), [ids[2], ids[1], ids[0]]);
      expect(h.currentTrackId, ids[1]);
      expect(h.engine.position, 10000);
      expect(h.engine.current!.endMs, isNull);
    });

    test('seekBook moves across chapters and bookPosition follows; both are inert without a book', () async {
      await h.service.seekBook(1000);
      expect(h.service.bookPosition, isNull);
      final b = await _m4b(h);
      await h.service.playBook(b.bookId);
      await h.settle();
      await h.service.seekBook(100000);
      await h.settle();
      expect(h.service.bookPosition, (bookId: b.bookId, chapterIdx: 1, positionMs: 100000, totalMs: 200000));
      expect(h.service.snapshot.playing, isTrue);
    });

    test('fromChapter starts inside that chapter without rewind; unknown books are reported', () async {
      final b = await _m4b(h, savedMs: 100000);
      await h.service.playBook(b.bookId, fromChapter: 2, positionMs: 5000);
      await h.settle();
      expect(h.service.queue.state.currentIndex, 2);
      expect(h.engine.position, 5000);

      await h.service.playBook(9999);
      expect(h.errors.single.message, contains('9999'));
    });
  });

  group('music modes and queue', () {
    test('a book plays in order without repeat and gives the music modes back afterwards', () async {
      final b = await _m4b(h);
      final music = await h.addTracks(['a', 'b', 'c']);
      await h.service.playTracks(music);
      await h.service.setOrder(QueueOrder.shuffle);
      await h.service.setRepeat(RepeatMode.all);
      await h.service.setSourceMode(QueueSourceMode.recommendations);

      await h.service.playBook(b.bookId);
      await h.settle();
      var q = h.service.queue.state;
      expect((q.order, q.repeat, q.source), (QueueOrder.sequential, RepeatMode.off, QueueSourceMode.normal));
      await h.service.setOrder(QueueOrder.shuffle);
      await h.service.reshuffle();
      await h.service.setSourceMode(QueueSourceMode.recommendations);
      q = h.service.queue.state;
      expect((q.order, q.source), (QueueOrder.sequential, QueueSourceMode.normal), reason: 'ignored for books');

      await h.service.playTracks(music, startIndex: 1);
      await h.settle();
      q = h.service.queue.state;
      expect((q.order, q.repeat, q.source), (QueueOrder.shuffle, RepeatMode.all, QueueSourceMode.recommendations));
      expect(h.currentTrackId, music[1]);
      expect(q.items.map((i) => i.trackId), [
        music[1],
      ], reason: 'wave: only the chosen track, not the rest of the list');
      expect(await h.db.settingsDao.getString(PlaybackService.musicKey), isNull);
    });

    test('resumeMusic returns to the music queue, position and source put aside by the book', () async {
      final b = await _m4b(h);
      final music = await h.addTracks(['a', 'b', 'c']);
      expect(await h.service.resumeMusic(), isFalse);
      await h.service.playTracks(music, startIndex: 1, source: PlaySource.playlist);
      await h.service.setRepeat(RepeatMode.one);
      await h.play(20000);
      await h.service.playBook(b.bookId);
      await h.play(5000);
      await h.service.playBook(b.bookId, fromChapter: 2);
      await h.settle();

      expect(await h.service.resumeMusic(), isTrue);
      await h.settle();
      expect(h.currentTrackId, music[1]);
      expect(h.engine.position, 20000);
      expect(h.engine.current!.endMs, isNull);
      expect(h.service.snapshot.playing, isTrue);
      expect(h.service.snapshot.repeat, RepeatMode.one);
      expect(h.service.queue.state.items.map((i) => i.trackId), music);
      await h.play(1000);
      await h.service.next();
      await h.settle();
      expect((await h.events()).last.source, PlaySource.playlist);
      expect(await h.service.resumeMusic(), isFalse);
    });

    test('an unreadable music snapshot is dropped', () async {
      await h.db.settingsDao.setString(PlaybackService.musicKey, '{"state": 1}');
      expect(await h.service.resumeMusic(), isFalse);
      expect(await h.db.settingsDao.getString(PlaybackService.musicKey), isNull);
    });
  });

  group('progress and rewind', () {
    test('saved position resumes with the rewind, crossing into the previous chapter', () async {
      final b = await _m4b(h, savedMs: 61000);
      await h.service.playBook(b.bookId);
      await h.settle();
      expect(h.service.queue.state.currentIndex, 0);
      expect(h.engine.position, 58000);
      expect(h.service.snapshot.playing, isTrue);
    });

    test('the rewind follows AppSettings.resumeRewindSec', () async {
      final b = await _m4b(h, savedMs: 100000);
      await AppSettings(h.db).set(AppSettings.resumeRewindSec, 10);
      await h.service.playBook(b.bookId);
      await h.settle();
      expect(h.service.queue.state.currentIndex, 1);
      expect(h.engine.position, 30000);
    });

    test('progress is saved periodically while playing, on pause and at the end', () async {
      final b = await _m4b(h);
      await h.service.playBook(b.bookId);
      await h.play(10000);
      await Future<void>.delayed(const Duration(milliseconds: 60));
      await h.settle();
      expect((await book(b.bookId)).positionMs, 10000);

      await h.playToEnd();
      await h.play(5000);
      await h.service.playPause();
      await h.settle();
      var saved = await book(b.bookId);
      expect(saved.positionMs, 65000);
      expect(saved.chapterIdx, 1);
      expect(saved.status, BookStatus.listening);

      await h.service.playPause();
      await h.playToEnd();
      await h.playToEnd();
      await h.settle();
      saved = await book(b.bookId);
      expect(saved.positionMs, 200000);
      expect(saved.status, BookStatus.finished);
    });

    test('resume after a pause rewinds, across the chapter start if needed', () async {
      final b = await _m4b(h);
      await h.service.playBook(b.bookId);
      await h.play(10000);
      await h.service.playPause();
      await h.service.playPause();
      await h.settle();
      expect(h.engine.position, 7000);

      await h.playToEnd();
      await h.play(1000);
      await h.service.playPause();
      await h.service.playPause();
      await h.settle();
      expect(h.service.queue.state.currentIndex, 0);
      expect(h.engine.position, 58000);
      expect(h.service.snapshot.playing, isTrue);
    });

    test('flush saves the current book position; switching to music closes the book', () async {
      final b = await _m4b(h);
      final music = await h.addTracks(['song']);
      await h.service.playBook(b.bookId);
      await h.play(3000);
      await h.service.flush();
      expect((await book(b.bookId)).positionMs, 3000);
      await h.play(2000);
      await h.service.playTracks(music);
      await h.settle();
      expect((await book(b.bookId)).positionMs, 5000);
    });
  });

  group('skip back / forward', () {
    test('books skip −15/+30 s across chapter boundaries', () async {
      final b = await _m4b(h);
      await h.service.playBook(b.bookId);
      await h.play(50000);
      await h.service.skipForward();
      await h.settle();
      expect(h.service.queue.state.currentIndex, 1);
      expect(h.engine.position, 20000);
      expect(h.service.snapshot.playing, isTrue);

      await h.service.skipBack();
      expect(h.service.queue.state.currentIndex, 1);
      expect(h.engine.position, 5000);
      await h.service.skipBack();
      await h.settle();
      expect(h.service.queue.state.currentIndex, 0);
      expect(h.engine.position, 50000);
    });

    test('music skips within the track using the settings', () async {
      final ids = await h.addTracks(['a']);
      await AppSettings(h.db).set(AppSettings.skipForwardSec, 10);
      await h.service.playTracks(ids);
      await h.play(20000);
      await h.service.skipForward();
      expect(h.engine.position, 30000);
      await h.service.skipBack();
      expect(h.engine.position, 15000);
    });
  });

  group('missing files', () {
    test('only a file that does not exist is marked missing', () async {
      final ids = await h.addTracks(['gone', 'broken', 'ok']);
      final drm = await h.addTracks(['drm'], drm: true);
      h.engine.throwOnLoad.addAll(['/m/gone.mp3', '/m/broken.mp3']);
      h.missingFiles.add('/m/gone.mp3');
      await h.service.playTracks([...ids, ...drm]);
      await h.settle();
      expect(h.currentTrackId, ids[2]);
      expect(await h.db.tracksDao.missingSince(ids[0]), h.clock.nowMs());
      expect(await h.db.tracksDao.missingSince(ids[1]), isNull);

      await h.service.next();
      await h.settle();
      expect(await h.db.tracksDao.missingSince(drm[0]), isNull);
    });

    test('a playback error is marked missing when the file vanished', () async {
      final ids = await h.addTracks(['a', 'b']);
      await h.service.playTracks(ids);
      await h.play(1000);
      h.missingFiles.add('/m/a.mp3');
      h.engine.failCurrent('file not found');
      await h.settle();
      expect(await h.db.tracksDao.missingSince(ids[0]), isNotNull);
      expect(h.currentTrackId, ids[1]);
    });
  });

  group('restore', () {
    late Directory dir;
    late File file;

    setUp(() {
      dir = Directory.systemTemp.createTempSync('oxwald_books');
      file = File('${dir.path}/db.sqlite');
    });

    Future<void> reopen() async {
      await h.close();
      h = Harness(database: OxwaldDatabase(NativeDatabase(file)));
      h.start();
      await h.service.restore();
      await h.settle();
    }

    Future<void> finish() async {
      await h.close();
      dir.deleteSync(recursive: true);
      h = Harness()..start();
    }

    test('the book binding and PlaySource.book survive a restart', () async {
      await h.close();
      h = Harness(database: OxwaldDatabase(NativeDatabase(file)));
      h.start(defaultAutosaver: true);
      final b = await _m4b(h);
      await h.service.playBook(b.bookId, fromChapter: 1, positionMs: 4000);
      await h.play(6000);
      await h.service.playPause();

      await reopen();
      expect(h.service.queue.state.currentIndex, 1);
      expect(h.engine.current!.startMs, 60000);
      expect(h.engine.current!.endMs, 150000);
      expect(h.engine.position, 10000);
      expect(h.service.snapshot.durationMs, 90000);

      await h.service.playPause();
      await h.settle();
      expect(h.engine.position, 10000, reason: 'no rewind before anything played in this session');
      await h.play(2000);
      await h.service.next();
      await h.settle();
      expect((await h.events()).last.source, PlaySource.book);
      await finish();
    });

    test('a music source survives a restart; a broken book binding is ignored', () async {
      await h.close();
      h = Harness(database: OxwaldDatabase(NativeDatabase(file)));
      h.start(defaultAutosaver: true);
      final ids = await h.addTracks(['a', 'b']);
      await h.service.playTracks(ids, source: PlaySource.playlist);
      await h.play(2000);
      await h.service.playPause();
      await h.db.settingsDao.setString(PlaybackService.bookKey, '{"book": 77, "uids": [1]}');

      await reopen();
      expect(h.engine.current!.endMs, isNull);
      await h.service.playPause();
      await h.play(2000);
      await h.service.next();
      await h.settle();
      expect((await h.events()).last.source, PlaySource.playlist);

      await h.db.settingsDao.setString(PlaybackService.bookKey, 'not json');
      await reopen();
      expect(h.currentTrackId, ids[1]);
      await finish();
    });
  });
}
