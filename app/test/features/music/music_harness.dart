import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:oxwald_app/domain/providers.dart';
import 'package:oxwald_app/features/music/music_providers.dart';
import 'package:oxwald_app/features/music/music_screen.dart';
import 'package:oxwald_app/l10n/l10n.dart';
import 'package:oxwald_app/ui/theme/app_theme.dart';
import 'package:oxwald_core/oxwald_core.dart';

import '../../fakes/fakes.dart';

/// The design-00 demo library.
List<TrackListItem> demoItems() => [
  TrackListItem(
    track: fakeTrack(1, title: 'Вечерний трамвай', artist: 'Кольцевая', durationMs: 221000),
    plays: 3,
  ),
  TrackListItem(
    track: fakeTrack(2, title: 'Ветер с залива', artist: 'Тихий Порт', durationMs: 252000),
    plays: 1,
  ),
  TrackListItem(
    track: fakeTrack(3, title: 'Вниз по течению', artist: 'Мартовские', durationMs: 303000),
    plays: 2,
  ),
  TrackListItem(
    track: fakeTrack(4, title: 'Время стали', artist: 'Железный Сад', durationMs: 238000),
    plays: 5,
    rating: Rating.like,
  ),
  TrackListItem(
    track: fakeTrack(5, title: 'Выход есть', artist: 'Полночный Экспресс', durationMs: 200000),
    plays: 4,
  ),
  TrackListItem(
    track: fakeTrack(6, title: 'Высота', artist: 'Северный Свет', durationMs: 287000),
    plays: 9,
  ),
  TrackListItem(
    track: fakeTrack(7, title: 'Вьюга', artist: 'Дальний Берег', durationMs: 375000),
  ),
  TrackListItem(
    track: fakeTrack(8, title: 'Пепел над городом', artist: 'Северный Свет', durationMs: 240000),
    plays: 2,
  ),
  TrackListItem(
    track: fakeTrack(9, title: 'Alpha', artist: 'Zed', album: 'First', durationMs: 180000),
    plays: 1,
  ),
  TrackListItem(
    track: fakeTrack(10, title: '1999', artist: 'Prince', album: '1999', durationMs: 370000),
    plays: 1,
  ),
];

/// Test rig: fakes + container + pumped [MusicScreen].
class MusicHarness {
  MusicHarness({List<TrackListItem>? items, LibraryCounts? counts, PlaybackSnapshot? snapshot})
    : repo = FakeLibraryRepository(items: items ?? demoItems(), countsOverride: counts),
      playback = FakePlaybackFacade(initial: snapshot ?? const PlaybackSnapshot());

  final FakeLibraryRepository repo;
  final FakePlaybackFacade playback;
  late final ProviderContainer container;

  final addToPlaylist = <List<int>>[];
  final editTags = <List<int>>[];
  final openedArtists = <String>[];
  final openedAlbums = <(String, String)>[];
  var analysisTaps = 0;

  Future<void> pump(
    WidgetTester tester, {
    double textScale = 1.0,
    Size size = const Size(390, 844),
    Locale locale = const Locale('ru'),
    MusicGrouping? initialGrouping = MusicGrouping.all,
    List<Override> extraOverrides = const [],
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    container = ProviderContainer(
      overrides: [
        ...fakeOverrides(repo, playback),
        musicRandomProvider.overrideWithValue(Random(1)),
        ...extraOverrides,
      ],
    );
    if (initialGrouping != null) {
      container.read(musicGroupingProvider.notifier).select(initialGrouping);
    }
    addTearDown(container.dispose);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(
          theme: buildDarkTheme(),
          locale: locale,
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(textScale)),
            child: child!,
          ),
          home: MusicScreen(
            callbacks: MusicCallbacks(
              onAddToPlaylist: addToPlaylist.add,
              onEditTags: editTags.add,
              onOpenArtist: openedArtists.add,
              onOpenAlbum: (album, artist) => openedAlbums.add((album, artist)),
              onOpenAnalysis: () => analysisTaps++,
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }
}

/// Finds the row of the track titled [title].
Finder trackRow(String title) => find.ancestor(of: find.text(title), matching: find.byType(InkWell)).first;
