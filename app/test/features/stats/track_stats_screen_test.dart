import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:oxwald_app/domain/stats.dart';
import 'package:oxwald_app/features/stats/stats_charts.dart';
import 'package:oxwald_app/features/stats/track_stats_screen.dart';
import 'package:oxwald_core/oxwald_core.dart';

import '../../fakes/fakes.dart';
import '../../helpers.dart';
import 'stats_harness.dart';

final Track _track = Track(
  id: 1,
  path: '/m/1.flac',
  size: 1,
  mtime: 0,
  durationMs: 422000,
  title: 'Голоса в тумане',
  artist: 'Серый Шёлк',
  album: 'Дым и шёлк',
  format: 'flac',
  sampleRate: 44100,
  bitrate: 900000,
  addedAt: 0,
);

ContextProfile _profile() => const ContextProfile({
  ContextFeature.dayPart: [12, 0, 1, 14],
  ContextFeature.weather: [1, 0, 12, 10, 0, 0],
  ContextFeature.season: [14, 1, 1, 16],
  ContextFeature.place: [20, 0, 0, 1, 1, 1],
}, total: 30);

TrackStats _stats({ContextProfile? context, MoodCoordinates? mood = const MoodCoordinates(-0.5, -0.3)}) =>
    fakeTrackStats(
      1,
      summary: TrackPlayStats(
        plays: 37,
        quickSkips: 3,
        totalMs: 4 * hourMs + 20 * 60000,
        firstPlayed: utc(2025, 1, 12),
        lastPlayed: utc(2026, 10, 26),
      ),
      allPlays: 50,
      completedPlays: 40,
      monthly: [
        for (var m = 0; m < 12; m++)
          ChartBucket(startMs: utc(2025, 11 + m), endMs: utc(2025, 12 + m), listens: (m * 7) % 9 + 1),
      ],
      similar: [
        fakeTrack(5, title: 'Похожий 1', artist: 'А'),
        fakeTrack(6, title: 'Похожий 2', artist: 'Б'),
      ],
      mood: mood,
      context: context ?? _profile(),
    );

FakeStatsRepository _repo({TrackStats? stats, bool withTrack = true}) =>
    FakeStatsRepository(trackStats: {1: stats ?? _stats()}, tracks: [if (withTrack) _track]);

void main() {
  testWidgets('header, tiles, first/last, completion', (tester) async {
    final repo = _repo();
    await pumpStats(tester, const TrackStatsScreen(trackId: 1), repo: repo);
    expect(repo.trackStatsCalls, [1]);
    expect(find.text('О треке'), findsOneWidget);
    expect(find.text('Голоса в тумане'), findsOneWidget);
    expect(find.text('Серый Шёлк · Дым и шёлк · 7:02'), findsOneWidget);
    expect(find.text('FLAC · 44,1 кГц · 900 кбит/с'), findsOneWidget);
    expect(find.text('37'), findsOneWidget);
    expect(find.text('прослушиваний'), findsOneWidget);
    expect(find.text('4 ч 20 мин'), findsOneWidget);
    expect(find.text('быстрых пропуска'), findsOneWidget);
    expect(find.text('Впервые: 12 янв 2025'), findsOneWidget);
    expect(find.text('Последний раз: 3 дня назад'), findsOneWidget);
    expect(find.text('Дослушано до конца: 80%'), findsOneWidget);
  });

  testWidgets('monthly chart paints with a summary label', (tester) async {
    final semantics = tester.ensureSemantics();
    await pumpStats(tester, const TrackStatsScreen(trackId: 1), repo: _repo());
    expect(find.text('По месяцам'), findsOneWidget);
    expect(find.text('нояб'), findsOneWidget);
    expect(find.text('окт'), findsOneWidget);
    expect(find.byType(StatsBarChart), findsOneWidget);
    expect(find.bySemanticsLabel(RegExp(r'^По месяцам: всего \d+ прослушивани\S+\. Больше всего — ')), findsOneWidget);
    expect(tester.takeException(), isNull);
    semantics.dispose();
  });

  testWidgets('«Когда вы его слушаете» shows localized top contexts', (tester) async {
    final semantics = tester.ensureSemantics();
    await pumpStats(tester, const TrackStatsScreen(trackId: 1), repo: _repo());
    final card = find.byKey(const ValueKey('trackContext'));
    await tester.scrollUntilVisible(card, 200, scrollable: find.byType(Scrollable).first);
    await tester.pump();
    expect(find.text('Когда вы его слушаете'), findsOneWidget);
    expect(find.text('Вечер, ночь'), findsOneWidget);
    expect(find.text('Пасмурно, дождь'), findsOneWidget);
    expect(find.text('Осень, зима'), findsOneWidget);
    expect(find.text('Дома'), findsOneWidget);
    expect(find.textContaining('Профиль выраженный'), findsOneWidget);
    expect(find.bySemanticsLabel(RegExp(r'^Вечер, ночь: \d+%$')), findsOneWidget);
    semantics.dispose();
  });

  testWidgets('place, light and temperature contexts', (tester) async {
    const profile = ContextProfile({
      ContextFeature.place: [0, 0, 0, 5, 5, 0],
      ContextFeature.light: [9, 0],
      ContextFeature.output: [0, 0, 9, 0],
      ContextFeature.dayType: [0, 9, 0, 0],
    }, total: 10);
    await pumpStats(
      tester,
      const TrackStatsScreen(trackId: 1),
      repo: _repo(stats: _stats(context: profile)),
    );
    await tester.scrollUntilVisible(
      find.byKey(const ValueKey('trackContext')),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pump();
    expect(find.text('В дороге, в другом городе'), findsOneWidget);
    expect(find.text('Светло'), findsOneWidget);
    expect(find.text('Машина'), findsOneWidget);
    expect(find.text('Выходной'), findsOneWidget);
  });

  testWidgets('empty context, no mood, never played, no similar', (tester) async {
    final stats = fakeTrackStats(1);
    await pumpStats(tester, const TrackStatsScreen(trackId: 1), repo: _repo(stats: stats));
    expect(find.text('Впервые: ещё не слушали'), findsOneWidget);
    expect(find.text('Последний раз: ещё не слушали'), findsOneWidget);
    expect(find.byKey(const ValueKey('trackCompletion')), findsNothing);
    expect(find.byKey(const ValueKey('trackMonthly')), findsNothing);
    expect(find.textContaining('Пока мало прослушиваний'), findsOneWidget);
    expect(find.byKey(const ValueKey('trackMood')), findsNothing);
    expect(find.text('Похожие треки'), findsNothing);
  });

  testWidgets('weak profile hint', (tester) async {
    const profile = ContextProfile({
      ContextFeature.dayPart: [5, 5, 5, 5],
    }, total: 20);
    await pumpStats(
      tester,
      const TrackStatsScreen(trackId: 1),
      repo: _repo(stats: _stats(context: profile)),
    );
    await tester.scrollUntilVisible(
      find.byKey(const ValueKey('trackContext')),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.textContaining('Профиль ровный'), findsOneWidget);
  });

  testWidgets('mood mini-map paints with a label', (tester) async {
    final semantics = tester.ensureSemantics();
    await pumpStats(tester, const TrackStatsScreen(trackId: 1), repo: _repo());
    final mood = find.byKey(const ValueKey('trackMood'));
    await tester.scrollUntilVisible(mood, 200, scrollable: find.byType(Scrollable).first);
    await tester.pump();
    expect(find.bySemanticsLabel('Настроение трека: спокойно и мрачно'), findsOneWidget);
    expect(find.byWidgetPredicate((w) => w is CustomPaint && w.painter is MoodMapPainter), findsOneWidget);
    semantics.dispose();
  });

  testWidgets('similar tracks play via callback; wave button', (tester) async {
    final played = <(List<int>, int)>[];
    final waves = <int>[];
    await pumpStats(
      tester,
      TrackStatsScreen(trackId: 1, onPlay: (ids, i) async => played.add((ids, i)), onWave: waves.add),
      repo: _repo(),
    );
    final row = find.byKey(const ValueKey('similar-6'));
    await tester.scrollUntilVisible(row, 200, scrollable: find.byType(Scrollable).first);
    await tester.pump();
    await tester.tap(find.text('Похожий 2'));
    expect(played.single.$1, [5, 6]);
    expect(played.single.$2, 1);
    await tester.tap(findIconButton('Играть «Похожий 1»'));
    expect(played.last.$2, 0);
    await tester.scrollUntilVisible(
      find.byKey(const ValueKey('trackWave')),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.tap(find.byKey(const ValueKey('trackWave')));
    expect(waves, [1]);
  });

  testWidgets('default play and wave go to playback', (tester) async {
    final playback = FakePlaybackFacade();
    await pumpStats(tester, const TrackStatsScreen(trackId: 1), repo: _repo(), playback: playback);
    final row = find.byKey(const ValueKey('similar-5'));
    await tester.scrollUntilVisible(row, 200, scrollable: find.byType(Scrollable).first);
    await tester.ensureVisible(find.text('Похожий 1'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Похожий 1'));
    await tester.pump();
    expect(playback.lastOf('playTracks')!.args['trackIds'], [5, 6]);
    await tester.scrollUntilVisible(
      find.byKey(const ValueKey('trackWave')),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.tap(find.byKey(const ValueKey('trackWave')));
    await tester.pump();
    expect(playback.lastOf('playTracks')!.args['trackIds'], [1]);
    expect(playback.lastOf('playTracks')!.args['source'], PlaySource.recommendations);
  });

  testWidgets('unknown track and errors', (tester) async {
    await pumpStats(tester, const TrackStatsScreen(trackId: 1), repo: _repo(withTrack: false));
    expect(find.text('Трек не найден'), findsOneWidget);
  });

  testWidgets('repository error', (tester) async {
    await pumpStats(tester, const TrackStatsScreen(trackId: 1), repo: FakeStatsRepository(error: StateError('x')));
    expect(find.text('Не удалось посчитать статистику'), findsOneWidget);
  });

  testWidgets('loading', (tester) async {
    await pumpStats(tester, const TrackStatsScreen(trackId: 1), repo: _Pending());
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
  });

  for (final scale in [1.0, 2.0]) {
    testWidgets('no overflow at text scale $scale', (tester) async {
      await pumpStats(
        tester,
        const TrackStatsScreen(trackId: 1),
        repo: _repo(),
        textScale: scale,
        size: const Size(360, 780),
      );
      await tester.scrollUntilVisible(
        find.byKey(const ValueKey('trackWave')),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      expect(tester.takeException(), isNull);
    });
  }
}

class _Pending extends FakeStatsRepository {
  @override
  Future<TrackStats> trackStats(int trackId) => Completer<TrackStats>().future;
}
