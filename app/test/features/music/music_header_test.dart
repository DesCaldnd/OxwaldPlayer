import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:oxwald_app/domain/library_repository.dart';
import 'package:oxwald_app/features/music/alphabet.dart';
import 'package:oxwald_app/features/music/music_header.dart';
import 'package:oxwald_app/features/music/music_providers.dart';
import 'package:oxwald_app/features/music/music_root_header.dart';
import 'package:oxwald_app/ui/widgets/widgets.dart';
import 'package:oxwald_core/oxwald_core.dart';

import '../../fakes/fakes.dart';
import '../../helpers.dart';
import 'music_grouping_harness.dart';
import 'music_harness.dart';

/// [n] tracks of one letter, in title order.
List<TrackListItem> _songs(int n) => [
  for (var i = 1; i <= n; i++)
    TrackListItem(
      track: fakeTrack(
        i,
        title: 'Song ${i.toString().padLeft(4, '0')}',
        artist: 'Artist ${i % 7}',
        album: 'Album ${i % 9}',
      ),
      plays: 1,
    ),
];

const _counts = LibraryCounts(tracks: 600, totalMs: 40 * 3600000, analyzed: 600);

/// Bottom edge of the root header while it is on screen, else null.
double? _headerBottom(WidgetTester tester) {
  final header = find.byType(MusicRootHeader);
  if (header.evaluate().isEmpty) return null;
  final bottom = tester.getRect(header).bottom;
  return bottom > 0.5 ? bottom : null;
}

Finder get _list => find.byType(CustomScrollView).first;

Future<void> _scroll(WidgetTester tester, double dy) async {
  await tester.drag(_list, Offset(0, -dy));
  await tester.pump();
}

void main() {
  group('collapse on scroll', () {
    testWidgets('hides when scrolling down, comes back at once when scrolling up, snaps on release', (tester) async {
      final h = MusicHarness(items: _songs(300), counts: _counts);
      await h.pump(tester);
      final full = _headerBottom(tester)!;
      expect(full, greaterThan(70));

      // Down by a lot: the header is gone.
      await _scroll(tester, 400);
      await tester.pumpAndSettle();
      expect(_headerBottom(tester), isNull);
      expect(find.text('Song 0001'), findsNothing);

      // A short pull back (finger down 30 px): the header is back at once, partially (floating) ...
      final gesture = await tester.startGesture(tester.getCenter(_list));
      await gesture.moveBy(const Offset(0, 25));
      await tester.pump();
      await gesture.moveBy(const Offset(0, 25));
      await tester.pump();
      final partial = _headerBottom(tester);
      expect(partial, isNotNull);
      expect(partial, lessThan(full));
      // ... and snaps open on release.
      await gesture.up();
      await tester.pumpAndSettle();
      expect(_headerBottom(tester), full);

      // Scrolling down a little leaves it half hidden while dragging, and it snaps shut on release.
      final down = await tester.startGesture(tester.getCenter(_list));
      await down.moveBy(const Offset(0, -20));
      await tester.pump();
      await down.moveBy(const Offset(0, -20));
      await tester.pump();
      expect(_headerBottom(tester), lessThan(full));
      await down.up();
      await tester.pumpAndSettle();
      final settled = _headerBottom(tester);
      expect(settled == null || settled == full, isTrue, reason: 'snap: fully open or fully closed, got $settled');
    });

    testWidgets('the list keeps lazy fixed-extent rows and the header takes no space when hidden', (tester) async {
      final h = MusicHarness(items: _songs(5000), counts: _counts);
      await h.pump(tester);
      expect(find.byType(SliverFixedExtentList), findsOneWidget);
      expect(find.byType(ListView), findsNothing);
      expect(find.byType(TrackTile).evaluate().length, lessThan(40));
      final before = tester.getTopLeft(find.byType(TrackTile).first).dy;
      expect(before, greaterThan(70)); // below the header

      await _scroll(tester, 600);
      await tester.pumpAndSettle();
      expect(_headerBottom(tester), isNull);
      expect(find.byType(TrackTile).evaluate().length, lessThan(40));
      // With the header gone the first fully visible row starts at the very top.
      final tops = [for (final e in find.byType(TrackTile).evaluate()) tester.getTopLeft(find.byWidget(e.widget)).dy];
      expect(tops.where((y) => y >= 0).reduce((a, b) => a < b ? a : b), lessThan(60));
    });

    testWidgets('folders, artists and albums collapse the same way', (tester) async {
      final items = [
        for (var i = 1; i <= 120; i++)
          TrackListItem(
            track: fakeTrack(i, title: 'T$i', artist: 'Artist $i', album: 'Album $i', folderId: 2),
            plays: 1,
          ),
      ];
      final h = groupingHarness(items: items)
        ..repo.musicFolders = [
          for (var i = 1; i <= 40; i++) FolderNode(id: 100 + i, path: '/s/Music/F$i', name: 'F$i', trackCount: 1),
        ];
      await h.pump(tester);
      for (final g in [MusicGrouping.folders, MusicGrouping.artists, MusicGrouping.albums]) {
        h.container.read(musicGroupingProvider.notifier).select(g);
        await tester.pumpAndSettle();
        expect(_headerBottom(tester), isNotNull, reason: '$g starts expanded');
        await tester.drag(find.byType(CustomScrollView).first, const Offset(0, -500));
        await tester.pumpAndSettle();
        expect(_headerBottom(tester), isNull, reason: '$g collapses');
        await tester.drag(find.byType(CustomScrollView).first, const Offset(0, 40));
        await tester.pumpAndSettle();
        expect(_headerBottom(tester), isNotNull, reason: '$g reappears when scrolling up');
      }
    });

    testWidgets('empty library: the header stays, with the message below', (tester) async {
      final h = MusicHarness(items: const [], counts: const LibraryCounts(tracks: 0, totalMs: 0));
      await h.pump(tester);
      expect(_headerBottom(tester), isNotNull);
      expect(find.text('Здесь пока нет треков'), findsOneWidget);
      h.container.read(musicGroupingProvider.notifier).select(MusicGrouping.albums);
      await tester.pumpAndSettle();
      expect(_headerBottom(tester), isNotNull);
      expect(find.text('Здесь пока нет треков'), findsOneWidget);
    });
  });

  group('alphabet index with the collapsed header', () {
    List<TrackListItem> letters() => [
      for (var l = 0; l < 6; l++)
        for (var i = 0; i < 60; i++)
          TrackListItem(
            track: fakeTrack(
              l * 100 + i + 1,
              title: '${String.fromCharCode(0x410 + l)} ${i.toString().padLeft(3, '0')}',
            ),
            plays: 1,
          ),
    ];

    String firstVisible(WidgetTester tester) {
      final top = _headerBottom(tester) ?? 0;
      final rows = find.byType(TrackTile).evaluate().where((e) {
        final box = e.renderObject! as RenderBox;
        return box.localToGlobal(Offset.zero).dy + box.size.height > top + 4;
      });
      return (rows.first.widget as TrackTile).title;
    }

    testWidgets('jump down hides the header; jump back up lands below the revealed header', (tester) async {
      final h = MusicHarness(items: letters(), counts: _counts);
      await h.pump(tester);
      final indexRect = tester.getRect(find.byType(AlphabetIndex));
      // The index sits below the expanded header, never over its buttons.
      expect(indexRect.top, greaterThanOrEqualTo(_headerBottom(tester)! - 0.5));

      Future<void> tapLetter(String l) async {
        await tester.tapAt(tester.getCenter(find.descendant(of: find.byType(AlphabetIndex), matching: find.text(l))));
        await tester.pumpAndSettle();
      }

      await tapLetter('Д');
      expect(_headerBottom(tester), isNull);
      expect(firstVisible(tester), 'Д 000');

      // Reveal the header with a finger drag down, then jump up: the row must not hide under it.
      await tester.drag(_list, const Offset(0, 30));
      await tester.pumpAndSettle();
      expect(_headerBottom(tester), isNotNull);
      await tapLetter('Б');
      expect(firstVisible(tester), 'Б 000');
      await tapLetter('А');
      expect(firstVisible(tester), 'А 000');
      expect(_headerBottom(tester), isNotNull, reason: 'at the very top the header is open');
    });

    testWidgets('while searching the pinned header covers the top: rows land below it', (tester) async {
      final h = MusicHarness(items: letters(), counts: _counts);
      await h.pump(tester);
      await tester.tap(findIconButton('Поиск'));
      await tester.pumpAndSettle();
      final bar = tester.getRect(find.byType(TextField)).bottom;
      await tester.tapAt(tester.getCenter(find.descendant(of: find.byType(AlphabetIndex), matching: find.text('Г'))));
      await tester.pumpAndSettle();
      final row = tester.getRect(find.text('Г 000'));
      expect(row.top, greaterThan(bar - 1));
      expect(find.byType(TextField), findsOneWidget);
    });
  });

  group('pinned headers', () {
    testWidgets('search header stays on screen while the list scrolls', (tester) async {
      final h = MusicHarness(items: _songs(300), counts: _counts);
      await h.pump(tester);
      await tester.tap(findIconButton('Поиск'));
      await tester.pumpAndSettle();
      final field = find.byType(TextField);
      final before = tester.getRect(field);
      await _scroll(tester, 800);
      await tester.pumpAndSettle();
      expect(tester.getRect(field), before);
      expect(find.text('Папки'), findsNothing);
      await tester.drag(_list, const Offset(0, -300));
      await tester.pumpAndSettle();
      expect(tester.getRect(field), before);
      // The query still filters.
      await tester.enterText(field, 'Song 0007');
      await tester.pump(const Duration(milliseconds: 200));
      await tester.pumpAndSettle();
      expect(find.descendant(of: find.byType(TrackTile), matching: find.text('Song 0007')), findsOneWidget);
      expect(tester.getRect(field), before);
    });

    testWidgets('multiselect bar replaces the header and stays pinned; rows do not jump', (tester) async {
      final h = MusicHarness(items: _songs(300), counts: _counts);
      await h.pump(tester);
      await _scroll(tester, 900);
      await tester.pumpAndSettle();
      expect(_headerBottom(tester), isNull);
      final target = find.byType(TrackTile).at(3);
      final title = tester.widget<TrackTile>(target).title;
      final rowTop = tester.getTopLeft(find.text(title)).dy;

      await tester.longPress(target);
      await tester.pumpAndSettle();
      final bar = find.text('Выбрано: 1');
      expect(bar, findsOneWidget);
      expect(
        (tester.getTopLeft(find.text(title)).dy - rowTop).abs(),
        lessThan(1),
        reason: 'the row stays under the finger',
      );
      final barTop = tester.getTopLeft(bar).dy;

      await _scroll(tester, 500);
      await tester.pumpAndSettle();
      expect(tester.getTopLeft(bar).dy, barTop, reason: 'pinned');
      await tester.drag(_list, const Offset(0, 200));
      await tester.pumpAndSettle();
      expect(tester.getTopLeft(bar).dy, barTop, reason: 'does not float away or open the old header');
      expect(find.byType(MusicRootHeader), findsNothing);

      // Cancel: the root header returns (opened by scrolling up).
      await tester.tap(findIconButton('Отменить выбор'));
      await tester.pumpAndSettle();
      expect(find.text('Выбрано: 1'), findsNothing);
      await tester.drag(_list, const Offset(0, 60));
      await tester.pumpAndSettle();
      expect(find.byType(MusicRootHeader), findsOneWidget);
    });

    testWidgets('swapping the header keeps the visible rows in place', (tester) async {
      final h = MusicHarness(items: _songs(300), counts: _counts);
      await h.pump(tester);
      await _scroll(tester, 900);
      await tester.pumpAndSettle();
      // Scrolling up opens the header (floating); the rows below it stay where they are.
      await tester.drag(_list, const Offset(0, 30));
      await tester.pumpAndSettle();
      expect(_headerBottom(tester), isNotNull);
      final title = tester.widget<TrackTile>(find.byType(TrackTile).at(6)).title;
      final before = tester.getTopLeft(find.text(title)).dy;
      await tester.tap(findIconButton('Поиск'));
      await tester.pumpAndSettle();
      expect((tester.getTopLeft(find.text(title)).dy - before).abs(), lessThan(1));
      await tester.tap(findIconButton('Закрыть поиск'));
      await tester.pumpAndSettle();
      expect(find.byType(TextField), findsNothing);
    });

    testWidgets('artist page keeps its own pinned back header and no root header', (tester) async {
      final h = groupingHarness();
      await h.pump(tester);
      h.container.read(musicGroupingProvider.notifier).select(MusicGrouping.artists);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Тихий Порт'));
      await tester.pumpAndSettle();
      expect(find.byType(MusicRootHeader), findsNothing);
      expect(findIconButton('Назад'), findsOneWidget);
      expect(find.text('Блюз'), findsOneWidget);
      // Multiselect inside the page: selection bar above the page, static.
      await tester.longPress(find.text('Блюз'));
      await tester.pumpAndSettle();
      expect(find.text('Выбрано: 1'), findsOneWidget);
      expect(find.byType(MusicRootHeader), findsNothing);
    });
  });

  group('compact header content', () {
    testWidgets('summary line, icon buttons and no big title', (tester) async {
      final h = MusicHarness(counts: _counts);
      await h.pump(tester);
      expect(find.text('Музыка'), findsNothing);
      for (final label in ['Поиск', 'Сортировка', 'Перемешать', 'Волна']) {
        expect(findIconButton(label), findsOneWidget, reason: label);
      }
      expect(
        find.byWidgetPredicate((w) => w is Text && (w.data ?? '').replaceAll(' ', ' ') == '600 треков · 40 ч'),
        findsOneWidget,
      );
      // Whole header: status bar inset + chips row + thin summary line.
      expect(tester.getSize(find.byType(MusicRootHeader)).height, lessThan(100));
      // Sort button opens the sort & filter sheet.
      await tester.tap(findIconButton('Сортировка'));
      await tester.pumpAndSettle();
      expect(find.byType(AppBottomSheet), findsOneWidget);
    });

    testWidgets('other groupings have a single chips row; artists / albums carry the layout toggle in the list bar', (
      tester,
    ) async {
      final h = groupingHarness();
      await h.pump(tester);
      final all = tester.getSize(find.byType(MusicRootHeader)).height;
      h.container.read(musicGroupingProvider.notifier).select(MusicGrouping.albums);
      await tester.pumpAndSettle();
      expect(tester.getSize(find.byType(MusicRootHeader)).height, lessThan(all));
      expect(findIconButton('Сортировка'), findsNothing);
      expect(findIconButton('Вид: сетка или список'), findsOneWidget);
      expect(findIconButton('Поиск'), findsOneWidget);
    });

    testWidgets('analysis: 3 px line + tiny text only while pending; tap opens the settings', (tester) async {
      final h = MusicHarness(counts: const LibraryCounts(tracks: 4830, totalMs: 1, analyzed: 3120));
      await h.pump(tester);
      expect(find.text('Анализ настроения · на зарядке'), findsOneWidget);
      final bar = tester.widget<LinearProgressIndicator>(find.byType(LinearProgressIndicator));
      expect(bar.minHeight, 3);
      expect(bar.value, closeTo(3120 / 4830, 1e-9));
      final withStrip = tester.getSize(find.byType(MusicRootHeader)).height;

      await tester.tap(find.text('Анализ настроения · на зарядке'));
      await tester.pump();
      expect(h.analysisTaps, 1);

      h.repo.setCounts(const LibraryCounts(tracks: 4830, totalMs: 1, analyzed: 4830));
      await tester.pumpAndSettle();
      expect(find.byType(LinearProgressIndicator), findsNothing);
      expect(tester.getSize(find.byType(MusicRootHeader)).height, lessThan(withStrip));

      h.repo.setCounts(const LibraryCounts(tracks: 4830, totalMs: 1, analyzed: 10));
      await tester.pumpAndSettle();
      expect(find.byType(LinearProgressIndicator), findsOneWidget);
    });

    testWidgets('semantics: buttons, group and the analysis strip are labelled', (tester) async {
      final handle = tester.ensureSemantics();
      final h = MusicHarness(counts: const LibraryCounts(tracks: 4830, totalMs: 1, analyzed: 3120));
      await h.pump(tester);
      for (final label in ['Поиск', 'Сортировка', 'Перемешать', 'Волна', 'Группировка']) {
        expect(find.bySemanticsLabel(label), findsOneWidget, reason: label);
      }
      final strip = find.bySemanticsLabel(RegExp('Анализ настроения: 3.120 из 4.830. Открыть настройки'));
      expect(strip, findsOneWidget);
      tester.semantics.tap(find.semantics.byLabel(RegExp('Открыть настройки')));
      await tester.pump();
      expect(h.analysisTaps, 1);
      handle.dispose();
    });

    for (final scale in [1.5, 2.0]) {
      testWidgets('large font ${scale}x: header, collapse and search fit without overflow', (tester) async {
        final h = MusicHarness(
          items: _songs(200),
          counts: const LibraryCounts(tracks: 4830, totalMs: 1, analyzed: 3120),
        );
        await h.pump(tester, textScale: scale, size: const Size(360, 800));
        expect(tester.takeException(), isNull);
        expect(_headerBottom(tester), isNotNull);
        await _scroll(tester, 700);
        await tester.pumpAndSettle();
        expect(_headerBottom(tester), isNull);
        await tester.drag(_list, const Offset(0, 60));
        await tester.pumpAndSettle();
        expect(_headerBottom(tester), isNotNull);
        expect(tester.takeException(), isNull);

        await tester.tap(findIconButton('Поиск'));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        await tester.tap(findIconButton('Закрыть поиск'));
        await tester.pumpAndSettle();
        for (final g in [MusicGrouping.folders, MusicGrouping.artists, MusicGrouping.albums]) {
          h.container.read(musicGroupingProvider.notifier).select(g);
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull, reason: '$g');
        }
      });
    }
  });

  group('MusicHeaderScope', () {
    testWidgets('without a header views add no sliver and extentOf is 0', (tester) async {
      double? extent;
      bool? pinned;
      await tester.pumpWidget(
        MaterialApp(
          home: MusicHeaderScope(
            header: null,
            extent: 50,
            pinned: true,
            child: Builder(
              builder: (context) {
                extent = MusicHeaderScope.extentOf(context);
                pinned = MusicHeaderScope.pinnedOf(context);
                return const CustomScrollView(slivers: [MusicHeaderSliver()]);
              },
            ),
          ),
        ),
      );
      expect(extent, 0);
      expect(pinned, isTrue);
      expect(find.byType(SliverAppBar), findsNothing);
    });

    testWidgets('no scope at all: no header, pinned false', (tester) async {
      bool? pinned;
      await tester.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (context) {
              pinned = MusicHeaderScope.pinnedOf(context);
              return const CustomScrollView(slivers: [MusicHeaderSliver()]);
            },
          ),
        ),
      );
      expect(pinned, isFalse);
    });

    testWidgets('extent dependants are rebuilt only when the extent / pinned / presence changes', (tester) async {
      var builds = 0;
      late StateSetter set;
      var header = const Text('a');
      var extent = 80.0;
      final dependant = Builder(
        builder: (context) {
          builds++;
          MusicHeaderScope.extentOf(context);
          return const SizedBox();
        },
      );
      await tester.pumpWidget(
        MaterialApp(
          home: StatefulBuilder(
            builder: (context, setState) {
              set = setState;
              return MusicHeaderScope(header: header, extent: extent, pinned: false, child: dependant);
            },
          ),
        ),
      );
      expect(builds, 1);
      set(() => header = const Text('b'));
      await tester.pump();
      expect(builds, 1, reason: 'header content changes do not rebuild extent dependants');
      set(() => extent = 90);
      await tester.pump();
      expect(builds, 2);
    });
  });
}
