import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:oxwald_app/domain/providers.dart';
import 'package:oxwald_app/features/music/music_providers.dart';
import 'package:oxwald_app/ui/widgets/widgets.dart';
import 'package:oxwald_core/oxwald_core.dart';

import '../../fakes/fakes.dart';
import '../../helpers.dart';
import 'music_harness.dart';

List<String> _visibleTitles(WidgetTester tester) =>
    tester.widgetList<TrackTile>(find.byType(TrackTile)).map((t) => t.title).toList();

void main() {
  group('search', () {
    testWidgets('debounces 150 ms and filters by title/artist/album/path', (tester) async {
      final h = MusicHarness(
        items: [
          ...demoItems(),
          TrackListItem(
            track: fakeTrack(20, title: 'Dust', artist: 'Nobody', path: '/storage/Download/rare.flac'),
          ),
        ],
      );
      await h.pump(tester);
      await tester.tap(findIconButton('Поиск'));
      await tester.pumpAndSettle();
      expect(find.byType(TextField), findsOneWidget);
      expect(find.text('Папки'), findsNothing);
      expect(find.text('Перемешать'), findsNothing);

      final before = h.repo.trackQueries.length;
      await tester.enterText(find.byType(TextField), 'се');
      await tester.pump(const Duration(milliseconds: 100));
      await tester.enterText(find.byType(TextField), 'север');
      await tester.pump(const Duration(milliseconds: 149));
      expect(h.repo.trackQueries.length, before, reason: 'still debouncing');
      expect(h.container.read(musicQueryProvider).search, '');
      await tester.pump(const Duration(milliseconds: 1));
      await tester.pumpAndSettle();
      expect(h.container.read(musicQueryProvider).search, 'север');
      expect(h.repo.trackQueries.length, before + 1);
      expect(h.repo.trackQueries.last.search, 'север');
      expect(_visibleTitles(tester), ['Высота', 'Пепел над городом']);

      // Tap on a search result plays the results with the search source.
      await tester.tap(find.text('Пепел над городом'));
      await tester.pump();
      final call = h.playback.lastOf('playTracks')!;
      expect(call.args['trackIds'], [6, 8]);
      expect(call.args['startIndex'], 1);
      expect(call.args['source'], PlaySource.search);

      // Path match.
      await tester.enterText(find.byType(TextField), 'download');
      await tester.pump(musicSearchDebounce);
      await tester.pumpAndSettle();
      expect(_visibleTitles(tester), ['Dust']);

      // Nothing found.
      await tester.enterText(find.byType(TextField), 'zzz');
      await tester.testTextInput.receiveAction(TextInputAction.search);
      await tester.pumpAndSettle();
      expect(find.text('Ничего не найдено'), findsOneWidget);

      // Close resets the query.
      await tester.tap(findIconButton('Закрыть поиск'));
      await tester.pumpAndSettle();
      expect(find.text('Папки'), findsOneWidget);
      expect(h.container.read(musicQueryProvider).search, '');
      expect(_visibleTitles(tester), contains('Вечерний трамвай'));
    });

    testWidgets('back closes search; search switches grouping to Все', (tester) async {
      final h = MusicHarness();
      await h.pump(tester);
      await tester.ensureVisible(find.text('Папки'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Папки'));
      await tester.pumpAndSettle();
      await tester.tap(findIconButton('Поиск'));
      await tester.pumpAndSettle();
      expect(h.container.read(musicGroupingProvider), MusicGrouping.all);
      expect(find.byType(TrackTile), findsWidgets);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.byType(TextField), findsNothing);
      expect(find.text('Папки'), findsOneWidget);
    });
  });

  group('sort & filter sheet', () {
    Future<void> openSheet(WidgetTester tester) async {
      await tester.tap(findIconButton('Сортировка'));
      await tester.pumpAndSettle();
      expect(find.text('Сортировка и фильтр'), findsOneWidget);
    }

    testWidgets('shows all sorts, directions and filters', (tester) async {
      final h = MusicHarness();
      await h.pump(tester);
      await openSheet(tester);
      for (final label in [
        'Название',
        'Исполнитель',
        'Дата добавления',
        'Прослушивания',
        'Длительность',
        'Рейтинг',
        'По возрастанию',
        'По убыванию',
        'Все',
        'Ни разу не играли',
        'С лайком',
        'Скрытые',
      ]) {
        expect(
          find.descendant(of: find.byType(AppBottomSheet), matching: find.text(label)),
          findsOneWidget,
          reason: label,
        );
      }
      final selected = tester
          .widgetList<AppPill>(find.byType(AppPill))
          .where((p) => p.variant == AppPillVariant.inverted)
          .map((p) => p.label);
      expect(selected, ['Название', 'По возрастанию', 'Все']);
    });

    testWidgets('sort changes re-query and reorder the list; index only for name sorts', (tester) async {
      final h = MusicHarness();
      await h.pump(tester, size: const Size(390, 1400));
      await openSheet(tester);
      await tester.tap(find.text('Длительность'));
      await tester.pumpAndSettle();
      expect(h.repo.trackQueries.last.sort, TrackSort.duration);
      await tester.tap(find.text('По убыванию'));
      await tester.pumpAndSettle();
      expect(h.repo.trackQueries.last.descending, isTrue);
      Navigator.of(tester.element(find.byType(AppBottomSheet))).pop();
      await tester.pumpAndSettle();
      expect(_visibleTitles(tester).first, 'Вьюга'); // 6:15, the longest
      expect(find.bySemanticsLabel('Алфавитный указатель'), findsNothing);

      await openSheet(tester);
      await tester.tap(find.text('Исполнитель'));
      await tester.tap(find.text('По возрастанию'));
      await tester.pumpAndSettle();
      Navigator.of(tester.element(find.byType(AppBottomSheet))).pop();
      await tester.pumpAndSettle();
      expect(_visibleTitles(tester).take(3), ['1999', 'Alpha', 'Вьюга']); // Prince, Zed, Дальний Берег
      expect(find.bySemanticsLabel('Алфавитный указатель'), findsOneWidget);
    });

    testWidgets('filters: never played, liked, hidden, all', (tester) async {
      final h = MusicHarness();
      await h.repo.setHidden([10], true);
      await h.pump(tester, size: const Size(390, 1400));
      expect(_visibleTitles(tester), isNot(contains('1999')));

      Future<void> pick(String label) async {
        await openSheet(tester);
        await tester.tap(find.descendant(of: find.byType(AppBottomSheet), matching: find.text(label)));
        await tester.pumpAndSettle();
        Navigator.of(tester.element(find.byType(AppBottomSheet))).pop();
        await tester.pumpAndSettle();
      }

      await pick('Ни разу не играли');
      expect(h.repo.trackQueries.last.filter, TrackFilterKind.neverPlayed);
      expect(_visibleTitles(tester), ['Вьюга']);
      await pick('С лайком');
      expect(_visibleTitles(tester), ['Время стали']);
      await pick('Скрытые');
      expect(_visibleTitles(tester), ['1999']);
      await pick('Все');
      expect(_visibleTitles(tester).length, 9);
    });
  });
}
