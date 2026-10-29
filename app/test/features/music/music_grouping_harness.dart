import 'package:flutter_test/flutter_test.dart';
import 'package:oxwald_app/domain/library_repository.dart';
import 'package:oxwald_app/features/music/music_grouping_providers.dart';
import 'package:oxwald_app/features/music/music_providers.dart';
import 'package:oxwald_app/ui/widgets/widgets.dart';
import 'package:oxwald_core/oxwald_core.dart';

import '../../fakes/fakes.dart';
import 'music_harness.dart';

/// Folder tree: Music(1) → Jazz(3), Rock(2) → Iron(4).
const musicFolder = FolderNode(id: 1, path: '/storage/Music', name: 'Music', trackCount: 7);
const rockFolder = FolderNode(id: 2, path: '/storage/Music/Rock', name: 'Rock', trackCount: 5);
const jazzFolder = FolderNode(id: 3, path: '/storage/Music/Jazz', name: 'Jazz', trackCount: 2);
const ironFolder = FolderNode(id: 4, path: '/storage/Music/Rock/Iron', name: 'Iron', trackCount: 3);

Map<int?, List<FolderNode>> groupingFolders() => {
  null: [musicFolder],
  1: [jazzFolder, rockFolder],
  2: [ironFolder],
};

/// Library for the grouping views (4 artists, 4 albums, 7 tracks).
List<TrackListItem> groupingItems() => [
  TrackListItem(
    track: fakeTrack(
      101,
      title: 'Время стали',
      artist: 'Железный Сад',
      album: 'Ржавчина',
      folderId: 2,
      year: 2023,
      trackNo: 2,
      durationMs: 238000,
    ),
    plays: 5,
  ),
  TrackListItem(
    track: fakeTrack(
      102,
      title: 'Ржавые рельсы',
      artist: 'Железный Сад',
      album: 'Ржавчина',
      folderId: 2,
      year: 2023,
      trackNo: 1,
      durationMs: 271000,
    ),
    plays: 1,
  ),
  TrackListItem(
    track: fakeTrack(103, title: 'Голоса в тумане', artist: 'Серый Шёлк', album: 'Туман', folderId: 4),
    plays: 2,
  ),
  TrackListItem(
    track: fakeTrack(
      104,
      title: 'Выход есть',
      artist: 'Полночный Экспресс',
      album: 'Ночной рейс',
      folderId: 4,
      year: 2021,
    ),
    plays: 30,
  ),
  TrackListItem(
    track: fakeTrack(
      105,
      title: 'Сталь 2',
      artist: 'Железный Сад',
      album: 'Ржавчина',
      folderId: 4,
      year: 2023,
      trackNo: 1,
      discNo: 2,
      durationMs: 151000,
    ),
  ),
  TrackListItem(
    track: fakeTrack(106, title: 'Блюз', artist: 'Тихий Порт', album: 'Тихая вода', folderId: 3, year: 2022),
    plays: 4,
  ),
  TrackListItem(
    track: fakeTrack(107, title: 'Свинг', artist: 'Тихий Порт', album: 'Тихая вода', folderId: 3, year: 2022),
    plays: 4,
  ),
];

/// [MusicHarness] over [groupingItems] / [groupingFolders].
MusicHarness groupingHarness({List<TrackListItem>? items, Map<int?, List<FolderNode>>? folders}) =>
    MusicHarness(items: items ?? groupingItems())..repo.folders = folders ?? groupingFolders();

/// Pumps [h] and selects grouping chip [grouping].
Future<void> pumpGrouping(WidgetTester tester, MusicHarness h, MusicGrouping grouping, {double textScale = 1.0}) async {
  await h.pump(tester, textScale: textScale);
  h.container.read(musicGroupingProvider.notifier).select(grouping);
  await tester.pumpAndSettle();
}

/// Pumps [h] on the «Папки» chip in tree mode («Деревом»; the flat list is the default).
Future<void> pumpTree(WidgetTester tester, MusicHarness h, {double textScale = 1.0}) async {
  await h.pump(tester, textScale: textScale);
  h.container.read(musicFolderTreeProvider.notifier).set(true);
  h.container.read(musicGroupingProvider.notifier).select(MusicGrouping.folders);
  await tester.pumpAndSettle();
}

/// Flat «Папки» list of [groupingItems]: folders that directly hold music.
const flatFolders = [
  FolderNode(id: 2, path: '/storage/emulated/0/Music/Rock', name: 'Rock', trackCount: 2),
  FolderNode(id: 3, path: '/storage/emulated/0/Music/Jazz', name: 'Jazz', trackCount: 2),
  FolderNode(id: 4, path: '/storage/emulated/0/Music/Rock/Iron', name: 'Iron', trackCount: 3),
  FolderNode(id: 5, path: '/storage/emulated/0/Music/Blues', name: 'Blues', trackCount: 1),
];

/// Android back.
Future<void> pressBack(WidgetTester tester) async {
  await tester.binding.handlePopRoute();
  await tester.pumpAndSettle();
}

/// Opens the sort dropdown and picks [option].
Future<void> pickSort(WidgetTester tester, String option) async {
  await tester.tap(find.bySemanticsLabel('Сортировка').last);
  await tester.pumpAndSettle();
  await tester.tap(find.text(option).last);
  await tester.pumpAndSettle();
}

/// Top y of the widget showing [text].
double topOf(WidgetTester tester, String text) => tester.getTopLeft(find.text(text).first).dy;

/// Taps the header icon button labelled [label].
Future<void> tapIcon(WidgetTester tester, String label) async {
  await tester.tap(find.byWidgetPredicate((w) => w is AppIconButton && w.semanticLabel == label));
  await tester.pumpAndSettle();
}

/// Last `playTracks` call: (ids, startIndex, source).
(List<int>, int, PlaySource) lastPlay(FakePlaybackFacade playback) {
  final args = playback.lastOf('playTracks')!.args;
  return (List<int>.from(args['trackIds'] as List), args['startIndex'] as int, args['source'] as PlaySource);
}
