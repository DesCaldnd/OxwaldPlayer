import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:oxwald_app/domain/providers.dart';
import 'package:oxwald_app/features/music/music_providers.dart';
import 'package:oxwald_app/features/music/music_recommended_providers.dart';
import 'package:oxwald_app/features/music/music_recommended_view.dart';
import 'package:oxwald_app/integration/reco/mood_labels.dart';
import 'package:oxwald_core/oxwald_core.dart';
import 'package:oxwald_ml/oxwald_ml.dart' show MoodVector, TrackEmbedding;

import '../../fakes/fakes.dart';
import '../../helpers.dart';
import 'music_harness.dart';

/// Builds a synthetic [TrackEmbedding] with the given Jamendo mood probabilities.
TrackEmbedding _fakeEmbedding(
  Map<String, double> tagProbs, {
  double valence = 5.0,
  double arousal = 5.0,
}) {
  final probs = Float32List(MoodVector.rawLength);
  for (final entry in tagProbs.entries) {
    final idx = jamendoTags.indexWhere((t) => t.id == entry.key);
    if (idx >= 0) {
      probs[MoodVector.themeOffset + idx] = entry.value;
    }
  }
  return TrackEmbedding(
    backbone: Float32List(16),
    headProbs: probs,
    valence: valence,
    arousal: arousal,
    modelVer: 'test-v1',
  );
}

List<TrackListItem> _largeLibrary(int count) => [
      for (var i = 1; i <= count; i++)
        TrackListItem(
          track: fakeTrack(
            i,
            title: 'Track ${i.toString().padLeft(2, '0')}',
            artist: 'Artist ${(i % 12) + 1}',
            album: 'Album ${(i % 8) + 1}',
            durationMs: 180000 + (i % 5) * 30000,
            addedAt: 1700000000000 + i * 86400000,
          ),
          plays: i % 6,
          rating: i % 7 == 0 ? Rating.like : Rating.none,
        ),
    ];

const _eveningHeadphonesContext = ListeningContext(
  dayPart: DayPart.evening,
  hour: 20,
  dayType: DayType.workday,
  season: Season.autumn,
  dayOfYear: 290,
  output: AudioOutput.headphones,
);

const _morningHomeContext = ListeningContext(
  dayPart: DayPart.morning,
  hour: 9,
  dayType: DayType.weekend,
  season: Season.spring,
  dayOfYear: 110,
  place: Place.home,
);

void main() {
  group('MusicGrouping default', () {
    test('recommended is the first grouping and initial state', () {
      expect(MusicGrouping.values.first, MusicGrouping.recommended);
      final container = ProviderContainer();
      addTearDown(container.dispose);
      expect(container.read(musicGroupingProvider), MusicGrouping.recommended);
    });
  });

  group('buildRecommendedFeed unit tests', () {
    test('empty library returns empty feed', () {
      final feed = buildRecommendedFeed(
        allTracks: const [],
        context: _eveningHeadphonesContext,
      );
      expect(feed.isEmpty, isTrue);
      expect(feed.quickPicks, isEmpty);
      expect(feed.mixes, isEmpty);
      expect(feed.moods, isEmpty);
      expect(feed.rediscoverTracks, isEmpty);
    });

    test('excludes disliked tracks when other tracks exist', () {
      final tracks = [
        TrackListItem(track: fakeTrack(1, title: 'Liked'), rating: Rating.like, plays: 5),
        TrackListItem(track: fakeTrack(2, title: 'Disliked'), rating: Rating.dislike, plays: 1),
        TrackListItem(track: fakeTrack(3, title: 'Neutral'), plays: 2),
      ];
      final feed = buildRecommendedFeed(
        allTracks: tracks,
        context: _eveningHeadphonesContext,
      );
      expect(feed.quickPickIds, isNot(contains(2)));
      expect(feed.quickPickIds, containsAll([1, 3]));
    });

    test('derives top mood chips from embeddings and falls back cleanly without them', () {
      final tracks = _largeLibrary(12);
      final fallbackFeed = buildRecommendedFeed(
        allTracks: tracks,
        context: _eveningHeadphonesContext,
      );
      expect(fallbackFeed.moods.map((m) => m.id), ['calm', 'energetic', 'happy', 'melancholic']);

      final embeddings = <int, TrackEmbedding>{
        for (var i = 1; i <= 6; i++) i: _fakeEmbedding({'dark': 0.8, 'epic': 0.4}, valence: 3.0, arousal: 7.0),
        for (var i = 7; i <= 10; i++) i: _fakeEmbedding({'calm': 0.9}, valence: 6.0, arousal: 2.0),
        11: _fakeEmbedding({'romantic': 0.7}),
        12: _fakeEmbedding({'dark': 0.6}),
      };
      final analyzedFeed = buildRecommendedFeed(
        allTracks: tracks,
        context: _eveningHeadphonesContext,
        embeddings: embeddings,
      );
      expect(analyzedFeed.moods.first.id, 'dark');
      expect(analyzedFeed.moods.first.label('ru'), 'Тёмное');
      expect(analyzedFeed.moods.first.label('en'), 'Dark');
      expect(analyzedFeed.moods.map((m) => m.id), containsAll(['dark', 'epic', 'calm', 'romantic']));
    });

    test('mood filter prioritizes tracks matching the selected mood embedding', () {
      final tracks = _largeLibrary(20);
      final embeddings = <int, TrackEmbedding>{
        for (var i = 1; i <= 5; i++) i: _fakeEmbedding({'calm': 0.95}, valence: 6.0, arousal: 2.0),
        for (var i = 6; i <= 20; i++) i: _fakeEmbedding({'energetic': 0.9, 'calm': 0.01}, valence: 7.0, arousal: 8.5),
      };

      final calmFeed = buildRecommendedFeed(
        allTracks: tracks,
        context: _eveningHeadphonesContext,
        embeddings: embeddings,
        selectedMood: 'calm',
      );
      final topFiveIds = calmFeed.quickPickIds.take(5).toSet();
      expect(topFiveIds, {1, 2, 3, 4, 5});
    });

    test('pull-to-refresh rotation produces genuinely different Quick Picks', () {
      final tracks = _largeLibrary(32);
      final first = buildRecommendedFeed(
        allTracks: tracks,
        context: _eveningHeadphonesContext,
        refreshNonce: 0,
      );
      expect(first.quickPicks.length, recommendedQuickPicksTarget);

      final second = buildRecommendedFeed(
        allTracks: tracks,
        context: _eveningHeadphonesContext,
        refreshNonce: 1,
        recentlyShown: first.quickPickIds.toSet(),
      );
      expect(second.quickPicks.length, recommendedQuickPicksTarget);
      // Because 32 >= 2 * 16, the rotation penalty pushes unseen tracks to the front.
      final overlap = first.quickPickIds.toSet().intersection(second.quickPickIds.toSet());
      expect(overlap.length, lessThan(recommendedQuickPicksTarget ~/ 2));
      expect(second.quickPickIds, isNot(equals(first.quickPickIds)));
    });

    test('pull-to-refresh rotates ordering even on a small library', () {
      final tracks = demoItems();
      final first = buildRecommendedFeed(
        allTracks: tracks,
        context: _eveningHeadphonesContext,
        refreshNonce: 0,
      );
      final second = buildRecommendedFeed(
        allTracks: tracks,
        context: _eveningHeadphonesContext,
        refreshNonce: 1,
        recentlyShown: first.quickPickIds.toSet(),
      );
      expect(second.quickPickIds, isNot(equals(first.quickPickIds)));
    });

    test('builds curated context mixes (moment, longNotHeard, fresh, mood)', () {
      final tracks = _largeLibrary(20);
      final feed = buildRecommendedFeed(
        allTracks: tracks,
        context: _eveningHeadphonesContext,
      );
      final kinds = feed.mixes.map((m) => m.kind).toList();
      expect(
        kinds,
        containsAll([
          RecommendedMixKind.moment,
          RecommendedMixKind.longNotHeard,
          RecommendedMixKind.fresh,
          RecommendedMixKind.mood,
        ]),
      );
      for (final mix in feed.mixes) {
        expect(mix.tracks, isNotEmpty);
      }
    });

    test('defaultListeningContext maps hours to DayPart and weekday to DayType', () {
      expect(defaultListeningContext(DateTime(2026, 4, 15, 8)).dayPart, DayPart.morning);
      expect(defaultListeningContext(DateTime(2026, 4, 15, 14)).dayPart, DayPart.day);
      expect(defaultListeningContext(DateTime(2026, 4, 15, 20)).dayPart, DayPart.evening);
      expect(defaultListeningContext(DateTime(2026, 4, 15, 2)).dayPart, DayPart.night);
      expect(defaultListeningContext(DateTime(2026, 4, 18, 12)).dayType, DayType.weekend);
      expect(defaultListeningContext(DateTime(2026, 4, 15, 12)).dayType, DayType.workday);
    });
  });

  group('MusicRecommendedView widget tests', () {
    testWidgets('default tab is Recommended and hides the All summary/sort bar', (tester) async {
      final h = MusicHarness(
        items: _largeLibrary(20),
        counts: const LibraryCounts(tracks: 20, totalMs: 4 * 3600000, analyzed: 20),
      );
      await h.pump(
        tester,
        initialGrouping: null,
        extraOverrides: [
          recommendedContextProvider.overrideWithValue(_eveningHeadphonesContext),
        ],
      );

      expect(h.container.read(musicGroupingProvider), MusicGrouping.recommended);
      expect(find.byType(MusicRecommendedView), findsOneWidget);
      expect(find.text('Рекомендованное'), findsOneWidget);
      expect(find.text('Добрый вечер · Наушники'), findsOneWidget);
      expect(find.text('С чего начнём?'), findsOneWidget);
      expect(find.text('Волна'), findsOneWidget);
      expect(find.text('Для вас'), findsOneWidget);
      expect(find.text('Быстрый старт'), findsOneWidget);
      expect(find.text('Миксы под обстановку'), findsOneWidget);

      // Row 2 "All" summary/sort/shuffle icons are NOT shown on Recommended.
      expect(findIconButton('Сортировка'), findsNothing);
      expect(findIconButton('Перемешать'), findsNothing);
    });

    testWidgets('mood chip tap filters Quick Picks and tapping again resets to For you', (tester) async {
      final tracks = _largeLibrary(12);
      final embeddings = <int, TrackEmbedding>{
        for (var i = 1; i <= 4; i++) i: _fakeEmbedding({'calm': 0.95}, valence: 6.0, arousal: 2.0),
        for (var i = 5; i <= 12; i++) i: _fakeEmbedding({'energetic': 0.9}, valence: 7.0, arousal: 8.5),
      };
      final h = MusicHarness(items: tracks);
      await h.pump(
        tester,
        initialGrouping: null,
        extraOverrides: [
          recommendedContextProvider.overrideWithValue(_morningHomeContext),
          recommendedEmbeddingsProvider.overrideWith((_) async => embeddings),
        ],
      );

      expect(find.text('Доброе утро · Дома'), findsOneWidget);
      expect(find.text('Спокойное'), findsOneWidget);
      expect(h.container.read(recommendedMoodProvider), isNull);

      // Tap «Спокойное» chip.
      await tester.ensureVisible(find.text('Спокойное'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Спокойное'));
      await tester.pumpAndSettle();
      expect(h.container.read(recommendedMoodProvider), 'calm');
      // Section title switches to the selected mood, and Track 01 is prioritized.
      expect(find.text('Спокойное'), findsNWidgets(2));
      expect(find.text('Track 01'), findsWidgets);

      // Tapping the active mood chip again resets to «Для вас».
      await tester.ensureVisible(find.text('Спокойное').first);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Спокойное').first);
      await tester.pumpAndSettle();
      expect(h.container.read(recommendedMoodProvider), isNull);
      expect(find.text('Быстрый старт'), findsOneWidget);
    });

    testWidgets('pull-to-refresh triggers refresh and rotates Quick Picks', (tester) async {
      final h = MusicHarness(items: _largeLibrary(32));
      await h.pump(
        tester,
        initialGrouping: null,
        extraOverrides: [
          recommendedContextProvider.overrideWithValue(_eveningHeadphonesContext),
        ],
      );

      final beforeNonce = h.container.read(recommendedRefreshProvider).nonce;
      final beforeIds = h.container.read(recommendedFeedProvider).value!.quickPickIds;

      tester.state<RefreshIndicatorState>(find.byType(RefreshIndicator)).show();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      await tester.pump(const Duration(milliseconds: 300));
      await tester.pump(const Duration(milliseconds: 300));
      await tester.pump(const Duration(milliseconds: 300));
      await tester.pumpAndSettle();

      final afterNonce = h.container.read(recommendedRefreshProvider).nonce;
      final afterIds = h.container.read(recommendedFeedProvider).value!.quickPickIds;
      expect(afterNonce, beforeNonce + 1);
      expect(afterIds, isNot(equals(beforeIds)));
    });

    testWidgets('tapping a Quick Pick starts playback with wave continuation', (tester) async {
      final h = MusicHarness(items: _largeLibrary(12));
      await h.pump(
        tester,
        initialGrouping: null,
        extraOverrides: [
          recommendedContextProvider.overrideWithValue(_eveningHeadphonesContext),
        ],
      );

      final firstPick = h.container.read(recommendedFeedProvider).value!.quickPicks.first;
      await tester.tap(find.byKey(ValueKey('quick-pick-${firstPick.item.track.id}')));
      await tester.pump();

      expect(h.playback.methods, ['setSourceMode', 'playTracks']);
      expect(h.playback.calls[0].args['mode'], QueueSourceMode.recommendations);
      expect(h.playback.calls[1].args['trackIds'], [firstPick.item.track.id]);
      expect(h.playback.calls[1].args['source'], PlaySource.recommendations);
    });

    testWidgets('tapping Волна hero button and Слушать всё trigger playback', (tester) async {
      final h = MusicHarness(items: _largeLibrary(12));
      await h.pump(
        tester,
        initialGrouping: null,
        extraOverrides: [
          recommendedContextProvider.overrideWithValue(_eveningHeadphonesContext),
        ],
      );

      await tester.tap(find.text('Волна'));
      await tester.pump();
      expect(h.playback.lastOf('setSourceMode')!.args['mode'], QueueSourceMode.recommendations);
      expect(h.playback.lastOf('playTracks')!.args['source'], PlaySource.recommendations);

      h.playback.calls.clear();
      await tester.tap(find.text('Слушать всё').first);
      await tester.pump();
      final quickIds = h.container.read(recommendedFeedProvider).value!.quickPickIds;
      expect(h.playback.lastOf('playTracks')!.args['trackIds'], quickIds);
      expect(h.playback.lastOf('playTracks')!.args['source'], PlaySource.recommendations);
    });

    testWidgets('empty library shows clean empty state', (tester) async {
      final h = MusicHarness(items: const []);
      await h.pump(
        tester,
        initialGrouping: null,
        extraOverrides: [
          recommendedContextProvider.overrideWithValue(_eveningHeadphonesContext),
        ],
      );
      expect(find.text('Здесь пока нет треков'), findsOneWidget);
      expect(find.text('Быстрый старт'), findsNothing);
    });

    testWidgets('English locale renders localized strings', (tester) async {
      final h = MusicHarness(items: _largeLibrary(12));
      await h.pump(
        tester,
        locale: const Locale('en'),
        initialGrouping: null,
        extraOverrides: [
          recommendedContextProvider.overrideWithValue(_eveningHeadphonesContext),
        ],
      );
      expect(find.text('Recommended'), findsOneWidget);
      expect(find.text('Good evening · Headphones'), findsOneWidget);
      expect(find.text('For you'), findsOneWidget);
      expect(find.text('Quick picks'), findsOneWidget);
      expect(find.text('Mixes for the moment'), findsOneWidget);
    });

    for (final scale in [1.5, 2.0]) {
      testWidgets('no overflow at ${scale}x text scale', (tester) async {
        final h = MusicHarness(items: _largeLibrary(16));
        await h.pump(
          tester,
          textScale: scale,
          size: const Size(360, 800),
          initialGrouping: null,
          extraOverrides: [
            recommendedContextProvider.overrideWithValue(_eveningHeadphonesContext),
          ],
        );
        expect(tester.takeException(), isNull);
      });
    }
  });
}
