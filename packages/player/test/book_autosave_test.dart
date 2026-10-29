import 'dart:async';

import 'package:fake_async/fake_async.dart';
import 'package:oxwald_core/oxwald_core.dart';
import 'package:oxwald_player/oxwald_player.dart';
import 'package:test/test.dart';

class _Store implements BookProgressStore {
  final saved = <BookProgress>[];
  var failNext = false;

  @override
  Future<void> save(BookProgress progress) async {
    if (failNext) {
      failNext = false;
      throw StateError('disk full');
    }
    saved.add(progress);
  }
}

class _AsyncClock extends Clock {
  _AsyncClock(this.async);
  final FakeAsync async;
  @override
  DateTime now() => DateTime.utc(2026).add(async.elapsed);
}

void main() {
  test('defaults', () {
    final a = BookAutosave(store: _Store());
    expect(a.interval, const Duration(seconds: 5));
    expect(a.rewindSeconds, 3);
    expect(a.rewind, const Duration(seconds: 3));
    expect(BookAutosave(store: _Store(), rewindSeconds: 10).rewind, const Duration(seconds: 10));
    a.dispose();
  });

  test('saves every 5 s while playing, only when the position changed', () {
    fakeAsync((async) {
      final store = _Store();
      final a = BookAutosave(store: store, clock: _AsyncClock(async));
      a.playing(1, positionMs: 1000, chapterIdx: 2);
      expect(a.isPlaying, isTrue);
      expect(a.bookId, 1);
      async.elapse(const Duration(seconds: 4));
      expect(store.saved, isEmpty);
      async.elapse(const Duration(seconds: 1));
      expect(
        store.saved.single,
        const BookProgress(bookId: 1, positionMs: 1000, chapterIdx: 2, savedAt: 1767225605000),
      );
      a.position(6000);
      async.elapse(const Duration(seconds: 5));
      expect(store.saved.last.positionMs, 6000);
      expect(store.saved.last.chapterIdx, 2);
      async.elapse(const Duration(seconds: 5));
      expect(store.saved, hasLength(2), reason: 'unchanged position is not rewritten');
      a.position(11000, chapterIdx: 3);
      async.elapse(const Duration(seconds: 5));
      expect(store.saved.last.chapterIdx, 3);
      a.dispose();
      a.position(20000);
      async.elapse(const Duration(seconds: 20));
      expect(store.saved, hasLength(3));
    });
  });

  test('saves on pause and stops the periodic save', () {
    fakeAsync((async) {
      final store = _Store();
      final a = BookAutosave(store: store, clock: _AsyncClock(async));
      a.playing(1, positionMs: 0);
      async.elapse(const Duration(seconds: 2));
      unawaited(a.paused(positionMs: 2000));
      async.flushMicrotasks();
      expect(store.saved.single.positionMs, 2000);
      expect(a.isPlaying, isFalse);
      async.elapse(const Duration(seconds: 30));
      expect(store.saved, hasLength(1));
      // Resume keeps saving.
      a.playing(1, positionMs: 2000);
      a.position(7000);
      async.elapse(const Duration(seconds: 5));
      expect(store.saved.last.positionMs, 7000);
    });
  });

  test('exit saves and forgets the book', () async {
    final store = _Store();
    final a = BookAutosave(store: store);
    a.playing(9, positionMs: 100);
    await a.exit(positionMs: 5000, chapterIdx: 1);
    expect(store.saved.single.positionMs, 5000);
    expect(store.saved.single.chapterIdx, 1);
    expect(a.bookId, isNull);
    a.position(9999);
    await a.saveNow();
    expect(store.saved, hasLength(1));
  });

  test('switching books saves the previous one first', () async {
    final store = _Store();
    final a = BookAutosave(store: store);
    a.playing(1, positionMs: 100);
    a.position(500);
    a.playing(2, positionMs: 0);
    await a.paused();
    expect(store.saved.map((p) => (p.bookId, p.positionMs)), [(1, 500), (2, 0)]);
    a.dispose();
  });

  test('negative positions clamp to zero', () async {
    final store = _Store();
    final a = BookAutosave(store: store);
    a.playing(1, positionMs: -3000);
    await a.paused();
    expect(store.saved.single.positionMs, 0);
  });

  test('a failed write is reported and retried on the next save', () async {
    final store = _Store()..failNext = true;
    final a = BookAutosave(store: store);
    a.playing(1, positionMs: 100);
    await expectLater(a.paused(), throwsStateError);
    expect(store.saved, isEmpty);
    await a.saveNow();
    expect(store.saved.single.positionMs, 100);
  });

  test('BookProgress value semantics', () {
    const a = BookProgress(bookId: 1, positionMs: 2, chapterIdx: 3, savedAt: 4);
    expect(a, const BookProgress(bookId: 1, positionMs: 2, chapterIdx: 3, savedAt: 4));
    expect(a.hashCode, const BookProgress(bookId: 1, positionMs: 2, chapterIdx: 3, savedAt: 4).hashCode);
    expect(a.toString(), 'BookProgress(1 @ 2 ms, ch 3)');
  });
}
