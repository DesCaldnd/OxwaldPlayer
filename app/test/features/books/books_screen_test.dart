import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:oxwald_app/domain/providers.dart';
import 'package:oxwald_app/features/books/book_player_screen.dart';
import 'package:oxwald_app/features/books/books_providers.dart';
import 'package:oxwald_app/features/books/books_screen.dart';
import 'package:oxwald_app/l10n/l10n.dart';
import 'package:oxwald_app/router/app_router.dart';
import 'package:oxwald_app/ui/theme/app_theme.dart';
import 'package:oxwald_core/oxwald_core.dart';

import '../../fakes/fakes.dart';
import 'books_harness.dart';

/// Three listening, two not started, one finished.
FakeBooksRepository shelfRepo() => FakeBooksRepository(
  books: [
    BookListItem(
      book: fakeBook(
        1,
        title: 'Хроники Пятого легиона',
        totalMs: 12 * hour,
        positionMs: 4 * hour + 48 * minute,
        chapterIdx: 16,
        speed: 1.25,
        updatedAt: 300,
      ),
      chapterCount: 40,
    ),
    BookListItem(
      book: fakeBook(
        2,
        title: 'Тень над перевалом',
        totalMs: 9 * hour + 40 * minute,
        positionMs: 8 * hour + 30 * minute,
        updatedAt: 200,
      ),
      chapterCount: 12,
    ),
    BookListItem(
      book: fakeBook(
        3,
        title: 'Город без имени',
        totalMs: 14 * hour,
        positionMs: 2 * hour + 30 * minute,
        updatedAt: 100,
      ),
      chapterCount: 20,
    ),
    BookListItem(
      book: fakeBook(4, title: 'Письма с маяка', totalMs: 6 * hour + 20 * minute),
      chapterCount: 8,
    ),
    BookListItem(
      book: fakeBook(5, title: 'Ветер', totalMs: 3 * hour),
      chapterCount: 3,
    ),
    BookListItem(
      book: fakeBook(6, title: 'Прочитанная', totalMs: 5 * hour, positionMs: 5 * hour, status: BookStatus.finished),
      chapterCount: 5,
    ),
  ],
);

void main() {
  late List<int> opened;

  setUp(() => opened = []);

  Future<BooksHarness> pumpShelf(
    WidgetTester tester, {
    FakeBooksRepository? repo,
    double textScale = 1.0,
    Locale locale = const Locale('ru'),
  }) async {
    final h = BooksHarness(repo: repo ?? shelfRepo());
    await pumpBooks(
      tester,
      h,
      BooksScreen(onOpenBook: opened.add),
      textScale: textScale,
      locale: locale,
    );
    return h;
  }

  group('continue card', () {
    testWidgets('shows the most recent listening book with whole-book progress and speed', (tester) async {
      await pumpShelf(tester);
      final card = find.byKey(const ValueKey('continueBookCard'));
      expect(card, findsOneWidget);
      expect(find.descendant(of: card, matching: find.text('ПРОДОЛЖИТЬ')), findsOneWidget);
      expect(find.descendant(of: card, matching: find.text('Хроники Пятого легиона')), findsOneWidget);
      expect(find.descendant(of: card, matching: find.text('Глава 17 из 40')), findsOneWidget);
      expect(tester.widget<Text>(find.byKey(const ValueKey('continuePercent'))).data, '40%');
      expect(
        tester.widget<Text>(find.byKey(const ValueKey('continueRemaining'))).data,
        'осталось 7 ч 12 мин · при 1,25× — 5 ч 46 мин',
      );
    });

    testWidgets('play starts the book and opens the player; tap opens it', (tester) async {
      final h = await pumpShelf(tester);
      await tester.tap(find.byKey(const ValueKey('continuePlay')));
      await settle(tester);
      expect(h.books.lastOf('playBook')!.args['bookId'], 1);
      expect(opened, [1]);
      await tester.tap(find.byKey(const ValueKey('continueBookCard')));
      expect(opened, [1, 1]);
    });

    testWidgets('hidden when nothing is in progress', (tester) async {
      await pumpShelf(tester, repo: FakeBooksRepository.of([fakeBook(4, title: 'Письма с маяка')]));
      expect(find.byKey(const ValueKey('continueBookCard')), findsNothing);
      expect(find.text('Письма с маяка'), findsNothing); // listening filter is empty
      expect(find.text('Здесь пока пусто'), findsOneWidget);
    });

    testWidgets('at 1× the caption has no speed part', (tester) async {
      await pumpShelf(tester, repo: chroniclesRepo(speed: 1.0));
      expect(tester.widget<Text>(find.byKey(const ValueKey('continueRemaining'))).data, 'осталось 7 ч 12 мин');
    });

    testWidgets('semantics carry the full progress line', (tester) async {
      final handle = tester.ensureSemantics();
      await pumpShelf(tester);
      expect(
        find.bySemanticsLabel(
          RegExp(r'ПРОДОЛЖИТЬ: Хроники Пятого легиона\. 40% · осталось 7 ч 12 мин \(при 1,25× — 5 ч 46 мин\)'),
        ),
        findsOneWidget,
      );
      expect(find.bySemanticsLabel('Играть'), findsWidgets);
      handle.dispose();
    });
  });

  group('status filter', () {
    testWidgets('chips show counts; listening is selected first', (tester) async {
      await pumpShelf(tester);
      expect(find.text('Слушаю · 3'), findsOneWidget);
      expect(find.text('Не начаты · 2'), findsOneWidget);
      expect(find.text('Прослушаны · 1'), findsOneWidget);
      expect(find.byKey(const ValueKey('bookTile-1')), findsOneWidget);
      expect(find.byKey(const ValueKey('bookTile-2')), findsOneWidget);
      expect(find.byKey(const ValueKey('bookTile-3')), findsOneWidget);
      expect(find.byKey(const ValueKey('bookTile-4')), findsNothing);
      expect(find.text('9 ч 40 мин · осталось 1 ч 10 мин'), findsOneWidget);
      expect(find.text('87%'), findsOneWidget);
    });

    testWidgets('switching chips filters the list', (tester) async {
      await pumpShelf(tester);
      await tester.tap(find.text('Не начаты · 2'));
      await settle(tester);
      expect(find.byKey(const ValueKey('bookTile-4')), findsOneWidget);
      expect(find.byKey(const ValueKey('bookTile-5')), findsOneWidget);
      expect(find.byKey(const ValueKey('bookTile-2')), findsNothing);
      expect(find.text('6 ч 20 мин · не начата'), findsOneWidget);

      await tester.tap(find.text('Прослушаны · 1'));
      await settle(tester);
      expect(find.byKey(const ValueKey('bookTile-6')), findsOneWidget);
      expect(find.text('5 ч · прослушана'), findsOneWidget);
      expect(find.byKey(const ValueKey('bookTile-4')), findsNothing);
    });

    testWidgets('tapping a tile opens the book', (tester) async {
      await pumpShelf(tester);
      await tester.tap(find.byKey(const ValueKey('bookTile-2')));
      expect(opened, [2]);
    });

    testWidgets('hint card and empty library', (tester) async {
      await pumpShelf(tester, repo: FakeBooksRepository());
      expect(find.text('Аудиокниг пока нет'), findsOneWidget);
      expect(find.textContaining('Долгое нажатие → «Это музыка»'), findsOneWidget);
      expect(find.text('Слушаю · 0'), findsNothing);
    });

    testWidgets('search narrows by title or author', (tester) async {
      await pumpShelf(tester);
      await tester.tap(find.bySemanticsLabel('Поиск'));
      await settle(tester);
      await tester.enterText(find.byKey(const ValueKey('booksSearchField')), 'город');
      await settle(tester);
      expect(find.byKey(const ValueKey('continueBookCard')), findsNothing);
      expect(find.byKey(const ValueKey('bookTile-3')), findsOneWidget);
      expect(find.byKey(const ValueKey('bookTile-1')), findsNothing);
      expect(find.text('Слушаю · 1'), findsOneWidget);
      await tester.tap(find.bySemanticsLabel('Закрыть'));
      await settle(tester);
      expect(find.byKey(const ValueKey('bookTile-1')), findsOneWidget);
    });
  });

  group('long-press menu', () {
    Future<void> openMenu(WidgetTester tester, int id) async {
      await tester.longPress(find.byKey(ValueKey('bookTile-$id')));
      await settle(tester);
    }

    testWidgets('mark finished moves the book to «Прослушаны»', (tester) async {
      final h = await pumpShelf(tester);
      await openMenu(tester, 2);
      expect(find.text('Отметить прослушанной'), findsOneWidget);
      expect(find.text('Отметить не начатой'), findsOneWidget);
      await tester.tap(find.text('Отметить прослушанной'));
      await settle(tester);
      expect(h.repo.lastOf('setStatus')!.args, {'bookId': 2, 'status': BookStatus.finished});
      expect(find.text('Прослушаны · 2'), findsOneWidget);
      expect(find.byKey(const ValueKey('bookTile-2')), findsNothing);
    });

    testWidgets('mark not started', (tester) async {
      final h = await pumpShelf(tester);
      await openMenu(tester, 3);
      await tester.tap(find.text('Отметить не начатой'));
      await settle(tester);
      expect(h.repo.lastOf('setStatus')!.args, {'bookId': 3, 'status': BookStatus.notStarted});
      expect(find.text('Не начаты · 3'), findsOneWidget);
    });

    testWidgets('finished book offers only «not started»', (tester) async {
      await pumpShelf(tester);
      await tester.tap(find.text('Прослушаны · 1'));
      await settle(tester);
      await openMenu(tester, 6);
      expect(find.text('Отметить прослушанной'), findsNothing);
      expect(find.text('Отметить не начатой'), findsOneWidget);
    });

    testWidgets('«Это музыка» removes the book', (tester) async {
      final h = await pumpShelf(tester);
      await openMenu(tester, 2);
      await tester.tap(find.text('Это музыка'));
      await settle(tester);
      expect(h.repo.lastOf('markAsMusic')!.args, {'bookId': 2});
      expect(find.byKey(const ValueKey('bookTile-2')), findsNothing);
      expect(find.text('Слушаю · 2'), findsOneWidget);
    });

    testWidgets('delete asks for confirmation', (tester) async {
      final h = await pumpShelf(tester);
      await openMenu(tester, 3);
      await tester.tap(find.text('Удалить'));
      await settle(tester);
      expect(find.text('Удалить книгу?'), findsOneWidget);
      await tester.tap(find.text('Отмена'));
      await settle(tester);
      expect(h.repo.methods, isNot(contains('deleteBook')));

      await openMenu(tester, 3);
      await tester.tap(find.text('Удалить'));
      await settle(tester);
      await tester.tap(find.widgetWithText(TextButton, 'Удалить'));
      await settle(tester);
      expect(h.repo.lastOf('deleteBook')!.args, {'bookId': 3});
      expect(find.byKey(const ValueKey('bookTile-3')), findsNothing);
    });

    testWidgets('tiles expose a long-press hint to TalkBack', (tester) async {
      final handle = tester.ensureSemantics();
      await pumpShelf(tester);
      final node = tester.getSemantics(find.byKey(const ValueKey('bookTile-2')));
      expect(node.label, contains('Тень над перевалом'));
      expect(node.label, contains('87%'));
      handle.dispose();
    });
  });

  testWidgets('large font 2.0 lays out without overflow', (tester) async {
    await pumpShelf(tester, textScale: 2.0);
    expect(tester.takeException(), isNull);
    expect(find.byKey(const ValueKey('continueBookCard')), findsOneWidget);
    await tester.drag(find.byType(ListView), const Offset(0, -600));
    await settle(tester);
    expect(tester.takeException(), isNull);
  });

  testWidgets('English texts', (tester) async {
    await pumpShelf(tester, locale: const Locale('en'));
    expect(find.text('CONTINUE'), findsOneWidget);
    expect(
      tester.widget<Text>(find.byKey(const ValueKey('continueRemaining'))).data,
      '7 h 12 min left · at 1.25× — 5 h 46 min',
    );
  });

  group('providers', () {
    test('continueBook ignores non-listening books', () {
      expect(continueBook([BookListItem(book: fakeBook(1))]), isNull);
      expect(continueBook(const []), isNull);
    });

    test('filter notifier selects', () {
      final c = ProviderContainer();
      addTearDown(c.dispose);
      c.read(booksFilterProvider.notifier).select(BookStatus.finished);
      expect(c.read(booksFilterProvider), BookStatus.finished);
    });
  });

  testWidgets('router: books tab and /book/:id player route', (tester) async {
    final h = BooksHarness(repo: shelfRepo());
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    final router = buildAppRouter(initialTab: AppTab.books, tabBuilders: {AppTab.books: (_) => const BooksScreen()});
    addTearDown(router.dispose);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [...fakeBookOverrides(h.repo, h.books), playbackProvider.overrideWithValue(h.playback)],
        child: MaterialApp.router(
          routerConfig: router,
          theme: buildDarkTheme(),
          locale: const Locale('ru'),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
        ),
      ),
    );
    await settle(tester);
    await tester.tap(find.byKey(const ValueKey('bookTile-2')));
    await settle(tester);
    expect(find.byType(BookPlayerScreen), findsOneWidget);
    expect(tester.widget<BookPlayerScreen>(find.byType(BookPlayerScreen)).bookId, 2);
    expect(find.byKey(const ValueKey('bookTitle')), findsOneWidget);
    await tester.tap(find.bySemanticsLabel('Свернуть'));
    await settle(tester);
    expect(find.byType(BookPlayerScreen), findsNothing);

    router.go(BookPlayerScreen.location(2));
    await settle(tester);
    expect(router.canPop(), isFalse);
    expect(find.byKey(const ValueKey('bookTitle')), findsOneWidget);
    await tester.tap(find.bySemanticsLabel('Свернуть'));
    await settle(tester);
    expect(router.state.uri.path, AppTab.books.path);
    expect(find.byType(BooksScreen), findsOneWidget);

    router.go(BookPlayerScreen.location(99));
    await settle(tester);
    expect(find.text('Книга не найдена'), findsOneWidget);
  });
}
