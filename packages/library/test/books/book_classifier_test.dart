import 'package:oxwald_core/oxwald_core.dart';
import 'package:oxwald_library/oxwald_library.dart';
import 'package:test/test.dart';

import 'helpers.dart';

void main() {
  const c = BookClassifier();

  group('scoreTrack signals', () {
    test('plain short music scores 0', () {
      final s = c.scoreTrack(track(1, '/Music/Artist/song.mp3'));
      expect(s.total, 0);
      expect(s.isBook, isFalse);
      expect(s.reasons, isEmpty);
      expect(s.threshold, 3);
    });

    for (final ext in ['m4b', 'M4B', 'aa', 'aax']) {
      test('container extension .$ext gives +5 and is a book', () {
        final s = c.scoreTrack(track(1, '/Music/x.$ext'));
        expect(s.total, 5);
        expect(s.isBook, isTrue);
        expect(s.has(ScoreSignal.containerExtension), isTrue);
        expect(s.reasons.single.detail, 'extension .${ext.toLowerCase()}');
      });
    }

    for (final g in [
      'Audiobook',
      'audiobooks',
      'Spoken',
      'Spoken Word',
      'Audio Book',
      'Аудиокнига',
      'АУДИОКНИГИ',
      'Fiction; Audiobook',
    ]) {
      test('genre "$g" gives +4', () {
        final s = c.scoreTrack(track(1, '/Music/x.mp3', genre: g));
        expect(s.total, 4);
        expect(s.has(ScoreSignal.genreTag), isTrue);
        expect(s.isBook, isTrue);
      });
    }

    test('genre Rock does not count', () {
      expect(c.scoreTrack(track(1, '/Music/x.mp3', genre: 'Rock')).total, 0);
    });

    test('duration thresholds are strict and not cumulative', () {
      expect(c.scoreTrack(track(1, '/M/x.mp3', durationMs: 20 * min)).total, 0);
      final long = c.scoreTrack(track(1, '/M/x.mp3', durationMs: 20 * min + 1));
      expect(long.total, 2);
      expect(long.has(ScoreSignal.longDuration), isTrue);
      expect(c.scoreTrack(track(1, '/M/x.mp3', durationMs: 60 * min)).total, 2);
      final veryLong = c.scoreTrack(track(1, '/M/x.mp3', durationMs: 61 * min));
      expect(veryLong.total, 3);
      expect(veryLong.has(ScoreSignal.veryLongDuration), isTrue);
      expect(veryLong.has(ScoreSignal.longDuration), isFalse);
      expect(veryLong.isBook, isTrue);
    });

    for (final p in [
      '/sd/Audiobooks/a.mp3',
      '/sd/Книги/a.mp3',
      '/sd/АУДИОКНИГИ/a.mp3',
      '/sd/My Books/a.mp3',
      '/sd/x/audio book/a.mp3',
    ]) {
      test('path $p gives +2 once', () {
        final s = c.scoreTrack(track(1, p));
        expect(s.total, 2);
        expect(s.has(ScoreSignal.bookPath), isTrue);
        expect(s.isBook, isFalse);
      });
    }

    test('voice without music needs both values', () {
      expect(c.scoreTrack(track(1, '/M/a.mp3'), extras: const TrackExtras(voiceScore: 0.9)).total, 0);
      expect(c.scoreTrack(track(1, '/M/a.mp3'), extras: const TrackExtras(musicality: 0.1)).total, 0);
      expect(c.scoreTrack(track(1, '/M/a.mp3'), extras: const TrackExtras(voiceScore: 0.6, musicality: 0.1)).total, 0);
      expect(c.scoreTrack(track(1, '/M/a.mp3'), extras: const TrackExtras(voiceScore: 0.9, musicality: 0.5)).total, 0);
      final s = c.scoreTrack(track(1, '/M/a.mp3'), extras: const TrackExtras(voiceScore: 0.7, musicality: 0.3));
      expect(s.total, 2);
      expect(s.has(ScoreSignal.voiceWithoutMusic), isTrue);
    });

    test('signals add up and toString explains', () {
      final s = c.scoreTrack(
        track(7, '/sd/Audiobooks/x.mp3', durationMs: 25 * min),
        extras: const TrackExtras(voiceScore: 0.95, musicality: 0.05),
      );
      expect(s.total, 6);
      expect(s.reasons.map((r) => r.points), [2, 2, 2]);
      expect(s.toString(), contains('#7 6/3'));
      expect(s.reasons.first.toString(), startsWith('+2 longDuration'));
    });

    test('custom threshold', () {
      const strict = BookClassifier(config: BookClassifierConfig(threshold: 6));
      expect(strict.scoreTrack(track(1, '/M/x.m4b')).isBook, isFalse);
    });
  });

  group('numbering & series', () {
    test('isNumberedName recognises common patterns', () {
      for (final n in [
        'Глава 1.mp3',
        'глава_02.mp3',
        'Chapter 03.mp3',
        'Book - Chapter 12.mp3',
        'Часть 2.mp3',
        'Part 1.mp3',
        '01_intro.mp3',
        '001 - Начало.mp3',
        '01.mp3',
        '7.mp3',
        'Track 01.mp3',
        'Трек 5.mp3',
        'CD1.mp3',
        'Name ch.4.mp3',
      ]) {
        expect(BookClassifier.isNumberedName(n), isTrue, reason: n);
      }
      for (final n in ['song.mp3', 'Script 1.mp3', 'much 2.mp3', '12345 song.mp3', 'Луч 3.mp3', '.hidden']) {
        expect(BookClassifier.isNumberedName(n), isFalse, reason: n);
      }
    });

    test('coefficientOfVariation', () {
      expect(BookClassifier.coefficientOfVariation([]), double.infinity);
      expect(BookClassifier.coefficientOfVariation([0, 0]), double.infinity);
      expect(BookClassifier.coefficientOfVariation([5, 5, 5]), 0);
      expect(BookClassifier.coefficientOfVariation([1, 3]), closeTo(0.5, 1e-9));
    });

    List<Track> folder(List<int> durationsMin, {String dir = '/sd/Stuff'}) => [
      for (var i = 0; i < durationsMin.length; i++)
        track(i + 1, '$dir/Глава ${i + 1}.mp3', durationMs: durationsMin[i] * min),
    ];

    test('5 numbered similar files get +2', () {
      final f = folder([10, 11, 12, 10, 9]);
      expect(c.numberedSeriesIds(f), {1, 2, 3, 4, 5});
      final s = c.scoreTrack(f.first, folder: f);
      expect(s.has(ScoreSignal.numberedSeries), isTrue);
      expect(s.total, 2);
    });

    test('4 numbered files are not enough', () {
      expect(c.numberedSeriesIds(folder([10, 10, 10, 10])), isEmpty);
    });

    test('dissimilar durations (CV > 0.5) do not count', () {
      expect(c.numberedSeriesIds(folder([1, 1, 1, 1, 30])), isEmpty);
    });

    test('unnumbered siblings are ignored', () {
      final f = [
        ...folder([10, 10, 10, 10, 10]),
        track(99, '/sd/Stuff/cover-song.mp3', durationMs: 90 * min),
      ];
      expect(c.numberedSeriesIds(f), {1, 2, 3, 4, 5});
      expect(c.scoreTrack(f.last, folder: f).has(ScoreSignal.numberedSeries), isFalse);
    });

    test('extensionOf', () {
      expect(BookClassifier.extensionOf('/a.b/file'), '');
      expect(BookClassifier.extensionOf('/a/.hidden'), '');
      expect(BookClassifier.extensionOf('/a/X.M4B'), 'm4b');
    });
  });

  group('classifyLibrary', () {
    test('acceptance: 12-hour book of 40 files becomes one ordered book', () {
      // 40 files × 18 min = 12 h. Shuffled input order; names need natural sort.
      final tracks = [
        for (var i = 40; i >= 1; i--)
          track(
            i,
            '/sd/Аудиокниги/Толстой - Война и мир/Глава $i.mp3',
            durationMs: 18 * min,
            album: 'Война и мир',
            artist: 'Лев Толстой',
            title: 'Глава $i',
          ),
      ];
      final r = c.classifyLibrary(tracks);
      expect(r.kinds.values.toSet(), {TrackKind.book});
      expect(r.books, hasLength(1));
      final b = r.books.single;
      expect(b.title, 'Война и мир');
      expect(b.author, 'Лев Толстой');
      expect(b.totalMs, 12 * 60 * min);
      expect(b.chapters.map((ch) => ch.trackId), [for (var i = 1; i <= 40; i++) i]);
      expect(b.chapters[2].offsetMs, 36 * min);
      expect(b.isSingleFile, isFalse);
      // Each file scores path(+2) + series(+2) = 4.
      expect(r.scores[1]!.total, 4);
      expect(r.sources[1], KindSource.score);

      final timeline = BookTimeline.fromDraft(b);
      final p = BookProgress(positionMs: timeline.toAbsolute(19, 0), totalMs: b.totalMs, speed: 1.25);
      expect(p.percent, 47); // 19 × 18 min of 720 min = 47.5%
      expect(p.remainingMs, 21 * 18 * min);
      expect(p.remainingAtSpeedMs, (21 * 18 * min / 1.25).round());
      expect(formatBookProgress(p), '47% · осталось 6 ч 18 мин (при 1,25× — 5 ч 2 мин)');
      expect(formatBookProgress(p, locale: ProgressLocale.en), '47% · 6 h 18 min left (at 1.25× — 5 h 2 min)');
    });

    test('music folder stays music and makes no books', () {
      final tracks = [
        for (var i = 1; i <= 10; i++) track(i, '/Music/Album/0$i - Song.mp3', durationMs: (3 + i % 3) * min),
      ];
      final r = c.classifyLibrary(tracks);
      expect(r.kinds.values.toSet(), {TrackKind.music});
      expect(r.books, isEmpty);
      expect(r.scores[1]!.total, 2); // series only
    });

    test('folder ≥ 70% books promotes the rest via folder rule', () {
      final tracks = [
        for (var i = 1; i <= 7; i++) track(i, '/sd/Lectures/lecture $i.mp3', durationMs: 70 * min),
        for (var i = 8; i <= 10; i++) track(i, '/sd/Lectures/extra $i.mp3', durationMs: 2 * min),
      ];
      final r = c.classifyLibrary(tracks);
      expect(r.kinds[9], TrackKind.book);
      expect(r.sources[9], KindSource.folderRule);
      expect(r.sources[1], KindSource.score);
      expect(r.books.single.title, 'Lectures');
      expect(r.books.single.chapters.map((ch) => ch.trackId), [8, 9, 10, 1, 2, 3, 4, 5, 6, 7]);
      expect(r.books.single.chapters.first.title, 'extra 8');
    });

    test('folder below 70%: each book track is its own single-file book', () {
      final tracks = [
        track(1, '/Music/Mix/talk.mp3', durationMs: 90 * min, title: 'A talk'),
        track(2, '/Music/Mix/podcast.mp3', durationMs: 65 * min),
        for (var i = 3; i <= 5; i++) track(i, '/Music/Mix/s$i.mp3'),
      ];
      final r = c.classifyLibrary(tracks);
      expect(r.kinds[1], TrackKind.book);
      expect(r.kinds[3], TrackKind.music);
      expect(r.books.map((b) => b.title), ['podcast', 'A talk']);
      expect(r.books.every((b) => b.isSingleFile), isTrue);
    });

    test('manual marks win over score and folder rule', () {
      final tracks = [
        for (var i = 1; i <= 9; i++) track(i, '/sd/Books/B/$i.m4b', album: 'B'),
        track(10, '/sd/Books/B/10.m4b', album: 'B', kindManual: true),
        track(11, '/Music/x.mp3', kind: TrackKind.book, kindManual: true),
      ];
      final r = c.classifyLibrary(tracks);
      expect(r.kinds[10], TrackKind.music);
      expect(r.sources[10], KindSource.manual);
      expect(r.scores[10]!.isBook, isTrue);
      expect(r.kinds[11], TrackKind.book);
      expect(r.sources[11], KindSource.manual);
      final b = r.books.firstWhere((b) => b.directory == '/sd/Books/B');
      expect(b.trackIds, isNot(contains(10)));
      expect(b.trackIds, hasLength(9));
      expect(b.key, '/sd/Books/B#B');
      expect(r.books.firstWhere((b) => b.directory == '/Music').title, 'x');
    });

    test('manual music in a mostly-music folder counts toward ratio', () {
      final tracks = [track(1, '/A/x.m4b'), track(2, '/A/y.m4b', kindManual: true), track(3, '/A/z.mp3')];
      final r = c.classifyLibrary(tracks);
      expect(r.kinds[3], TrackKind.music); // 1/3 books
      expect(r.books.single.trackIds, [1]);
    });

    test('container files in a book folder: separate unless album shared', () {
      final tracks = [
        track(1, '/sd/AB/Dune.m4b', durationMs: 600 * min, album: 'Dune', albumArtist: 'Herbert', title: 'Dune'),
        track(2, '/sd/AB/Emma.m4b', durationMs: 500 * min),
        track(3, '/sd/AB/LOTR part 2.m4b', durationMs: 300 * min, album: 'LOTR', artist: 'Tolkien'),
        track(4, '/sd/AB/LOTR part 1.m4b', durationMs: 300 * min, album: 'LOTR', artist: 'Tolkien'),
      ];
      final r = c.classifyLibrary(tracks);
      expect(r.books, hasLength(3));
      final lotr = r.books.firstWhere((b) => b.title == 'LOTR');
      expect(lotr.trackIds, [4, 3]);
      expect(lotr.author, 'Tolkien');
      expect(lotr.totalMs, 600 * min);
      expect(r.books.firstWhere((b) => b.trackIds.first == 1).author, 'Herbert');
      expect(r.books.firstWhere((b) => b.trackIds.first == 2).title, 'Emma');
    });

    test('M4B embedded chapters become chapters of a single-file book', () {
      final t = track(1, '/sd/AB/Book.m4b', durationMs: 100 * min, album: 'Book');
      final r = c.classifyLibrary(
        [t],
        extras: {
          1: const TrackExtras(
            chapters: [
              EmbeddedChapter(title: 'Two', startMs: 30 * min),
              EmbeddedChapter(title: 'One', startMs: 0),
              EmbeddedChapter(title: ' ', startMs: 60 * min, endMs: 200 * min),
              EmbeddedChapter(title: 'Empty', startMs: 60 * min, endMs: 60 * min),
            ],
          ),
        },
      );
      final b = r.books.single;
      expect(b.isSingleFile, isTrue);
      expect(b.chapters.map((ch) => ch.title), ['One', 'Two', 'Chapter 3']);
      expect(b.chapters.map((ch) => ch.startMs), [0, 30 * min, 60 * min]);
      expect(b.chapters.map((ch) => ch.endMs), [30 * min, 60 * min, 100 * min]);
      expect(b.chapters.map((ch) => ch.offsetMs), [0, 30 * min, 60 * min]);
      expect(b.totalMs, 100 * min);
      final bc = b.toBookChapters(42);
      expect(bc.map((x) => x.bookId).toSet(), {42});
      expect(bc[1].durationMs, 30 * min);
      expect(bc[1].trackId, 1);
      expect(b.chapters.first.toString(), contains('One'));
      expect(b.toString(), contains('3 ch'));
    });

    test('embedded chapters with unknown file duration use chapter list', () {
      final d = BookDraft.fromTracks(
        directory: '/x',
        key: '/x/a.m4b',
        tracks: [track(1, '/x/a.m4b', durationMs: 0)],
        extras: {
          1: const TrackExtras(
            chapters: [
              EmbeddedChapter(title: 'a', startMs: 0, endMs: 1000),
              EmbeddedChapter(title: 'b', startMs: 1000, endMs: 3000),
            ],
          ),
        },
      );
      expect(d.totalMs, 3000);
      expect(d.chapters, hasLength(2));
    });

    test('negative duration file becomes empty chapter; author ties go to first', () {
      final d = BookDraft.fromTracks(
        directory: '/',
        key: '/',
        tracks: [
          track(1, '/a.mp3', durationMs: -5, artist: 'X'),
          track(2, '/b.mp3', artist: 'Y'),
        ],
      );
      expect(d.chapters.first.durationMs, 0);
      expect(d.author, 'X');
      expect(d.title, '/');
    });

    test('folder title strips trailing slash; album majority wins', () {
      final d = BookDraft.fromTracks(
        directory: '/sd/Books/',
        key: 'k',
        tracks: [track(1, '/sd/Books/a.mp3'), track(2, '/sd/Books/b.mp3')],
      );
      expect(d.title, 'Books');
      final d2 = BookDraft.fromTracks(
        directory: '/d',
        key: 'k',
        tracks: [
          track(1, '/d/a', album: 'A'),
          track(2, '/d/b', album: 'B'),
          track(3, '/d/c', album: 'B'),
        ],
      );
      expect(d2.title, 'B');
      expect(d2.chapters.first.title, 'a');
    });

    test('applyTo updates kinds and leaves others alone', () {
      final tracks = [track(1, '/x/a.m4b'), track(2, '/y/b.mp3')];
      final r = c.classifyLibrary(tracks);
      final applied = r.applyTo([...tracks, track(3, '/z.mp3')]);
      expect(applied[0].kind, TrackKind.book);
      expect(identical(applied[1], tracks[1]), isTrue);
      expect(applied[2].kind, TrackKind.music);
    });

    test('books are sorted by directory naturally', () {
      final r = c.classifyLibrary([track(1, '/b10/a.m4b'), track(2, '/b2/a.m4b'), track(3, '/b2/c.m4b')]);
      expect(r.books.map((b) => b.trackIds.single), [2, 3, 1]);
    });

    test('empty library', () {
      final r = c.classifyLibrary(const []);
      expect(r.books, isEmpty);
      expect(r.kinds, isEmpty);
    });
  });
}
