import 'package:flutter/semantics.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:oxwald_app/domain/providers.dart';
import 'package:oxwald_app/features/books/book_player_screen.dart';
import 'package:oxwald_app/features/books/books_screen.dart';
import 'package:oxwald_app/features/player/sheets/player_sheets.dart';
import 'package:oxwald_app/ui/widgets/app_icon_button.dart';
import 'package:oxwald_core/oxwald_core.dart';
import 'package:oxwald_player/oxwald_player.dart' show SleepAtEndOfTrack;

import '../../fakes/fakes.dart';
import '../../helpers.dart';
import 'books_harness.dart';

const chapterMs = 18 * minute; // 12 h / 40
const chapter16 = 16 * chapterMs; // 4 h 48 min

BookPlaybackState live({
  int positionMs = chapter16 + 5 * minute,
  bool playing = true,
  double speed = 1.25,
  int back = 10,
  int forward = 45,
}) => BookPlaybackState(
  bookId: 1,
  chapterIdx: positionMs ~/ chapterMs,
  positionMs: positionMs,
  totalMs: 12 * hour,
  speed: speed,
  playing: playing,
  skipBackSec: back,
  skipForwardSec: forward,
);

Finder iconButton(String label) =>
    find.byWidgetPredicate((w) => w is AppIconButton && w.semanticLabel == label, description: 'AppIconButton $label');

String textOf(WidgetTester tester, String key) => tester.widget<Text>(find.byKey(ValueKey(key))).data!;

void main() {
  Future<BooksHarness> pumpPlayer(
    WidgetTester tester, {
    FakeBooksRepository? repo,
    BookPlaybackState? state,
    double textScale = 1.0,
    Locale locale = const Locale('ru'),
    int bookId = 1,
  }) async {
    final h = BooksHarness(
      repo: repo ?? chroniclesRepo(),
      books: FakeBookPlayback(initial: state),
    );
    await pumpBooks(
      tester,
      h,
      BookPlayerScreen(bookId: bookId),
      textScale: textScale,
      locale: locale,
    );
    return h;
  }

  group('acceptance §14.3: 12-hour book of 40 files', () {
    testWidgets('Books tab: total percent and remaining at speed', (tester) async {
      final h = BooksHarness(repo: chroniclesRepo());
      await pumpBooks(tester, h, const BooksScreen());
      expect(textOf(tester, 'continuePercent'), '40%');
      expect(find.text('Глава 17 из 40'), findsOneWidget);
      expect(textOf(tester, 'continueRemaining'), 'осталось 7 ч 12 мин · при 1,25× — 5 ч 46 мин');
    });

    testWidgets('book player: total percent, elapsed and remaining at speed', (tester) async {
      await pumpPlayer(tester);
      expect(textOf(tester, 'bookPercent'), '40%');
      expect(textOf(tester, 'bookElapsed'), '4 ч 48 мин');
      expect(textOf(tester, 'bookRemaining'), 'осталось 7 ч 12 мин (5 ч 46 мин при 1,25×)');
      expect(textOf(tester, 'bookChapterOf'), 'Глава 17 из 40');
      expect(textOf(tester, 'bookChapterTitle'), 'Глава 17 · «Глава 17»');
      expect(find.text('1,25×'), findsOneWidget); // dock speed
      expect(find.text('40'), findsOneWidget); // dock chapters
    });

    testWidgets('remaining follows the live speed', (tester) async {
      await pumpPlayer(tester, state: live(positionMs: chapter16, speed: 2.0));
      expect(textOf(tester, 'bookRemaining'), 'осталось 7 ч 12 мин (3 ч 36 мин при 2×)');
      await pumpPlayer(tester, state: live(positionMs: chapter16, speed: 1.0));
      expect(textOf(tester, 'bookRemaining'), 'осталось 7 ч 12 мин');
    });
  });

  testWidgets('header, title, author and chapter time', (tester) async {
    await pumpPlayer(tester, state: live());
    expect(find.text('АУДИОКНИГА'), findsOneWidget);
    expect(textOf(tester, 'bookTitle'), 'Хроники Пятого легиона');
    expect(find.text('Анна Северова'), findsOneWidget);
    expect(find.text('5:00 главы'), findsOneWidget);
    expect(find.text('−13:00'), findsOneWidget);
    expect(find.text('Вся книга'), findsOneWidget);
  });

  testWidgets('no shuffle, repeat or wave controls', (tester) async {
    await pumpPlayer(tester, state: live());
    expect(find.byIcon(Icons.shuffle_rounded), findsNothing);
    expect(find.byIcon(Icons.repeat_rounded), findsNothing);
    expect(find.byIcon(Icons.auto_awesome_outlined), findsNothing);
    expect(find.text('волна'), findsNothing);
    expect(find.text('очередь'), findsNothing);
  });

  group('active book', () {
    testWidgets('skip buttons call skipBack / skipForward with settings labels', (tester) async {
      final h = await pumpPlayer(tester, state: live());
      expect(find.text('10'), findsOneWidget);
      expect(find.text('45'), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('bookSkipBack')));
      await tester.tap(find.byKey(const ValueKey('bookSkipForward')));
      await settle(tester);
      expect(h.books.methods, ['skipBack', 'skipForward']);
      expect(h.books.methods, isNot(contains('playBook')));
    });

    testWidgets('play/pause goes through the facade', (tester) async {
      final h = await pumpPlayer(tester, state: live());
      expect(find.byIcon(Icons.pause_rounded), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('bookPlayPause')));
      await settle(tester);
      expect(h.playback.methods, ['playPause']);
      expect(h.books.methods, isEmpty);
    });

    testWidgets('whole-book bar seeks within the book', (tester) async {
      final h = await pumpPlayer(tester, state: live());
      await tester.tap(find.byKey(const ValueKey('bookSeekBar')));
      await settle(tester);
      expect(h.books.lastOf('seekBook')!.args['positionMs'], 6 * hour);
    });

    testWidgets('chapter bar tap and drag seek within the chapter', (tester) async {
      final h = await pumpPlayer(tester, state: live());
      await tester.tap(find.byKey(const ValueKey('chapterSeekBar')));
      await settle(tester);
      expect(h.books.lastOf('seekBook')!.args['positionMs'], chapter16 + 9 * minute);
      await tester.drag(find.byKey(const ValueKey('chapterSeekBar')), const Offset(-1000, 0));
      await settle(tester);
      expect(h.books.lastOf('seekBook')!.args['positionMs'], chapter16);
    });

    testWidgets('previous chapter restarts the chapter, then goes back; next goes forward', (tester) async {
      final h = await pumpPlayer(tester, state: live());
      await tester.tap(iconButton('Предыдущая глава'));
      await settle(tester);
      expect(h.books.lastOf('seekBook')!.args['positionMs'], chapter16);

      h.books.emit(live(positionMs: chapter16 + 1000));
      await settle(tester);
      await tester.tap(iconButton('Предыдущая глава'));
      await settle(tester);
      expect(h.books.lastOf('seekBook')!.args['positionMs'], chapter16 - chapterMs);

      await tester.tap(iconButton('Следующая глава'));
      await settle(tester);
      expect(h.books.lastOf('seekBook')!.args['positionMs'], chapter16 + chapterMs);
    });

    testWidgets('chapter buttons are disabled at the ends of the book', (tester) async {
      await pumpPlayer(tester, state: live(positionMs: 0));
      expect(tester.widget<AppIconButton>(iconButton('Предыдущая глава')).onPressed, isNull);
      await pumpPlayer(tester, state: live(positionMs: 12 * hour - minute));
      expect(tester.widget<AppIconButton>(iconButton('Следующая глава')).onPressed, isNull);
      expect(textOf(tester, 'bookChapterOf'), 'Глава 40 из 40');
    });

    testWidgets('live updates move the progress', (tester) async {
      final h = await pumpPlayer(tester, state: live(positionMs: chapter16));
      expect(textOf(tester, 'bookPercent'), '40%');
      h.books.emit(live(positionMs: 6 * hour));
      await settle(tester);
      expect(textOf(tester, 'bookPercent'), '50%');
      expect(textOf(tester, 'bookElapsed'), '6 ч');
      // Another book playing: back to the saved position of this one.
      h.books.emit(const BookPlaybackState(bookId: 2, chapterIdx: 0, positionMs: 0, totalMs: hour));
      await settle(tester);
      expect(textOf(tester, 'bookPercent'), '40%');
    });

    testWidgets('TalkBack: sliders and labelled skip buttons', (tester) async {
      final handle = tester.ensureSemantics();
      final h = await pumpPlayer(tester, state: live());
      expect(find.bySemanticsLabel('Назад 10 секунд'), findsOneWidget);
      expect(find.bySemanticsLabel('Вперёд 45 секунд'), findsOneWidget);
      expect(find.bySemanticsLabel('Пауза'), findsOneWidget);
      final book = tester.getSemantics(find.byKey(const ValueKey('bookSeekBar')));
      expect(book.label, 'Позиция в книге');
      expect(book.value, '40% · осталось 7 ч 7 мин (при 1,25× — 5 ч 42 мин)');
      final chapter = tester.getSemantics(find.byKey(const ValueKey('chapterSeekBar')));
      expect(chapter.value, '5:00 главы');
      expect(chapter.increasedValue, '5:45 главы');

      void act(SemanticsNode node, SemanticsAction action) => tester.binding.platformDispatcher.onSemanticsActionEvent!(
        SemanticsActionEvent(type: action, viewId: tester.view.viewId, nodeId: node.id),
      );
      act(book, SemanticsAction.increase);
      act(book, SemanticsAction.decrease);
      act(chapter, SemanticsAction.increase);
      act(chapter, SemanticsAction.decrease);
      await settle(tester);
      expect(h.books.methods, ['seekBook', 'seekBook', 'skipForward', 'skipBack']);
      expect(h.books.calls[0].args['positionMs'], chapter16 + chapterMs);
      expect(h.books.calls[1].args['positionMs'], chapter16);
      handle.dispose();
    });
  });

  group('book not loaded', () {
    testWidgets('play starts the book from its saved position', (tester) async {
      final h = await pumpPlayer(tester);
      expect(find.byIcon(Icons.play_arrow_rounded), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('bookPlayPause')));
      await settle(tester);
      expect(h.books.lastOf('playBook')!.args, {'bookId': 1, 'fromChapter': null, 'positionMs': null});
    });

    testWidgets('skip and seek start the book at the target', (tester) async {
      final h = await pumpPlayer(tester);
      expect(find.text('15'), findsOneWidget);
      expect(find.text('30'), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('bookSkipForward')));
      await settle(tester);
      expect(h.books.lastOf('playBook')!.args, {'bookId': 1, 'fromChapter': 16, 'positionMs': 30000});
      await tester.tap(find.byKey(const ValueKey('bookSkipBack')));
      await settle(tester);
      expect(h.books.lastOf('playBook')!.args, {'bookId': 1, 'fromChapter': 15, 'positionMs': chapterMs - 15000});
      await tester.tap(find.byKey(const ValueKey('bookSeekBar')));
      await settle(tester);
      expect(h.books.lastOf('playBook')!.args, {'bookId': 1, 'fromChapter': 20, 'positionMs': 0});
      expect(h.books.methods, isNot(contains('seekBook')));
    });
  });

  group('chapters sheet', () {
    testWidgets('lists chapters and jumps to the tapped one', (tester) async {
      final h = await pumpPlayer(tester, state: live());
      await tester.tap(find.text('главы'));
      await settle(tester);
      expect(find.text('Главы'), findsOneWidget);
      expect(find.byKey(const ValueKey('chapter-0')), findsOneWidget);
      expect(find.text('18:00'), findsWidgets);
      await tester.tap(find.byKey(const ValueKey('chapter-4')));
      await settle(tester);
      expect(find.text('Главы'), findsNothing);
      expect(h.books.lastOf('seekBook')!.args['positionMs'], 4 * chapterMs);
    });

    testWidgets('highlights the current chapter', (tester) async {
      await pumpPlayer(tester, state: live(positionMs: chapterMs + 1));
      await tester.tap(find.text('главы'));
      await settle(tester);
      expect(tester.widget<ListTile>(find.byKey(const ValueKey('chapter-1'))).selected, isTrue);
      expect(tester.widget<ListTile>(find.byKey(const ValueKey('chapter-0'))).selected, isFalse);
    });
  });

  group('bookmarks', () {
    testWidgets('dock «+» adds a bookmark with a note at the current position', (tester) async {
      final h = await pumpPlayer(tester, state: live());
      await tester.tap(find.text('+'));
      await settle(tester);
      expect(find.text('Добавить закладку'), findsOneWidget);
      await tester.enterText(find.byKey(const ValueKey('bookmarkNote')), '  Битва у реки ');
      await tester.tap(find.byKey(const ValueKey('saveBookmark')));
      await settle(tester);
      expect(h.repo.lastOf('addBookmark')!.args, {
        'bookId': 1,
        'positionMs': chapter16 + 5 * minute,
        'note': 'Битва у реки',
      });
    });

    testWidgets('cancel adds nothing', (tester) async {
      final h = await pumpPlayer(tester, state: live());
      await tester.tap(find.text('+'));
      await settle(tester);
      await tester.tap(find.text('Отмена'));
      await settle(tester);
      expect(h.repo.methods, isNot(contains('addBookmark')));
    });

    testWidgets('sheet lists, jumps to and deletes bookmarks', (tester) async {
      final repo = chroniclesRepo()
        ..seedBookmarks(1, [
          const Bookmark(id: 7, bookId: 1, positionMs: 2 * chapterMs + 65000, note: 'Перевал', createdAt: 0),
          const Bookmark(id: 8, bookId: 1, positionMs: chapterMs, createdAt: 0),
        ]);
      final h = await pumpPlayer(tester, repo: repo, state: live());
      await tester.tap(iconButton('Закладки'));
      await settle(tester);
      expect(find.text('Перевал'), findsOneWidget);
      expect(find.text('Глава 3 из 40 · 1:05'), findsOneWidget);
      expect(find.text('Глава 2'), findsOneWidget); // no note → chapter title
      expect(find.text('Глава 2 из 40 · 0:00'), findsOneWidget);

      await tester.tap(find.text('Перевал'));
      await settle(tester);
      expect(h.books.lastOf('seekBook')!.args['positionMs'], 2 * chapterMs + 65000);

      await tester.tap(iconButton('Закладки'));
      await settle(tester);
      await tester.tap(iconButton('Удалить закладку').first);
      await settle(tester);
      expect(h.repo.lastOf('deleteBookmark')!.args, {'id': 8});
      await tester.tap(iconButton('Удалить закладку'));
      await settle(tester);
      expect(find.text('Закладок пока нет'), findsOneWidget);
    });

    testWidgets('add from the sheet', (tester) async {
      final h = await pumpPlayer(tester, state: live());
      await tester.tap(iconButton('Закладки'));
      await settle(tester);
      expect(find.text('Закладок пока нет'), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('addBookmark')));
      await settle(tester);
      await tester.tap(find.byKey(const ValueKey('saveBookmark')));
      await settle(tester);
      expect(h.repo.lastOf('addBookmark')!.args['note'], '');
      expect(find.text('Глава 17'), findsOneWidget);
    });
  });

  group('dock sheets', () {
    testWidgets('speed opens the speed sheet', (tester) async {
      await pumpPlayer(tester, state: live());
      await tester.tap(find.text('скорость'));
      await settle(tester);
      expect(find.byType(SpeedSheet), findsOneWidget);
    });

    testWidgets('timer opens the sleep timer sheet', (tester) async {
      await pumpPlayer(tester, state: live());
      await tester.tap(find.text('таймер'));
      await settle(tester);
      expect(find.byType(SleepTimerSheet), findsOneWidget);
    });

    testWidgets('end-of-chapter timer shows «конец гл.»', (tester) async {
      final h = BooksHarness(
        repo: chroniclesRepo(),
        books: FakeBookPlayback(initial: live()),
      );
      h.playback.sleepTimer.start(const SleepAtEndOfTrack());
      await pumpBooks(tester, h, const BookPlayerScreen(bookId: 1));
      expect(find.text('конец гл.'), findsOneWidget);
      h.playback.sleepTimer.cancel();
    });

    testWidgets('duration timer shows the remaining time', (tester) async {
      final h = BooksHarness(
        repo: chroniclesRepo(),
        books: FakeBookPlayback(initial: live()),
      );
      h.playback.sleepTimer.startMinutes(30);
      await pumpBooks(tester, h, const BookPlayerScreen(bookId: 1));
      expect(find.text('30:00'), findsOneWidget);
      h.playback.sleepTimer.cancel();
      await settle(tester);
    });
  });

  testWidgets('book without chapter rows plays as one chapter', (tester) async {
    final repo = FakeBooksRepository(
      books: [
        BookListItem(
          book: fakeBook(3, totalMs: hour, positionMs: 30 * minute),
        ),
      ],
    )..seedBookmarks(3, [const Bookmark(id: 1, bookId: 3, positionMs: 10 * minute, createdAt: 0)]);
    await pumpPlayer(tester, repo: repo, bookId: 3);
    expect(textOf(tester, 'bookChapterOf'), 'Глава 1 из 1');
    expect(find.byKey(const ValueKey('bookChapterTitle')), findsNothing);
    expect(textOf(tester, 'bookPercent'), '50%');
    await tester.tap(iconButton('Закладки'));
    await settle(tester);
    expect(find.text('10:00'), findsOneWidget);
  });

  testWidgets('large font 2.0 lays out without overflow', (tester) async {
    await pumpPlayer(tester, state: live(), textScale: 2.0);
    expect(tester.takeException(), isNull);
    expect(find.byKey(const ValueKey('bookPercent')), findsOneWidget);
    await tester.drag(find.byType(CustomScrollView), const Offset(0, -2000));
    await settle(tester);
    expect(tester.takeException(), isNull);
    expect(find.text('скорость'), findsOneWidget);
  });

  testWidgets('English texts', (tester) async {
    await pumpPlayer(tester, locale: const Locale('en'));
    expect(find.text('AUDIOBOOK'), findsOneWidget);
    expect(textOf(tester, 'bookRemaining'), contains('7 h 12 min'));
  });

  for (final size in phoneSizes) {
    testWidgets('fits ${size.width.toInt()}×${size.height.toInt()} without scrolling', (tester) async {
      final h = BooksHarness(
        repo: chroniclesRepo(),
        books: FakeBookPlayback(initial: live()),
      );
      await pumpBooks(tester, h, const BookPlayerScreen(bookId: 1), size: size);
      expectNothingScrolls(tester);
      expect(tester.getRect(find.text('закладка')).bottom, lessThanOrEqualTo(size.height));
    });
  }
}
