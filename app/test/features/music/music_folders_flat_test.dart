import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:oxwald_app/features/music/music_format.dart';
import 'package:oxwald_app/features/music/music_grouping_providers.dart';
import 'package:oxwald_app/features/music/music_providers.dart';
import 'package:oxwald_core/oxwald_core.dart';

import 'music_grouping_harness.dart';
import 'music_harness.dart';

/// Default «Папки»: a flat list of the folders that directly hold music.
Future<MusicHarness> _flat(WidgetTester tester, {double textScale = 1.0}) async {
  final h = groupingHarness()..repo.musicFolders = flatFolders;
  await pumpGrouping(tester, h, MusicGrouping.folders, textScale: textScale);
  return h;
}

void main() {
  testWidgets('default view is a flat list: name, parent path and own track count, sorted by name', (tester) async {
    final h = await _flat(tester);
    expect(h.container.read(musicFolderTreeProvider), isFalse);
    expect(h.repo.musicFolderQueries.last, isFalse);
    expect(h.repo.folderQueries, isEmpty, reason: 'the tree is not queried in flat mode');
    expect(find.text('Память'), findsNothing, reason: 'no breadcrumbs at the top level of the flat list');
    expect(find.text('4 папки'), findsOneWidget);
    expect(find.text('Music · 1 трек'), findsOneWidget); // Blues
    expect(find.text('Music/Rock · 3 трека'), findsOneWidget); // Iron
    expect(find.text('Music · 2 трека'), findsNWidgets(2)); // Jazz, Rock
    expect(find.text('Играть папку'), findsNothing);
    expect(topOf(tester, 'Blues'), lessThan(topOf(tester, 'Iron')));
    expect(topOf(tester, 'Iron'), lessThan(topOf(tester, 'Jazz')));
    expect(topOf(tester, 'Jazz'), lessThan(topOf(tester, 'Rock')));
    // The folders that only hold other folders («Music») are not listed.
    expect(find.text('Music'), findsNothing);
  });

  testWidgets('sort by count re-queries and reorders', (tester) async {
    final h = await _flat(tester);
    await pickSort(tester, 'По числу треков');
    expect(h.repo.musicFolderQueries.last, isTrue);
    expect(topOf(tester, 'Iron'), lessThan(topOf(tester, 'Jazz')));
    expect(topOf(tester, 'Rock'), lessThan(topOf(tester, 'Blues')));
    expect(h.container.read(musicFolderSortProvider), FolderSort.count);
  });

  testWidgets('tap opens the folder tracks with play / shuffle of exactly those tracks; back returns', (tester) async {
    final h = await _flat(tester);
    await tester.tap(find.text('Iron'));
    await tester.pumpAndSettle();
    expect(h.container.read(musicFolderPathProvider).map((f) => f.name), ['Iron']);
    expect(find.text('Память'), findsOneWidget);
    expect(find.text('ТРЕКИ В ПАПКЕ · 3'), findsOneWidget);
    expect(find.text('Голоса в тумане'), findsOneWidget);
    expect(find.text('Играть папку'), findsOneWidget);
    expect(find.text('Вперемешку'), findsOneWidget);
    expect(find.text('Rock'), findsNothing);

    await tester.tap(find.text('Играть папку'));
    await tester.pumpAndSettle();
    final (ids, start, source) = lastPlay(h.playback);
    expect(ids, [104, 103, 105]);
    expect(start, 0);
    expect(source, PlaySource.folder);
    expect(h.playback.lastOf('playTracks')!.args['label'], 'Iron');

    await tester.tap(find.text('Вперемешку'));
    await tester.pumpAndSettle();
    expect(h.playback.lastOf('setOrder')!.args['order'], QueueOrder.shuffle);
    expect(lastPlay(h.playback).$1, [104, 103, 105]);
    expect(lastPlay(h.playback).$3, PlaySource.shuffle);

    await tester.tap(find.text("Голоса в тумане"));
    await tester.pumpAndSettle();
    expect(lastPlay(h.playback).$2, 1);

    await pressBack(tester);
    expect(find.text('Blues'), findsOneWidget);
    expect(find.text('Играть папку'), findsNothing);
    expect(h.container.read(musicFolderPathProvider), isEmpty);

    // Breadcrumb «Память» goes back as well.
    await tester.tap(find.text('Jazz'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Память'));
    await tester.pumpAndSettle();
    expect(find.text('Blues'), findsOneWidget);
  });

  testWidgets('«Деревом» switches to the tree and back; the path is reset', (tester) async {
    final h = await _flat(tester);
    await tester.tap(find.bySemanticsLabel('Сортировка').last);
    await tester.pumpAndSettle();
    expect(find.text('Деревом'), findsOneWidget);
    expect(
      tester.widget<CheckedPopupMenuItem<FolderSort>>(find.byType(CheckedPopupMenuItem<FolderSort>)).checked,
      isFalse,
    );
    await tester.tap(find.text('Деревом'));
    await tester.pumpAndSettle();
    expect(h.container.read(musicFolderTreeProvider), isTrue);
    expect(find.text('Память'), findsOneWidget);
    expect(find.text('Music'), findsOneWidget);
    expect(find.text('7 треков'), findsOneWidget);
    expect(find.text('Blues'), findsNothing);

    // Inside the tree the menu is available where the list has several folders; unchecking returns to the flat list.
    await tester.tap(find.text('Music'));
    await tester.pumpAndSettle();
    expect(h.container.read(musicFolderPathProvider), isNotEmpty);
    await tester.tap(find.bySemanticsLabel('Сортировка').last);
    await tester.pumpAndSettle();
    expect(
      tester.widget<CheckedPopupMenuItem<FolderSort>>(find.byType(CheckedPopupMenuItem<FolderSort>)).checked,
      isTrue,
    );
    await tester.tap(find.text('Деревом'));
    await tester.pumpAndSettle();
    expect(h.container.read(musicFolderTreeProvider), isFalse);
    expect(h.container.read(musicFolderPathProvider), isEmpty);
    expect(find.text('Blues'), findsOneWidget);
    expect(find.text('Music/Rock · 3 трека'), findsOneWidget);
  });

  testWidgets('tree mode keeps «Играть папку» recursive', (tester) async {
    final h = groupingHarness();
    await pumpTree(tester, h);
    await tester.tap(find.text('Music'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Rock'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Играть папку'));
    await tester.pumpAndSettle();
    expect(lastPlay(h.playback).$1, [101, 102, 104, 103, 105]);
  });

  testWidgets('empty flat list shows a message', (tester) async {
    final empty = groupingHarness();
    await pumpGrouping(tester, empty, MusicGrouping.folders);
    expect(find.text('Здесь нет папок'), findsOneWidget);
  });

  testWidgets('load errors show a message', (tester) async {
    final failing = groupingHarness()..repo.watchError = StateError('db');
    await pumpGrouping(tester, failing, MusicGrouping.folders);
    expect(find.text('Не удалось загрузить библиотеку'), findsOneWidget);
  });

  testWidgets('2.0x text scale: no overflow in the flat list and inside a folder', (tester) async {
    await _flat(tester, textScale: 2.0);
    expect(tester.takeException(), isNull);
    await tester.tap(find.text('Iron'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(find.text('Играть папку'), findsOneWidget);
  });

  testWidgets('semantics: rows carry name, parent path and count; the menu is labelled', (tester) async {
    final handle = tester.ensureSemantics();
    await _flat(tester);
    expect(find.bySemanticsLabel('Iron · Music/Rock · 3 трека'), findsOneWidget);
    expect(find.bySemanticsLabel('Blues · Music · 1 трек'), findsOneWidget);
    expect(
      tester.getSemantics(find.bySemanticsLabel('Сортировка').last),
      isSemantics(label: 'Сортировка', value: 'По названию', isButton: true, hasTapAction: true),
    );
    handle.dispose();
  });

  test('musicFolderParentPath', () {
    expect(musicFolderParentPath('/storage/emulated/0/Music/Rock/Metal'), 'Music/Rock');
    expect(musicFolderParentPath('/storage/emulated/0/Music'), '');
    expect(musicFolderParentPath('/storage/ABCD-1234/Music/Rock'), 'Music');
    expect(musicFolderParentPath('/sdcard/Download/Rock/'), 'Download');
    expect(musicFolderParentPath('/storage/emulated/0/A/B/C/D/E'), '…/B/C/D');
    expect(musicFolderParentPath('/s/Music/Rock'), 's/Music');
    expect(musicFolderParentPath('/Music'), '');
    expect(musicFolderParentPath('music'), '');
    expect(musicFolderParentPath('/storage/emulated/0'), '');
  });
}
