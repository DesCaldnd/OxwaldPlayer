import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:oxwald_app/domain/providers.dart';
import 'package:oxwald_app/l10n/l10n.dart';
import 'package:oxwald_app/ui/theme/app_theme.dart';

import '../../fakes/fakes.dart';

const hour = 3600000;
const minute = 60000;

/// Fakes bound by [pumpBooks].
class BooksHarness {
  BooksHarness({FakeBooksRepository? repo, FakeBookPlayback? books, FakePlaybackFacade? playback})
    : repo = repo ?? FakeBooksRepository(),
      books = books ?? FakeBookPlayback(),
      playback = playback ?? FakePlaybackFacade();

  final FakeBooksRepository repo;
  final FakeBookPlayback books;
  final FakePlaybackFacade playback;
}

Future<void> _setView(WidgetTester tester, Size size) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
}

/// Pumps [child] as the home of a themed, localized app with [h]'s fakes.
Future<void> pumpBooks(
  WidgetTester tester,
  BooksHarness h,
  Widget child, {
  double textScale = 1.0,
  Size size = const Size(390, 844),
  Locale locale = const Locale('ru'),
}) async {
  await _setView(tester, size);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [...fakeBookOverrides(h.repo, h.books), playbackProvider.overrideWithValue(h.playback)],
      child: MaterialApp(
        theme: buildDarkTheme(),
        locale: locale,
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(textScale)),
          child: child!,
        ),
        home: child,
      ),
    ),
  );
  await settle(tester);
}

/// Lets streams/futures deliver and animations finish.
Future<void> settle(WidgetTester tester) async {
  await tester.pump();
  await tester.pump();
  await tester.pumpAndSettle();
}

/// «Хроники Пятого легиона»: 12 h, 40 chapters, at 4 h 48 min (40%), 1.25×.
FakeBooksRepository chroniclesRepo({double speed = 1.25, int positionMs = 4 * hour + 48 * minute}) =>
    FakeBooksRepository.of([
      fakeBook(
        1,
        title: 'Хроники Пятого легиона',
        author: 'Анна Северова',
        totalMs: 12 * hour,
        positionMs: positionMs,
        chapterIdx: positionMs ~/ (18 * minute),
        speed: speed,
        updatedAt: 100,
      ),
    ]);
