import 'package:oxwald_core/oxwald_core.dart';
import 'package:oxwald_library/oxwald_library.dart';
import 'package:test/test.dart';

import 'helpers.dart';

Book book(int id, BookStatus status, int updatedAt, {String title = 'T'}) =>
    Book(id: id, title: title, totalMs: 1000, status: status, updatedAt: updatedAt);

void main() {
  group('BookTimeline', () {
    final t = BookTimeline([10000, 20000, 0, 30000]);

    test('layout', () {
      expect(t.chapterCount, 4);
      expect(t.totalMs, 60000);
      expect(t.chapterStartMs(3), 30000);
      expect(t.chapterDurationMs(1), 20000);
    });

    test('toAbsolute clamps', () {
      expect(t.toAbsolute(1, 5000), 15000);
      expect(t.toAbsolute(-1, 5000), 5000);
      expect(t.toAbsolute(9, 999999), 60000);
      expect(t.toAbsolute(0, -10), 0);
      expect(t.positionToAbsolute(const ChapterPosition(3, 1)), 30001);
    });

    test('fromAbsolute', () {
      expect(t.fromAbsolute(0), const ChapterPosition(0, 0));
      expect(t.fromAbsolute(9999), const ChapterPosition(0, 9999));
      expect(t.fromAbsolute(10000), const ChapterPosition(1, 0));
      expect(t.fromAbsolute(30000), const ChapterPosition(3, 0)); // skips empty chapter 2
      expect(t.fromAbsolute(60000), const ChapterPosition(3, 30000));
      expect(t.fromAbsolute(-5), const ChapterPosition(0, 0));
      expect(t.fromAbsolute(1 << 40), const ChapterPosition(3, 30000));
    });

    test('round trip', () {
      for (var abs = 0; abs <= 60000; abs += 777) {
        expect(t.positionToAbsolute(t.fromAbsolute(abs)), abs);
      }
    });

    test('skip crosses chapter boundaries and clamps', () {
      expect(t.skipBack(const ChapterPosition(1, 5000)), const ChapterPosition(0, 0));
      expect(t.skipBack(const ChapterPosition(1, 20000)), const ChapterPosition(1, 5000));
      expect(t.skipBack(const ChapterPosition(3, 5000)), const ChapterPosition(1, 10000));
      expect(t.skipForward(const ChapterPosition(0, 5000)), const ChapterPosition(3, 5000));
      expect(t.skipForward(const ChapterPosition(1, 15000)), const ChapterPosition(3, 25000));
      expect(t.skipForward(const ChapterPosition(3, 20000)), const ChapterPosition(3, 30000));
      expect(t.skipAbsolute(-100, 0), 0);
    });

    test('resume rewinds 3 s by default, may cross into previous chapter, clamps at 0', () {
      expect(t.resumeAbsolute(20000), 17000);
      expect(t.resumePosition(const ChapterPosition(1, 1000)), const ChapterPosition(0, 8000));
      expect(t.resumePosition(const ChapterPosition(0, 1000)), const ChapterPosition(0, 0));
      expect(t.resumeAbsolute(20000, rewindSeconds: 10), 10000);
      expect(t.resumeAbsolute(20000, rewindSeconds: 0), 20000);
    });

    test('empty timeline', () {
      final e = BookTimeline(const []);
      expect(e.totalMs, 0);
      expect(e.toAbsolute(3, 3), 0);
      expect(e.fromAbsolute(100), const ChapterPosition(0, 0));
    });

    test('negative durations are treated as 0', () {
      final n = BookTimeline([-5, 100]);
      expect(n.totalMs, 100);
      expect(n.fromAbsolute(0), const ChapterPosition(1, 0));
    });

    test('fromChapters sorts by idx', () {
      final tl = BookTimeline.fromChapters(const [
        BookChapter(bookId: 1, idx: 1, title: 'b', startMs: 0, endMs: 500),
        BookChapter(bookId: 1, idx: 0, title: 'a', startMs: 100, endMs: 200),
      ]);
      expect(tl.chapterDurationMs(0), 100);
      expect(tl.totalMs, 600);
    });

    test('ChapterPosition equality', () {
      expect(const ChapterPosition(1, 2), const ChapterPosition(1, 2));
      expect(const ChapterPosition(1, 2).hashCode, const ChapterPosition(1, 2).hashCode);
      expect(const ChapterPosition(1, 2) == const ChapterPosition(1, 3), isFalse);
      expect(const ChapterPosition(1, 2).toString(), 'ChapterPosition(1, 2)');
    });
  });

  group('BookProgress', () {
    test('status rules', () {
      expect(BookProgress.statusFor(0, 1000), BookStatus.notStarted);
      expect(BookProgress.statusFor(1, 1000), BookStatus.listening);
      expect(BookProgress.statusFor(979, 1000), BookStatus.listening);
      expect(BookProgress.statusFor(980, 1000), BookStatus.finished);
      expect(BookProgress.statusFor(5, 0), BookStatus.notStarted);
    });

    test('percent floors, remaining at speed', () {
      const p = BookProgress(positionMs: 996, totalMs: 1000, speed: 2);
      expect(p.percent, 99);
      expect(p.fraction, closeTo(0.996, 1e-9));
      expect(p.remainingMs, 4);
      expect(p.remainingAtSpeedMs, 2);
      expect(p.isNormalSpeed, isFalse);
      expect(const BookProgress(positionMs: 470, totalMs: 1000).percent, 47);
      expect(const BookProgress(positionMs: 2000, totalMs: 1000).percent, 100);
      expect(const BookProgress(positionMs: 2000, totalMs: 1000).remainingMs, 0);
      expect(const BookProgress(positionMs: 0, totalMs: 0).fraction, 0);
      expect(const BookProgress(positionMs: 0, totalMs: 0).remainingMs, 0);
      expect(const BookProgress(positionMs: 0, totalMs: 100, speed: 0).remainingAtSpeedMs, 100);
    });

    test('of(Book)', () {
      final p = BookProgress.of(const Book(id: 1, title: 't', totalMs: 100, positionMs: 50, speed: 1.5, updatedAt: 0));
      expect(p.percent, 50);
      expect(p.speed, 1.5);
      expect(p.status, BookStatus.listening);
    });
  });

  group('format', () {
    test('formatRemaining', () {
      expect(formatRemaining(0), '0 мин');
      expect(formatRemaining(20000), '<1 мин');
      expect(formatRemaining(45 * min), '45 мин');
      expect(formatRemaining(120 * min), '2 ч');
      expect(formatRemaining(372 * min), '6 ч 12 мин');
      expect(formatRemaining(372 * min, locale: ProgressLocale.en), '6 h 12 min');
      expect(formatRemaining(-1, locale: ProgressLocale.en), '0 min');
    });

    test('spec example', () {
      // 6 h 12 min left of a book at 1.25× → 4 h 57.6 → 4 h 58 min.
      const total = 700 * min;
      const p = BookProgress(positionMs: total - 372 * min, totalMs: total, speed: 1.25);
      expect(formatBookProgress(p), '46% · осталось 6 ч 12 мин (при 1,25× — 4 ч 58 мин)');
      expect(formatBookProgress(p, locale: ProgressLocale.en), '46% · 6 h 12 min left (at 1.25× — 4 h 58 min)');
    });

    test('1× omits speed; finished label', () {
      const p = BookProgress(positionMs: 0, totalMs: 60 * min);
      expect(formatBookProgress(p), '0% · осталось 1 ч');
      expect(formatBookProgress(p, locale: ProgressLocale.en), '0% · 1 h left');
      const f = BookProgress(positionMs: 99, totalMs: 100);
      expect(formatBookProgress(f), 'Прослушано');
      expect(formatBookProgress(f, locale: ProgressLocale.en), 'Finished');
    });
  });

  test('sortForContinue', () {
    final sorted = sortForContinue([
      book(1, BookStatus.finished, 50),
      book(2, BookStatus.notStarted, 10),
      book(3, BookStatus.listening, 5),
      book(4, BookStatus.listening, 30),
      book(5, BookStatus.notStarted, 10, title: 'A'),
      book(6, BookStatus.notStarted, 10, title: 'A'),
      book(7, BookStatus.finished, 60),
    ]);
    expect(sorted.map((b) => b.id), [4, 3, 5, 6, 2, 7, 1]);
  });

  test('EmbeddedChapter value semantics', () {
    const a = EmbeddedChapter(title: 'x', startMs: 1, endMs: 2);
    expect(a, const EmbeddedChapter(title: 'x', startMs: 1, endMs: 2));
    expect(a.hashCode, const EmbeddedChapter(title: 'x', startMs: 1, endMs: 2).hashCode);
    expect(a.toString(), 'EmbeddedChapter(x, 1..2)');
  });
}
