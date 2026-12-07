import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:oxwald_app/domain/providers.dart';
import 'package:oxwald_app/features/music/music_grouping_body.dart';
import 'package:oxwald_app/features/music/music_providers.dart';
import 'package:oxwald_app/features/music/music_screen.dart';
import 'package:oxwald_app/l10n/l10n.dart';
import 'package:oxwald_app/router/app_router.dart';
import 'package:oxwald_app/ui/theme/app_theme.dart';
import 'package:oxwald_app/ui/widgets/widgets.dart';
import 'package:oxwald_core/oxwald_core.dart';

import '../../fakes/fakes.dart';
import '../../helpers.dart';
import 'music_harness.dart';

String _nbsp(String s) => s.replaceAll(' ', ' ');

void main() {
  testWidgets('renders header, chips, summary, analysis card and rows', (tester) async {
    final h = MusicHarness(counts: const LibraryCounts(tracks: 4830, totalMs: 312 * 3600000, analyzed: 3120));
    await h.pump(tester);

    // The big «Музыка» title is gone (the bottom nav already says it): a compact chips row replaces it.
    expect(find.text('Музыка'), findsNothing);
    expect(findIconButton('Поиск'), findsOneWidget);
    expect(findIconButton('Сортировка'), findsOneWidget);
    for (final chip in ['Рекомендованное', 'Все', 'Папки', 'Исполнители', 'Альбомы']) {
      expect(find.text(chip), findsOneWidget);
    }
    expect(find.byWidgetPredicate((w) => w is Text && _nbsp(w.data ?? '') == '4 830 треков · 312 ч'), findsOneWidget);
    expect(findIconButton('Перемешать'), findsOneWidget);
    expect(findIconButton('Волна'), findsOneWidget);
    expect(find.text('Анализ настроения · на зарядке'), findsOneWidget);
    expect(find.byWidgetPredicate((w) => w is Text && _nbsp(w.data ?? '') == '3 120 / 4 830'), findsOneWidget);
    final bar = tester.widget<LinearProgressIndicator>(find.byType(LinearProgressIndicator));
    expect(bar.value, closeTo(3120 / 4830, 1e-9));

    expect(find.text('Вечерний трамвай'), findsOneWidget);
    expect(find.text('Кольцевая · 3:41'), findsOneWidget);
    expect(find.text('Железный Сад · 3:58 · ♥'), findsOneWidget);
    expect(find.text('Дальний Берег · 6:15 · не играл'), findsOneWidget);
    expect(h.repo.trackQueries.last.sort, TrackSort.title);
  });

  testWidgets('analysis card hidden when everything is analyzed; counts update live', (tester) async {
    final h = MusicHarness(counts: const LibraryCounts(tracks: 2, totalMs: 3600000, analyzed: 2));
    await h.pump(tester);
    expect(find.text('Анализ настроения · на зарядке'), findsNothing);
    expect(find.text('2 трека · 1 ч'), findsOneWidget);

    h.repo.setCounts(const LibraryCounts(tracks: 3, totalMs: 7200000, analyzed: 1));
    await tester.pumpAndSettle();
    expect(find.text('3 трека · 2 ч'), findsOneWidget);
    expect(find.text('Анализ настроения · на зарядке'), findsOneWidget);
  });

  testWidgets('tap plays the visible list from the tapped index', (tester) async {
    final h = MusicHarness();
    await h.pump(tester);
    await tester.tap(find.text('Ветер с залива'));
    await tester.pump();
    final call = h.playback.lastOf('playTracks')!;
    final ids = h.repo.query(const TrackQuery()).map((i) => i.track.id).toList();
    expect(call.args['trackIds'], ids);
    expect(call.args['startIndex'], ids.indexOf(2));
    expect(call.args['source'], PlaySource.library);
  });

  testWidgets('current track title is highlighted and follows snapshots', (tester) async {
    final h = MusicHarness(
      snapshot: PlaybackSnapshot(current: fakeTrack(6, title: 'Высота')),
    );
    await h.pump(tester);
    final accent = OxwaldTokens.dark.accent;
    Color? colorOf(String title) => tester.widget<Text>(find.text(title)).style?.color;
    expect(colorOf('Высота'), accent);
    expect(colorOf('Вьюга'), isNot(accent));

    h.playback.emit(PlaybackSnapshot(current: fakeTrack(7, title: 'Вьюга')));
    await tester.pumpAndSettle();
    expect(colorOf('Вьюга'), accent);
    expect(colorOf('Высота'), isNot(accent));
  });

  testWidgets('Перемешать sets shuffle and plays all from a random track', (tester) async {
    final h = MusicHarness(snapshot: const PlaybackSnapshot(source: QueueSourceMode.recommendations));
    await h.pump(tester);
    await tester.tap(findIconButton('Перемешать'));
    await tester.pump();
    expect(h.playback.methods, ['setOrder', 'setSourceMode', 'playTracks']);
    expect(h.playback.calls[0].args['order'], QueueOrder.shuffle);
    expect(h.playback.calls[1].args['mode'], QueueSourceMode.normal);
    final play = h.playback.calls[2];
    expect((play.args['trackIds']! as List).length, 10);
    expect(play.args['source'], PlaySource.shuffle);
    expect(play.args['startIndex'], inInclusiveRange(0, 9));
  });

  testWidgets('Волна switches to recommendations and plays', (tester) async {
    final h = MusicHarness();
    await h.pump(tester);
    await tester.tap(findIconButton('Волна'));
    await tester.pump();
    expect(h.playback.methods, ['setSourceMode', 'playTracks']);
    expect(h.playback.calls[0].args['mode'], QueueSourceMode.recommendations);
    expect(h.playback.calls[1].args['source'], PlaySource.recommendations);
  });

  testWidgets('Волна / Перемешать on an empty library', (tester) async {
    final h = MusicHarness(items: []);
    await h.pump(tester);
    expect(find.text('Здесь пока нет треков'), findsOneWidget);
    await tester.tap(findIconButton('Перемешать'));
    await tester.pump();
    expect(h.playback.calls, isEmpty);
    await tester.tap(findIconButton('Волна'));
    await tester.pump();
    expect(h.playback.methods, ['setSourceMode', 'playPause']);
  });

  testWidgets('grouping chips switch content and keep state', (tester) async {
    final h = MusicHarness();
    await h.pump(tester);
    await tester.ensureVisible(find.text('Папки'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Папки'));
    await tester.pumpAndSettle();
    expect(find.byType(MusicGroupingBody), findsOneWidget);
    expect(find.byKey(const ValueKey('music-grouping-folders')), findsOneWidget);
    expect(find.text('Вечерний трамвай'), findsNothing);
    // Sort applies to "Все" only.
    expect(findIconButton('Сортировка'), findsNothing);
    expect(h.container.read(musicGroupingProvider), MusicGrouping.folders);

    await tester.ensureVisible(find.text('Альбомы'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Альбомы'));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('music-grouping-albums')), findsOneWidget);
    await tester.ensureVisible(find.text('Исполнители'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Исполнители'));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('music-grouping-artists')), findsOneWidget);

    await tester.ensureVisible(find.text('Все'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Все'));
    await tester.pumpAndSettle();
    expect(find.text('Вечерний трамвай'), findsOneWidget);
  });

  testWidgets('repository failure shows an error message', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      ProviderScope(
        child: MaterialApp(
          theme: buildDarkTheme(),
          locale: const Locale('ru'),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: const MusicScreen(),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Не удалось загрузить библиотеку'), findsOneWidget);
  });

  testWidgets('registered as the music tab of the default router', (tester) async {
    final repo = FakeLibraryRepository(items: demoItems());
    final container = ProviderContainer(overrides: fakeOverrides(repo));
    addTearDown(container.dispose);
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp.router(
          routerConfig: container.read(appRouterProvider),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          locale: const Locale('ru'),
          theme: buildDarkTheme(),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byType(MusicScreen), findsOneWidget);
    expect(container.read(musicGroupingProvider), MusicGrouping.recommended);
    expect(find.text('Быстрый старт'), findsOneWidget);
    expect(container.read(libraryRepositoryProvider), same(repo));
  });

  testWidgets('English locale', (tester) async {
    final h = MusicHarness(counts: const LibraryCounts(tracks: 1, totalMs: 3600000));
    await h.pump(tester, locale: const Locale('en'));
    expect(find.text('Music'), findsNothing);
    expect(findIconButton('Shuffle'), findsOneWidget);
    expect(findIconButton('Search'), findsOneWidget);
    expect(find.text('All'), findsOneWidget);
    expect(find.text('Кольцевая · 3:41'), findsOneWidget);
  });

  for (final scale in [1.5, 2.0]) {
    testWidgets('no overflow at ${scale}x text scale', (tester) async {
      final h = MusicHarness(counts: const LibraryCounts(tracks: 4830, totalMs: 312 * 3600000, analyzed: 3120));
      await h.pump(tester, textScale: scale, size: const Size(360, 800));
      expect(tester.takeException(), isNull);
      // Rows grew to fit the text.
      final row = tester.getSize(find.byType(TrackTile).first);
      expect(row.height, greaterThan(60));

      // Sheets and selection mode at large scale as well.
      await tester.tap(findIconButton('Сортировка'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      Navigator.of(tester.element(find.byType(AppBottomSheet))).pop();
      await tester.pumpAndSettle();

      await tester.tap(
        find.byWidgetPredicate((w) => w is AppIconButton && w.semanticLabel == 'Действия с треком').first,
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      Navigator.of(tester.element(find.byType(AppBottomSheet))).pop();
      await tester.pumpAndSettle();

      await tester.longPress(find.byType(TrackTile).first);
      await tester.pumpAndSettle();
      expect(find.text('Выбрано: 1'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('semantics labels', (tester) async {
    final handle = tester.ensureSemantics();
    final h = MusicHarness(counts: const LibraryCounts(tracks: 10, totalMs: 3600000, analyzed: 1));
    await h.pump(tester);
    expect(find.bySemanticsLabel('Поиск'), findsOneWidget);
    expect(find.bySemanticsLabel('Сортировка'), findsOneWidget);
    expect(find.bySemanticsLabel('Группировка'), findsOneWidget);
    expect(find.bySemanticsLabel('Алфавитный указатель'), findsOneWidget);
    expect(find.bySemanticsLabel('Действия с треком'), findsWidgets);
    expect(find.bySemanticsLabel(RegExp('Вечерний трамвай')), findsWidgets);

    await tester.longPress(find.text('Вечерний трамвай'));
    await tester.pumpAndSettle();
    expect(find.bySemanticsLabel('Отменить выбор'), findsOneWidget);
    expect(find.bySemanticsLabel('Выбрать все'), findsOneWidget);
    expect(find.bySemanticsLabel('Действия с выбранными'), findsOneWidget);
    for (final label in ['Играть', 'Далее', 'В конец', 'Теги', 'В плейлист', 'Лайк', 'Скрыть', 'Удалить']) {
      expect(find.bySemanticsLabel(label), findsOneWidget, reason: label);
    }
    handle.dispose();
  });
}
