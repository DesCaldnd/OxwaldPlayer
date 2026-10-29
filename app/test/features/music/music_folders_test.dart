import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:oxwald_app/features/music/music_grouping_providers.dart';
import 'package:oxwald_app/features/music/music_providers.dart';
import 'package:oxwald_core/oxwald_core.dart';

import 'music_grouping_harness.dart';

void main() {
  testWidgets('root shows storage breadcrumb and root folders with total counters', (tester) async {
    final h = groupingHarness();
    await pumpGrouping(tester, h, MusicGrouping.folders);
    expect(find.text('Память'), findsOneWidget);
    expect(find.text('Music'), findsOneWidget);
    expect(find.text('7 треков'), findsOneWidget);
    expect(find.text('Играть папку'), findsNothing);
    expect(find.textContaining('ТРЕКИ В ПАПКЕ'), findsNothing);
  });

  testWidgets('drill-down, breadcrumbs and back navigate inside the tab', (tester) async {
    final h = groupingHarness();
    await pumpGrouping(tester, h, MusicGrouping.folders);
    await tester.tap(find.text('Music'));
    await tester.pumpAndSettle();
    expect(find.text('Rock'), findsOneWidget);
    expect(find.text('Jazz'), findsOneWidget);
    expect(find.text('5 треков'), findsOneWidget);
    expect(find.text('2 трека'), findsOneWidget);
    expect(find.text('2 папки'), findsOneWidget);
    expect(find.text('Играть папку'), findsOneWidget);
    expect(find.text('Вперемешку'), findsOneWidget);

    await tester.tap(find.text('Rock'));
    await tester.pumpAndSettle();
    // Subfolders first, then the folder's own tracks.
    expect(find.text('Iron'), findsOneWidget);
    expect(find.text('ТРЕКИ В ПАПКЕ · 2'), findsOneWidget);
    expect(topOf(tester, 'Iron'), lessThan(topOf(tester, 'ТРЕКИ В ПАПКЕ · 2')));
    expect(topOf(tester, 'ТРЕКИ В ПАПКЕ · 2'), lessThan(topOf(tester, 'Время стали')));
    expect(find.text('Ржавые рельсы'), findsOneWidget);
    expect(find.text('Голоса в тумане'), findsNothing); // in Iron, not here
    expect(h.container.read(musicFolderPathProvider).map((f) => f.name), ['Music', 'Rock']);

    await pressBack(tester);
    expect(find.text('Jazz'), findsOneWidget);
    expect(find.text('Время стали'), findsNothing);

    await tester.tap(find.text('Rock'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Iron'));
    await tester.pumpAndSettle();
    expect(find.text('Голоса в тумане'), findsOneWidget);
    // Breadcrumb jump back to the roots.
    await tester.tap(find.text('Память'));
    await tester.pumpAndSettle();
    expect(find.text('Music'), findsOneWidget);
    expect(find.text('Rock'), findsNothing);
    expect(h.container.read(musicFolderPathProvider), isEmpty);
  });

  testWidgets('folder path survives chip switches', (tester) async {
    final h = groupingHarness();
    await pumpGrouping(tester, h, MusicGrouping.folders);
    await tester.tap(find.text('Music'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Альбомы'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Папки'));
    await tester.pumpAndSettle();
    expect(find.text('Rock'), findsOneWidget);
  });

  testWidgets('Играть папку plays every track recursively; Вперемешку shuffles them', (tester) async {
    final h = groupingHarness();
    await pumpGrouping(tester, h, MusicGrouping.folders);
    await tester.tap(find.text('Music'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Rock'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Играть папку'));
    await tester.pumpAndSettle();
    final (ids, start, source) = lastPlay(h.playback);
    expect(ids, [101, 102, 104, 103, 105]);
    expect(start, 0);
    expect(source, PlaySource.folder);
    expect(h.playback.lastOf('playTracks')!.args['label'], 'Rock');

    await tester.tap(find.text('Вперемешку'));
    await tester.pumpAndSettle();
    expect(h.playback.lastOf('setOrder')!.args['order'], QueueOrder.shuffle);
    final (shuffled, _, shuffleSource) = lastPlay(h.playback);
    expect(shuffled, [101, 102, 104, 103, 105]);
    expect(shuffleSource, PlaySource.shuffle);

    // From the parent: Jazz first (name order), then Rock subtree.
    await pressBack(tester);
    await tester.tap(find.text('Играть папку'));
    await tester.pumpAndSettle();
    expect(lastPlay(h.playback).$1, [106, 107, 101, 102, 104, 103, 105]);
  });

  testWidgets('tapping a folder track plays the folder list from that index', (tester) async {
    final h = groupingHarness();
    await pumpGrouping(tester, h, MusicGrouping.folders);
    await tester.tap(find.text('Music'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Rock'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Ржавые рельсы'));
    await tester.pumpAndSettle();
    final (ids, start, source) = lastPlay(h.playback);
    expect(ids, [101, 102]);
    expect(start, 1);
    expect(source, PlaySource.folder);
  });

  testWidgets('sort by count re-queries folders', (tester) async {
    final h = groupingHarness();
    await pumpGrouping(tester, h, MusicGrouping.folders);
    await tester.tap(find.text('Music'));
    await tester.pumpAndSettle();
    expect(find.text('По названию'), findsOneWidget);
    expect(topOf(tester, 'Jazz'), lessThan(topOf(tester, 'Rock')));
    await pickSort(tester, 'По числу треков');
    expect(h.repo.folderQueries.last, (1, true));
    expect(topOf(tester, 'Rock'), lessThan(topOf(tester, 'Jazz')));
    expect(h.container.read(musicFolderSortProvider), FolderSort.count);
  });

  testWidgets('multiselect inside a folder: select all, play, back clears first', (tester) async {
    final h = groupingHarness();
    await pumpGrouping(tester, h, MusicGrouping.folders);
    await tester.tap(find.text('Music'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Rock'));
    await tester.pumpAndSettle();
    await tester.longPress(find.text('Ржавые рельсы'));
    await tester.pumpAndSettle();
    expect(find.text('Выбрано: 1'), findsOneWidget);
    await tester.tap(find.text('Время стали'));
    await tester.pumpAndSettle();
    expect(find.text('Выбрано: 2'), findsOneWidget);
    await tester.tap(find.text('Время стали'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Все'));
    await tester.pumpAndSettle();
    expect(find.text('Выбрано: 2'), findsOneWidget);

    await pressBack(tester);
    expect(find.text('Выбрано: 2'), findsNothing);
    expect(find.text('Ржавые рельсы'), findsOneWidget); // still in Rock

    await tester.longPress(find.text('Ржавые рельсы'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Время стали'));
    await tester.pumpAndSettle();
    await tester.tap(find.bySemanticsLabel('Играть').last);
    await tester.pumpAndSettle();
    expect(lastPlay(h.playback).$1, [101, 102]); // list order
    expect(h.container.read(musicSelectionProvider), isEmpty);

    // Opening a folder ends selection.
    await tester.longPress(find.text('Ржавые рельсы'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Iron'));
    await tester.pumpAndSettle();
    expect(h.container.read(musicSelectionProvider), isEmpty);
  });

  testWidgets('empty roots show a message', (tester) async {
    final h = groupingHarness(folders: const {});
    await pumpGrouping(tester, h, MusicGrouping.folders);
    expect(find.text('Здесь нет папок'), findsOneWidget);
  });

  testWidgets('load errors show a message', (tester) async {
    final e = groupingHarness()..repo.watchError = StateError('db');
    await pumpGrouping(tester, e, MusicGrouping.folders);
    expect(find.text('Не удалось загрузить библиотеку'), findsOneWidget);
  });

  testWidgets('no overflow at 2.0x text scale', (tester) async {
    final h = groupingHarness();
    await pumpGrouping(tester, h, MusicGrouping.folders, textScale: 2.0);
    await tester.tap(find.text('Music'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Rock'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(find.text('Играть папку'), findsOneWidget);
  });

  testWidgets('semantics: folder rows, breadcrumbs and sort are labelled', (tester) async {
    final handle = tester.ensureSemantics();
    final h = groupingHarness();
    await pumpGrouping(tester, h, MusicGrouping.folders);
    await tester.tap(find.text('Music'));
    await tester.pumpAndSettle();
    expect(find.bySemanticsLabel('Rock · 5 треков'), findsOneWidget);
    expect(find.bySemanticsLabel('Путь к папке'), findsOneWidget);
    expect(
      tester.getSemantics(find.bySemanticsLabel('Сортировка').last),
      containsSemantics(label: 'Сортировка', value: 'По названию', isButton: true, hasTapAction: true),
    );
    expect(
      tester.getSemantics(find.text('Память')),
      containsSemantics(label: 'Память', isButton: true, hasTapAction: true),
    );
    handle.dispose();
  });
}
