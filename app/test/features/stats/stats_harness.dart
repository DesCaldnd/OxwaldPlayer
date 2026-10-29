import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:oxwald_app/domain/providers.dart';
import 'package:oxwald_app/domain/stats.dart';
import 'package:oxwald_app/features/stats/stats_providers.dart';
import 'package:oxwald_core/oxwald_core.dart';

import '../../fakes/fakes.dart';
import '../../helpers.dart';

const int hourMs = 3600000;
const int dayMs = 86400000;

/// 29 Oct 2026 12:00 UTC.
final DateTime statsNow = DateTime.utc(2026, 10, 29, 12);

int utc(int y, int m, [int d = 1]) => DateTime.utc(y, m, d).millisecondsSinceEpoch;

/// Daily buckets of October 2026 up to the 29th (minutes vary).
List<ChartBucket> octoberChart() => [
  for (var d = 1; d <= 29; d++)
    ChartBucket(startMs: utc(2026, 10, d), endMs: utc(2026, 10, d + 1), listenedMs: ((d * 37) % 90 + 5) * 60000),
];

final List<Track> statsTracks = [
  fakeTrack(1, title: 'Голоса в тумане', artist: 'Серый Шёлк', album: 'Дым и шёлк'),
  fakeTrack(2, title: 'Северный ветер', artist: 'Северный Свет', album: 'Полярность'),
  fakeTrack(3, title: 'Тихая гавань', artist: 'Тихий Порт', album: ''),
  for (var i = 10; i < 35; i++) fakeTrack(i, title: 'Новый $i', artist: 'Аноним'),
];

/// A populated month.
UserStats sampleStats({StatsPeriod period = StatsPeriod.month, int shift = 0}) {
  final cells = List<int>.filled(7 * 24, 0);
  cells[4 * 24 + 21] = 5 * hourMs; // Friday 21:00
  cells[0 * 24 + 8] = hourMs;
  return fakeUserStats(
    period: period,
    range: PeriodRange(utc(2026, 10 + shift), utc(2026, 11 + shift)),
    totalListenedMs: 41 * hourMs + 20 * 60000,
    listens: 712,
    quickSkips: 9,
    uniqueTracks: 230,
    chart: octoberChart(),
    topTracks: [
      RankedEntry(key: statsTracks[0], listens: 20, listenedMs: 2 * hourMs),
      RankedEntry(key: statsTracks[1], listens: 10, listenedMs: hourMs),
    ],
    topArtists: const [
      RankedEntry(key: 'Северный Свет', listens: 50, listenedMs: 6 * hourMs, trackCount: 5),
      RankedEntry(key: 'Железный Сад', listens: 30, listenedMs: 4 * hourMs),
      RankedEntry(key: '', listens: 3, listenedMs: 30 * 60000),
    ],
    topAlbums: const [
      RankedEntry(key: AlbumKey('Серый Шёлк', 'Дым и шёлк'), listens: 9, listenedMs: hourMs),
      RankedEntry(key: AlbumKey('', 'Сборник'), listens: 2, listenedMs: 60000),
      RankedEntry(key: AlbumKey('X', ''), listens: 1, listenedMs: 60000),
    ],
    topFolders: const [RankedEntry(key: '/storage/Music/Rock/', listens: 9, listenedMs: hourMs)],
    moodMap: const [
      MoodPoint(trackId: 1, mood: MoodCoordinates(-0.6, 0.5), listenedMs: 3 * hourMs),
      MoodPoint(trackId: 2, mood: MoodCoordinates(0.4, 0.6), listenedMs: hourMs),
      MoodPoint(trackId: 3, mood: MoodCoordinates(-0.3, -0.4), listenedMs: hourMs),
      MoodPoint(trackId: 4, mood: MoodCoordinates(0.5, -0.5), listenedMs: 0),
    ],
    heatmap: ActivityHeatmap(cells),
    libraryShare: const LibraryShare(listened: 920, total: 5130),
    neverOpened: [for (final t in statsTracks.skip(3)) t],
    neverOpenedShare: const LibraryShare(listened: 2104, total: 5130),
    forgottenFavorites: [
      ForgottenFavorite(track: statsTracks[1], listens: 40, lastListenMs: utc(2026, 5, 1)),
      ForgottenFavorite(track: statsTracks[2], listens: 30, lastListenMs: utc(2026, 7, 1)),
    ],
    audiobooks: AudiobookStats(
      listenedMs: 3 * hourMs + 30 * 60000,
      finished: [fakeBook(1, title: 'Пятый легион')],
    ),
  );
}

/// Pumps [child] with the stats fakes.
Future<void> pumpStats(
  WidgetTester tester,
  Widget child, {
  required StatsRepository repo,
  FakePlaybackFacade? playback,
  FakeLibraryRepository? library,
  double textScale = 1.0,
  Locale locale = const Locale('ru'),
  ThemeData? theme,
  Size size = const Size(390, 844),
}) async {
  await pumpApp(
    tester,
    ProviderScope(
      overrides: [
        statsRepositoryProvider.overrideWithValue(repo),
        statsClockProvider.overrideWithValue(() => statsNow),
        ...fakeOverrides(library ?? FakeLibraryRepository(), playback),
      ],
      child: child,
    ),
    textScale: textScale,
    locale: locale,
    theme: theme,
    size: size,
    wrapInScaffold: false,
  );
  await tester.pump();
  await tester.pump();
}
