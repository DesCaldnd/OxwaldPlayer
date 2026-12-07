import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:oxwald_app/domain/library_repository.dart';
import 'package:oxwald_app/features/music/music_albums_view.dart';
import 'package:oxwald_app/features/music/music_artists_view.dart';
import 'package:oxwald_app/features/music/music_grouping_providers.dart';
import 'package:oxwald_app/features/music/music_grouping_widgets.dart';
import 'package:oxwald_app/features/music/music_providers.dart';
import 'package:oxwald_app/l10n/l10n.dart';
import 'package:oxwald_app/ui/widgets/widgets.dart';
import 'package:oxwald_core/oxwald_core.dart';

import '../../fakes/fakes.dart';
import 'music_grouping_harness.dart';
import 'music_menu_test.dart' show openMenu;

void main() {
  group('artists', () {
    testWidgets('list with counts, sorted by name; sort by count and plays', (tester) async {
      final h = groupingHarness();
      await pumpGrouping(tester, h, MusicGrouping.artists);
      expect(find.text('4 исполнителя'), findsOneWidget);
      expect(find.text('1 альбом · 3 трека'), findsOneWidget); // Железный Сад
      expect(find.text('1 альбом · 2 трека'), findsOneWidget); // Тихий Порт
      expect(topOf(tester, 'Железный Сад'), lessThan(topOf(tester, 'Тихий Порт')));
      expect(find.text('По названию'), findsOneWidget);

      await pickSort(tester, 'По числу треков');
      expect(h.repo.artistSorts.last, ArtistSort.trackCount);
      expect(topOf(tester, 'Тихий Порт'), lessThan(topOf(tester, 'Полночный Экспресс')));

      await pickSort(tester, 'По прослушиваниям');
      expect(h.repo.artistSorts.last, ArtistSort.plays);
      expect(topOf(tester, 'Полночный Экспресс'), lessThan(topOf(tester, 'Железный Сад')));
    });

    testWidgets('grid toggle shows round cards', (tester) async {
      final h = groupingHarness();
      await pumpGrouping(tester, h, MusicGrouping.artists);
      expect(find.byIcon(Icons.chevron_right), findsWidgets);
      await tapIcon(tester, 'Вид: сетка или список');
      expect(h.container.read(musicArtistLayoutProvider), MusicLayout.grid);
      expect(find.byIcon(Icons.chevron_right), findsNothing);
      expect(find.text('Железный Сад'), findsOneWidget);
      await tester.tap(find.text('Тихий Порт'));
      await tester.pumpAndSettle();
      expect(h.container.read(musicPageStackProvider), [const MusicArtistRoute('Тихий Порт')]);
    });

    testWidgets('artist page: header, albums, tracks, play / shuffle, back', (tester) async {
      final h = groupingHarness();
      await pumpGrouping(tester, h, MusicGrouping.artists);
      await tester.tap(find.text('Железный Сад'));
      await tester.pumpAndSettle();
      expect(find.byType(MusicArtistPage), findsOneWidget);
      expect(find.text('Железный Сад'), findsOneWidget); // header title
      expect(find.text('1 альбом · 3 трека'), findsOneWidget); // header subtitle
      expect(find.text('АЛЬБОМЫ'), findsOneWidget);
      expect(find.text('Ржавчина'), findsOneWidget);
      expect(find.text('2023'), findsOneWidget); // card subtitle without artist
      expect(find.text('ТРЕКИ · 3'), findsOneWidget);
      expect(find.text('Время стали'), findsOneWidget);
      expect(find.text('Сталь 2'), findsOneWidget);
      // Chips and search are replaced by the pushed header.
      expect(find.text('Исполнители'), findsNothing);

      await tester.tap(find.text('Играть'));
      await tester.pumpAndSettle();
      var (ids, start, source) = lastPlay(h.playback);
      expect(ids, [101, 102, 105]);
      expect(start, 0);
      expect(source, PlaySource.artist);

      await tester.tap(find.text('Сталь 2'));
      await tester.pumpAndSettle();
      (ids, start, source) = lastPlay(h.playback);
      expect(start, 2);

      await tester.tap(find.text('Перемешать'));
      await tester.pumpAndSettle();
      expect(lastPlay(h.playback).$3, PlaySource.shuffle);

      // Album card → album page; back pops one level at a time.
      await tester.tap(find.text('Ржавчина'));
      await tester.pumpAndSettle();
      expect(find.byType(MusicAlbumPage), findsOneWidget);
      await pressBack(tester);
      expect(find.byType(MusicArtistPage), findsOneWidget);
      await tapIcon(tester, 'Назад');
      expect(find.byType(MusicArtistPage), findsNothing);
      expect(find.text('4 исполнителя'), findsOneWidget);
    });

    testWidgets('multiselect inside the artist page', (tester) async {
      final h = groupingHarness();
      await pumpGrouping(tester, h, MusicGrouping.artists);
      await tester.tap(find.text('Железный Сад'));
      await tester.pumpAndSettle();
      await tester.longPress(find.text('Сталь 2'));
      await tester.pumpAndSettle();
      expect(find.text('Выбрано: 1'), findsOneWidget);
      await tester.tap(find.text('Все'));
      await tester.pumpAndSettle();
      expect(find.text('Выбрано: 3'), findsOneWidget);
      await tester.tap(find.bySemanticsLabel('Далее'));
      await tester.pumpAndSettle();
      expect(h.playback.lastOf('playNext')!.args['trackIds'], [101, 102, 105]);
      expect(find.byType(MusicArtistPage), findsOneWidget);

      await tester.longPress(find.text('Сталь 2'));
      await tester.pumpAndSettle();
      await pressBack(tester); // clears selection, stays on the page
      expect(find.byType(MusicArtistPage), findsOneWidget);
      expect(h.container.read(musicSelectionProvider), isEmpty);
    });

    testWidgets('empty and error states', (tester) async {
      final h = groupingHarness(items: const []);
      await pumpGrouping(tester, h, MusicGrouping.artists);
      expect(find.text('Здесь пока нет треков'), findsOneWidget);
    });

    testWidgets('error state', (tester) async {
      final h = groupingHarness()..repo.watchError = StateError('db');
      await pumpGrouping(tester, h, MusicGrouping.artists);
      expect(find.text('Не удалось загрузить библиотеку'), findsOneWidget);
    });

    testWidgets('artist page of an unknown artist and with errors', (tester) async {
      final h = groupingHarness();
      await pumpGrouping(tester, h, MusicGrouping.artists);
      h.container.read(musicPageStackProvider.notifier).openArtist('');
      await tester.pumpAndSettle();
      expect(find.text('Неизвестный исполнитель'), findsOneWidget);
      expect(find.text('ТРЕКИ · 0'), findsOneWidget);
      expect(find.text('Здесь пока нет треков'), findsOneWidget);
      await tester.tap(find.text('Играть'));
      await tester.pumpAndSettle();
      expect(h.playback.callsOf('playTracks'), isEmpty);

      h.repo.watchError = StateError('db');
      h.container.read(musicPageStackProvider.notifier).openArtist('X');
      await tester.pumpAndSettle();
      expect(find.text('Не удалось загрузить библиотеку'), findsOneWidget);
    });
  });

  group('albums', () {
    testWidgets('2-column grid, default by year; sort by title / artist', (tester) async {
      final h = groupingHarness();
      await pumpGrouping(tester, h, MusicGrouping.albums);
      expect(find.text('4 альбома'), findsOneWidget);
      expect(find.text('По году'), findsOneWidget);
      expect(h.repo.albumQueries.last, (AlbumSort.year, null));
      expect(find.text('Железный Сад · 2023'), findsOneWidget);
      expect(find.text('Серый Шёлк'), findsOneWidget); // no year
      // Year sort: Ржавчина (2023) | Тихая вода (2022) on row 1.
      final first = tester.getTopLeft(find.text('Ржавчина'));
      final second = tester.getTopLeft(find.text('Тихая вода'));
      expect(first.dy, second.dy);
      expect(first.dx, lessThan(second.dx));
      expect(topOf(tester, 'Ночной рейс'), greaterThan(first.dy));
      final cover = tester.getSize(find.byType(CoverArt).first);
      expect(cover.width, cover.height);
      expect(cover.width, (390 - 40 - 16) / 2);

      await pickSort(tester, 'По названию');
      expect(h.repo.albumQueries.last, (AlbumSort.title, null));
      expect(topOf(tester, 'Ночной рейс'), lessThan(topOf(tester, 'Туман')));

      await pickSort(tester, 'По исполнителю');
      expect(h.repo.albumQueries.last, (AlbumSort.artist, null));
    });

    testWidgets('cover gradient is seeded by coverSeedTrackId', (tester) async {
      final h = groupingHarness();
      await pumpGrouping(tester, h, MusicGrouping.albums);
      final card = find.ancestor(of: find.text('Ржавчина'), matching: find.byType(MusicAlbumCard));
      final art = tester.widget<CoverArt>(find.descendant(of: card, matching: find.byType(CoverArt)));
      expect(art.seed, '101');
      expect(musicAlbumSeed(const AlbumSummary(title: 'A', artist: 'B', trackCount: 1)), 'A|B');
    });

    testWidgets('list toggle shows rows', (tester) async {
      final h = groupingHarness();
      await pumpGrouping(tester, h, MusicGrouping.albums);
      await tapIcon(tester, 'Вид: сетка или список');
      expect(h.container.read(musicAlbumLayoutProvider), MusicLayout.list);
      expect(find.byType(MusicAlbumCard), findsNothing);
      expect(find.byIcon(Icons.chevron_right), findsNWidgets(4));
      await tester.tap(find.text('Тихая вода'));
      await tester.pumpAndSettle();
      expect(find.byType(MusicAlbumPage), findsOneWidget);
    });

    testWidgets('album page: header, disc/track order, play, shuffle', (tester) async {
      final h = groupingHarness();
      await pumpGrouping(tester, h, MusicGrouping.albums);
      await tester.tap(find.text('Ржавчина'));
      await tester.pumpAndSettle();
      expect(find.text('Ржавчина'), findsNWidgets(2)); // app bar + header
      expect(find.text('Железный Сад · 2023'), findsOneWidget);
      expect(find.text('3 трека · 11 мин'), findsOneWidget);
      // disc 1 #1, disc 1 #2, disc 2 #1
      expect(topOf(tester, 'Ржавые рельсы'), lessThan(topOf(tester, 'Время стали')));
      expect(topOf(tester, 'Время стали'), lessThan(topOf(tester, 'Сталь 2')));
      expect(find.text('1-1 · 4:31'), findsOneWidget);
      expect(find.text('2-1 · 2:31'), findsOneWidget);

      await tester.tap(find.text('Играть'));
      await tester.pumpAndSettle();
      final (ids, start, source) = lastPlay(h.playback);
      expect(ids, [102, 101, 105]);
      expect(start, 0);
      expect(source, PlaySource.album);
      expect(h.playback.lastOf('playTracks')!.args['label'], 'Ржавчина');

      await tester.tap(find.text('Время стали'));
      await tester.pumpAndSettle();
      expect(lastPlay(h.playback).$2, 1);

      await tester.tap(find.text('Перемешать'));
      await tester.pumpAndSettle();
      expect(lastPlay(h.playback).$3, PlaySource.shuffle);

      await pressBack(tester);
      expect(find.text('4 альбома'), findsOneWidget);
    });

    testWidgets('multiselect inside the album page', (tester) async {
      final h = groupingHarness();
      await pumpGrouping(tester, h, MusicGrouping.albums);
      await tester.tap(find.text('Ржавчина'));
      await tester.pumpAndSettle();
      await tester.longPress(find.text('Сталь 2'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Ржавые рельсы'));
      await tester.pumpAndSettle();
      expect(find.text('Выбрано: 2'), findsOneWidget);
      await tester.tap(find.bySemanticsLabel('В конец'));
      await tester.pumpAndSettle();
      expect(h.playback.lastOf('addToEnd')!.args['trackIds'], [102, 105]); // album order
      await tester.longPress(find.text('Сталь 2'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Все'));
      await tester.pumpAndSettle();
      expect(find.text('Выбрано: 3'), findsOneWidget);
      await tester.tap(find.bySemanticsLabel('Скрыть'));
      await tester.pumpAndSettle();
      expect(h.repo.hiddenCalls.last.$1, [102, 101, 105]);
      expect(h.repo.hiddenCalls.last.$2, isTrue);
    });

    testWidgets('album without year / tag and track numbers; empty album', (tester) async {
      final h = groupingHarness(
        items: [
          TrackListItem(
            track: fakeTrack(1, title: 'Б', artist: 'X', album: '', durationMs: 3600000),
          ),
          TrackListItem(
            track: fakeTrack(2, title: 'А', artist: 'X', album: '', durationMs: 60000),
          ),
        ],
      );
      await pumpGrouping(tester, h, MusicGrouping.albums);
      expect(find.text('Без альбома'), findsOneWidget);
      await tester.tap(find.text('Без альбома'));
      await tester.pumpAndSettle();
      expect(find.text('X'), findsNWidgets(2)); // header subtitle + artist line
      expect(find.text('2 трека · 1 ч 1 мин'), findsOneWidget);
      expect(topOf(tester, 'А'), lessThan(topOf(tester, 'Б')));
      expect(find.text('1:00'), findsOneWidget);

      h.container.read(musicPageStackProvider.notifier).openAlbum('Nope', 'X');
      await tester.pumpAndSettle();
      expect(find.text('0 треков · 0 мин'), findsOneWidget);
      expect(find.text('Здесь пока нет треков'), findsOneWidget);
    });

    testWidgets('empty grid', (tester) async {
      final h = groupingHarness(items: const []);
      await pumpGrouping(tester, h, MusicGrouping.albums);
      expect(find.text('Здесь пока нет треков'), findsOneWidget);
    });

    testWidgets('error state on grid and album page', (tester) async {
      final h = groupingHarness()..repo.watchError = StateError('db');
      await pumpGrouping(tester, h, MusicGrouping.albums);
      expect(find.text('Не удалось загрузить библиотеку'), findsOneWidget);
      h.container.read(musicPageStackProvider.notifier).openAlbum('A', 'B');
      await tester.pumpAndSettle();
      expect(find.text('Не удалось загрузить библиотеку'), findsOneWidget);
    });
  });

  group('track menu navigation', () {
    testWidgets('Перейти к исполнителю / альбому open pages and notify callbacks', (tester) async {
      final h = groupingHarness();
      await h.pump(tester);
      await openMenu(tester, 'Сталь 2');
      await tester.tap(find.text('Перейти к исполнителю'));
      await tester.pumpAndSettle();
      expect(find.byType(MusicArtistPage), findsOneWidget);
      expect(h.openedArtists, ['Железный Сад']);

      await openMenu(tester, 'Сталь 2');
      await tester.tap(find.text('Перейти к альбому'));
      await tester.pumpAndSettle();
      expect(find.byType(MusicAlbumPage), findsOneWidget);
      expect(h.openedAlbums, [('Ржавчина', 'Железный Сад')]);

      // Same page again is a no-op.
      await openMenu(tester, 'Сталь 2');
      await tester.tap(find.text('Перейти к альбому'));
      await tester.pumpAndSettle();
      expect(h.container.read(musicPageStackProvider), hasLength(2));

      await pressBack(tester);
      await pressBack(tester);
      expect(find.text('Все'), findsOneWidget); // chips back: all-tracks root
      expect(h.container.read(musicPageStackProvider), isEmpty);
    });
  });

  group('large font & semantics', () {
    for (final grouping in [MusicGrouping.artists, MusicGrouping.albums]) {
      testWidgets('${grouping.name}: no overflow at 2.0x (grid and list)', (tester) async {
        final h = groupingHarness();
        await pumpGrouping(tester, h, grouping, textScale: 2.0);
        expect(tester.takeException(), isNull);
        await tapIcon(tester, 'Вид: сетка или список');
        expect(tester.takeException(), isNull);
      });
    }

    testWidgets('artist and album pages: no overflow at 2.0x', (tester) async {
      final h = groupingHarness();
      await pumpGrouping(tester, h, MusicGrouping.albums, textScale: 2.0);
      h.container.read(musicPageStackProvider.notifier).openArtist('Железный Сад');
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      h.container.read(musicPageStackProvider.notifier).openAlbum('Ржавчина', 'Железный Сад');
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    });

    testWidgets('cards, rows and buttons are labelled', (tester) async {
      final handle = tester.ensureSemantics();
      final h = groupingHarness();
      await pumpGrouping(tester, h, MusicGrouping.albums);
      expect(find.bySemanticsLabel('Ржавчина · Железный Сад · 2023'), findsOneWidget);
      expect(find.bySemanticsLabel('Вид: сетка или список'), findsOneWidget);
      await tester.ensureVisible(find.text('Исполнители'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Исполнители'));
      await tester.pumpAndSettle();
      expect(find.bySemanticsLabel('Железный Сад · 1 альбом · 3 трека'), findsOneWidget);
      await tapIcon(tester, 'Вид: сетка или список');
      expect(find.bySemanticsLabel('Железный Сад · 1 альбом · 3 трека'), findsOneWidget);
      await tester.tap(find.text('Железный Сад'));
      await tester.pumpAndSettle();
      expect(find.bySemanticsLabel('Назад'), findsOneWidget);
      expect(tester.getSemantics(find.text('Железный Сад').first), isSemantics(isHeader: true));
      expect(
        tester.getSemantics(find.ancestor(of: find.text('Играть'), matching: find.byType(Semantics)).first),
        isSemantics(isButton: true, isEnabled: true, hasTapAction: true),
      );
      handle.dispose();
    });
  });

  group('units', () {
    test('routes compare by value', () {
      expect(const MusicArtistRoute('a'), const MusicArtistRoute('a'));
      expect(const MusicArtistRoute('a').hashCode, const MusicArtistRoute('a').hashCode);
      expect(const MusicAlbumRoute('x', 'a'), isNot(const MusicAlbumRoute('x', 'b')));
      expect(const MusicAlbumRoute('x', 'a').hashCode, const MusicAlbumRoute('x', 'a').hashCode);
    });

    test('folder path / page stack notifiers', () {
      final repo = FakeLibraryRepository(
        folders: {
          1: [musicFolder],
          2: [rockFolder],
        },
      );
      final c = ProviderContainer(overrides: fakeOverrides(repo));
      addTearDown(c.dispose);
      final path = c.read(musicFolderPathProvider.notifier);
      expect(path.pop(), isFalse);
      path.open(musicFolder);
      path.open(rockFolder);
      path.popTo(5);
      expect(c.read(musicFolderPathProvider), hasLength(2));
      path.popTo(-1);
      expect(c.read(musicFolderPathProvider), isEmpty);
      expect(c.read(musicPageStackProvider.notifier).pop(), isFalse);
    });

    test('folderTrackIds survives folder cycles', () async {
      // Folder 1 contains 2 and 2 contains 1.
      final repo = FakeLibraryRepository(
        items: [
          TrackListItem(track: fakeTrack(1, folderId: 1)),
          TrackListItem(track: fakeTrack(2, folderId: 2)),
        ],
        folders: {
          1: [rockFolder],
          2: [musicFolder],
        },
      );
      final c = ProviderContainer(overrides: fakeOverrides(repo));
      addTearDown(c.dispose);
      expect(await c.read(musicGroupingActionsProvider).folderTrackIds(1), [1, 2]);
      await c.read(musicGroupingActionsProvider).play(const [], 0, PlaySource.folder);
    });
    test('sortByDiscAndTrack orders by disc, track, title, id', () {
      TrackListItem item(int id, {int? disc, int? no, String title = 't'}) => TrackListItem(
        track: fakeTrack(id, title: title, discNo: disc, trackNo: no),
      );
      final sorted = sortByDiscAndTrack([
        item(1, disc: 2, no: 1),
        item(2, no: 3),
        item(3),
        item(4, disc: 1, no: 1),
        item(5, title: 'a'),
        item(6, no: 3),
      ]);
      expect([for (final i in sorted) i.track.id], [4, 2, 6, 5, 3, 1]);
    });

    testWidgets('musicTotalDuration formats h / m', (tester) async {
      final h = groupingHarness();
      await h.pump(tester);
      final loc = tester.element(find.byType(Scaffold).first).l10n;
      expect(musicTotalDuration(loc, 7200000), '2 ч');
      expect(musicTotalDuration(loc, 1800000), '30 мин');
      expect(musicTotalDuration(loc, 5400000), '1 ч 30 мин');
    });
  });
}
