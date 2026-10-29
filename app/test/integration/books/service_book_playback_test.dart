// drift is a dependency of oxwald_data (same pub workspace); only the test imports it directly.
// ignore_for_file: depend_on_referenced_packages
import 'package:flutter_test/flutter_test.dart';
import 'package:oxwald_app/domain/books.dart';
import 'package:oxwald_app/integration/books/service_book_playback.dart';
import 'package:oxwald_core/oxwald_core.dart';
import 'package:oxwald_infra/oxwald_infra.dart';

import '../playback/harness.dart';

BookChapter _ch(int idx, int start, int end, int trackId) =>
    BookChapter(bookId: 0, idx: idx, title: 'Ch $idx', trackId: trackId, startMs: start, endMs: end);

/// Single-file book (200 s): chapters 0–60 s, 60–150 s, 150–200 s.
Future<int> _m4b(Harness h) async {
  final folder = await h.db.foldersDao.ensurePath('/books/m4b');
  final trackId = (await h.addTracks(['m4b'], kind: TrackKind.book, folderId: folder)).single;
  final id = await h.db.booksDao.insertBook(Book(id: 0, title: 'M4B', folderId: folder, totalMs: 200000, updatedAt: 1));
  await h.db.booksDao.setChapters(id, [
    _ch(0, 0, 60000, trackId),
    _ch(1, 60000, 150000, trackId),
    _ch(2, 150000, 200000, trackId),
  ]);
  return id;
}

void main() {
  late Harness h;
  late AppSettings settings;
  late ServiceBookPlayback books;
  late List<BookPlaybackState?> states;

  setUp(() {
    h = Harness();
    h.start();
    settings = AppSettings(h.db);
    books = ServiceBookPlayback(h.service, settings);
    states = [];
    books.states.listen(states.add);
  });
  tearDown(() async {
    await books.dispose();
    await settings.dispose();
    await h.close();
  });

  test('no book: state is null and nothing is emitted for music', () async {
    expect(books.state, isNull);
    final music = await h.addTracks(['a', 'b']);
    await h.service.playTracks(music);
    await h.settle();
    expect(books.state, isNull);
    expect(states, isEmpty);
  });

  test('playBook exposes the absolute position, chapter, total, speed, playing and skip seconds', () async {
    final id = await _m4b(h);
    await books.playBook(id);
    await h.settle();
    var s = books.state!;
    expect((s.bookId, s.chapterIdx, s.positionMs, s.totalMs), (id, 0, 0, 200000));
    expect((s.speed, s.playing, s.skipBackSec, s.skipForwardSec), (1.0, true, 15, 30));
    expect(states.last!.bookId, id);

    await h.playToEnd(); // chapter 0
    await h.play(10000);
    s = books.state!;
    expect((s.chapterIdx, s.positionMs), (1, 70000));

    await h.service.playPause();
    await h.settle();
    expect(books.state!.playing, isFalse);
    expect(states.last!.playing, isFalse);
  });

  test('playBook honours fromChapter and positionMs', () async {
    final id = await _m4b(h);
    await books.playBook(id, fromChapter: 2, positionMs: 5000);
    await h.settle();
    expect((books.state!.chapterIdx, books.state!.positionMs), (2, 155000));
    await books.playBook(id, positionMs: 100000);
    await h.settle();
    expect((books.state!.chapterIdx, books.state!.positionMs), (1, 100000));
  });

  test('seekBook moves inside a chapter and across chapters', () async {
    final id = await _m4b(h);
    await books.playBook(id);
    await h.settle();
    await books.seekBook(30000);
    await h.settle();
    expect((books.state!.chapterIdx, books.state!.positionMs), (0, 30000));
    await books.seekBook(160000);
    await h.settle();
    expect((books.state!.chapterIdx, books.state!.positionMs), (2, 160000));
    await books.seekBook(999999999); // clamped to the end
    await h.settle();
    expect(books.state!.positionMs, 200000);
    await books.seekBook(-5);
    await h.settle();
    expect(books.state!.positionMs, 0);
  });

  test('seekBook while paused stays paused; without a book it does nothing', () async {
    await books.seekBook(1000);
    final id = await _m4b(h);
    await books.playBook(id);
    await h.service.playPause();
    await h.settle();
    await books.seekBook(100000);
    await h.settle();
    expect((books.state!.chapterIdx, books.state!.positionMs, books.state!.playing), (1, 100000, false));
  });

  test('skipBack / skipForward use the settings and cross chapter boundaries', () async {
    final id = await _m4b(h);
    await books.playBook(id, positionMs: 70000);
    await h.settle();
    await books.skipBack();
    await h.settle();
    expect(books.state!.positionMs, 55000);
    expect(books.state!.chapterIdx, 0);
    await books.skipForward();
    await h.settle();
    expect((books.state!.chapterIdx, books.state!.positionMs), (1, 85000));

    await settings.set(AppSettings.skipForwardSec, 60);
    await settings.set(AppSettings.skipBackSec, 10);
    await h.settle();
    expect((books.state!.skipBackSec, books.state!.skipForwardSec), (10, 60));
    await books.skipForward();
    await h.settle();
    expect(books.state!.positionMs, 145000);
  });

  test('back to music: state returns to null once, then stays quiet', () async {
    final id = await _m4b(h);
    await books.playBook(id);
    await h.settle();
    final music = await h.addTracks(['a']);
    await h.service.playTracks(music);
    await h.settle();
    expect(books.state, isNull);
    expect(states.last, isNull);
    final n = states.length;
    await h.service.setSpeed(1.2);
    await h.settle();
    expect(states.length, n);
  });
}
