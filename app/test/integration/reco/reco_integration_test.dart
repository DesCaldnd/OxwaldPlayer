import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:oxwald_app/domain/playback.dart';
import 'package:oxwald_app/features/music/music_recommended_providers.dart';
import 'package:oxwald_app/features/player/player_providers.dart';
import 'package:oxwald_app/features/queue/queue_providers.dart' show QueueCallbacks;
import 'package:oxwald_app/integration/analysis/analysis_store.dart';
import 'package:oxwald_app/integration/reco/liked_at.dart';
import 'package:oxwald_app/integration/reco/mood_labels.dart';
import 'package:oxwald_app/integration/reco/reco_integration.dart';
import 'package:oxwald_app/integration/reco/reco_overrides.dart';
import 'package:oxwald_context/oxwald_context.dart' show CalendarProvider, ContextService;
import 'package:oxwald_core/oxwald_core.dart';
import 'package:oxwald_data/oxwald_data.dart' show EmbeddingRow;
import 'package:oxwald_infra/oxwald_infra.dart';
import 'package:oxwald_player/oxwald_player.dart';
import 'package:oxwald_reco/oxwald_reco.dart';

import '../playback/harness.dart';
import 'reco_fixture.dart';

void main() {
  late Harness h;
  late RecoLibrary lib;
  late AppSettings settings;
  late RecoIntegration reco;

  Future<void> boot({
    int tracks = 30,
    int artists = 0,
    bool withPca = true,
    Future<void> Function()? before,
    String language = 'ru',
  }) async {
    h = Harness();
    lib = RecoLibrary(h);
    await lib.seed(tracks, withPca: withPca, artists: artists);
    await before?.call();
    settings = AppSettings(h.db);
    h.start(context: () async => evening);
    reco = await RecoIntegration.start(
      db: h.db,
      settings: settings,
      playback: h.service,
      contextSnapshot: () => evening,
      debounce: const Duration(milliseconds: 20),
      random: null,
      language: language,
      preferNative: false,
    );
  }

  tearDown(() async {
    await reco.dispose();
    await h.close();
    await settings.dispose();
  });

  QueueState q() => h.service.queue.state;
  List<int> recTracks() => [
    for (final i in q().active)
      if (i.isRecommendation) i.trackId,
  ];

  group('wave', () {
    test('starting a wave from a track generates 20 recommendations seeded with it (§14.3)', () async {
      await boot();
      expect(reco.recommender, isNotNull);
      expect(reco.snapshot!.trackCount, 30);
      expect(reco.freshShare, isNull);

      await reco.startWave(lib.ids[3], label: 'Похожие');
      await h.settle();

      expect(h.service.snapshot.source, QueueSourceMode.recommendations);
      expect(h.currentTrackId, lib.ids[3]);
      expect(q().seeds, [lib.ids[3]]);
      expect(reco.dynamicQueue.seeds, [lib.ids[3]]);
      expect(recTracks(), hasLength(20));
      expect(recTracks(), isNot(contains(lib.ids[3])));
      expect(recTracks().toSet(), hasLength(20), reason: 'no repeats');
      expect(reco.freshShare, inInclusiveRange(0.05, 0.5));
      expect(h.engine.next, isNotNull, reason: 'the first recommendation is preloaded');
    });

    test(
      'the «Волна» switch on a playing library queue seeds from the current track and drops the list tail',
      () async {
        await boot();
        await h.service.playTracks(lib.ids.sublist(0, 5), startIndex: 2);
        await h.settle();
        await h.service.setSourceMode(QueueSourceMode.recommendations);
        await h.settle();
        expect(reco.dynamicQueue.seeds, [lib.ids[2]]);
        expect(recTracks(), hasLength(20));
        expect(h.currentTrackId, lib.ids[2]);
        // tracks 3 and 4 of the list are gone from the queue (they may come back only as recommendations)
        expect(
          [
            for (final i in q().items)
              if (i.origin == QueueOrigin.source) i.trackId,
          ],
          [lib.ids[0], lib.ids[1], lib.ids[2]],
        );
      },
    );

    test('starting from the 3rd of 10 tracks in wave mode queues only that track and recommendations', () async {
      await boot();
      await h.service.setSourceMode(QueueSourceMode.recommendations);
      final list = lib.ids.sublist(0, 10);
      await h.service.playTracks(list, startIndex: 2, source: PlaySource.library);
      await h.settle();
      expect(h.currentTrackId, list[2]);
      expect(q().items.first.trackId, list[2]);
      expect(
        [
          for (final i in q().items)
            if (!i.isRecommendation) i.trackId,
        ],
        [list[2]],
      );
      expect(recTracks(), hasLength(20));
      expect(q().seeds, [list[2]]);
      expect(reco.dynamicQueue.seeds, [list[2]]);
    });

    test('manual play-next during the wave goes before the recommendations and becomes a seed', () async {
      await boot();
      await h.service.setSourceMode(QueueSourceMode.recommendations);
      await h.service.playTracks(lib.ids.sublist(0, 10), startIndex: 2);
      await h.settle();
      await h.service.playNext([lib.ids[20]]);
      await h.settle();
      expect(q().upcoming.first.trackId, lib.ids[20]);
      expect(q().upcoming.first.isManual, isTrue);
      expect(q().upcoming.skip(1).every((i) => i.isRecommendation), isTrue);
      expect(reco.dynamicQueue.seeds, [lib.ids[2], lib.ids[20]]);
      expect(recTracks().contains(lib.ids[20]), isFalse);
    });

    test(
      'turning the wave on mid-list keeps manual items and drops the rest of the list; off removes the wave',
      () async {
        await boot();
        await h.service.playTracks(lib.ids.sublist(0, 10), startIndex: 2);
        await h.settle();
        await h.service.playNext([lib.ids[20]]);
        await h.service.setSourceMode(QueueSourceMode.recommendations);
        await h.settle();
        expect(h.currentTrackId, lib.ids[2]);
        expect(
          [
            for (final i in q().upcoming)
              if (!i.isRecommendation) (i.trackId, i.isManual),
          ],
          [(lib.ids[20], true)],
        );
        expect(recTracks(), hasLength(20));
        expect(q().items.where((i) => i.origin == QueueOrigin.source).length, 3); // tracks 0..2 only

        await h.service.setSourceMode(QueueSourceMode.normal);
        await h.settle();
        expect(recTracks(), isEmpty);
        expect([for (final i in q().upcoming) i.trackId], [lib.ids[20]]); // the list tail does not come back
      },
    );

    test('adding two tracks rebuilds the unseen tail from three seeds; manual items stay', () async {
      await boot();
      await reco.startWave(lib.ids[0]);
      await h.settle();
      final before = recTracks();

      await h.service.playNext([lib.ids[10]]);
      await h.service.addToEnd([lib.ids[11]]);
      await h.settle();

      expect(reco.dynamicQueue.seeds, [lib.ids[0], lib.ids[10], lib.ids[11]]);
      expect(q().seeds, [lib.ids[0], lib.ids[10], lib.ids[11]]);
      final manual = [
        for (final i in q().active)
          if (i.isManual) i.trackId,
      ];
      expect(manual, [lib.ids[10], lib.ids[11]]);
      final after = recTracks();
      expect(after, hasLength(20));
      expect(after, isNot(contains(lib.ids[10])));
      expect(after, isNot(contains(lib.ids[11])));
      expect(after, isNot(equals(before)), reason: 'rebuilt from the new seeds');
    });

    test('seen items stay in place when more tracks are added (§14.3)', () async {
      await boot();
      await reco.startWave(lib.ids[0]);
      await h.settle();
      final before = [for (final i in q().active) i.uid];

      reco.onRecommendationsSeen(6); // active[0] is current; 1..6 were visible
      await h.service.addToEnd([lib.ids[20]]);
      await h.settle();

      final after = [for (final i in q().active) i.uid];
      // the manual item lands right after the fixed head; every seen recommendation keeps its order
      final seen = before.sublist(0, 7);
      expect([
        for (final u in after)
          if (seen.contains(u)) u,
      ], seen);
      expect(after.where(seen.contains).length, 7, reason: 'nothing visible was removed');
      expect(after.skip(7).where((u) => !before.contains(u)), isNotEmpty, reason: 'the tail below was rebuilt');
      expect(reco.dynamicQueue.seenUids.length, 6);
    });

    test('later batches are generated when fewer than 5 remain, from the session and without recent tracks', () async {
      await boot(tracks: 14);
      await reco.startWave(lib.ids[0]);
      await h.settle();
      expect(recTracks(), hasLength(13));
      final played = <int>[lib.ids[0]];
      for (var i = 0; i < 9; i++) {
        await h.play(40000); // a counted listen
        await h.service.next();
        await h.settle();
        played.add(h.currentTrackId!);
      }
      expect(played.toSet(), hasLength(10));
      expect(recTracks().toSet().intersection(played.toSet()), isNot(isEmpty), reason: 'played ones stay in history');
      // the library is exhausted: nothing played is offered again after the head
      final upcoming = [for (final i in q().upcoming) i.trackId];
      expect(upcoming.toSet().intersection(played.toSet()), isEmpty);
    });
  });

  group('hints and fresh share', () {
    test('familiar tracks not heard for a month get longNotHeard; new ones newForYou', () async {
      late int familiar;
      await boot(
        tracks: 8,
        before: () async {
          final lib0 = lib;
          familiar = lib0.ids[5];
          final old = h.db.clock.nowMs() - 40 * Duration.millisecondsPerDay;
          for (var i = 0; i < 4; i++) {
            await h.db.playEventsDao.insert(playEvent('old$i', familiar, startedAt: old + i * 1000));
          }
        },
      );
      await reco.startWave(lib.ids[0]);
      await h.settle();
      final items = q().upcoming;
      final familiarItem = items.firstWhere((i) => i.trackId == familiar);
      final newItem = items.firstWhere((i) => i.trackId != familiar);
      expect(reco.dynamicQueue.hintFor(familiarItem.uid), RecoHint.longNotHeard);
      expect(reco.dynamicQueue.hintFor(newItem.uid), RecoHint.newForYou);

      await h.service.jumpTo(familiarItem.uid);
      await h.settle();
      expect(h.service.snapshot.sourceHint, SourceHint.longNotHeard);
      await h.service.jumpTo(newItem.uid);
      await h.settle();
      expect(h.service.snapshot.sourceHint, SourceHint.newForYou);
      await h.service.jumpTo(q().active.first.uid);
      await h.settle();
      expect(h.service.snapshot.sourceHint, isNull, reason: 'the seed is not generated');
    });

    test('hint mapping', () {
      expect(sourceHintFor(RecoHint.newForYou), SourceHint.newForYou);
      expect(sourceHintFor(RecoHint.longNotHeard), SourceHint.longNotHeard);
      expect(sourceHintFor(RecoHint.none), isNull);
      expect(sourceHintFor(null), isNull);
    });

    test('the fresh share follows the last generation and is announced on the stream', () async {
      await boot();
      final seen = <double?>[];
      reco.freshShareChanges.listen(seen.add);
      await reco.startWave(lib.ids[0]);
      await h.settle();
      expect(seen, isNotEmpty);
      expect(seen.last, reco.freshShare);
      // A snapshot rebuilt after the play event has no draw yet.
      expect(reco.recommender!.lastNewShare, anyOf(isNull, reco.freshShare));
    });
  });

  group('novelty bandit', () {
    test('reactions to new tracks are recorded and persisted after each play; a restart loads them', () async {
      await boot(tracks: 12);
      await reco.startWave(lib.ids[0]);
      await h.settle();
      expect(await h.db.settingsDao.getString(RecoIntegration.banditKey), isNull);
      const key = 'evening|unknown';
      final prior = reco.bandit.posterior(key);

      await h.service.next(); // the seed was played for 0 ms -> not a recommendation; now a new track
      await h.settle();
      await h.playToEnd(); // finished -> success
      await h.settle();
      await reco.whenIdle();

      expect(reco.bandit.posterior(key).a, prior.a + 1);
      final stored = jsonDecode((await h.db.settingsDao.getString(RecoIntegration.banditKey))!) as Map<String, Object?>;
      expect(stored, reco.bandit.toJson());

      await h.play(5000);
      await h.service.next(); // quick skip of another new track -> failure
      await h.settle();
      await reco.whenIdle();
      expect(reco.bandit.posterior(key).b, prior.b + 1);

      final reloaded = await RecoIntegration.start(
        db: h.db,
        settings: settings,
        playback: h.service,
        contextSnapshot: () => evening,
        language: 'ru',
        preferNative: false,
      );
      expect(reloaded.bandit.toJson(), reco.bandit.toJson());
      await reloaded.dispose();
    });

    test('a damaged stored bandit starts from the prior', () async {
      await boot(tracks: 4, before: () async {});
      await h.db.settingsDao.setString(RecoIntegration.banditKey, 'oops');
      final again = await RecoIntegration.start(
        db: h.db,
        settings: settings,
        playback: h.service,
        contextSnapshot: () => evening,
        language: 'en',
        preferNative: false,
      );
      expect(again.bandit.toJson(), isEmpty);
      await again.dispose();
      // dispose of the second one detached the hooks; restore the first for the tear-down
    });
  });

  group('like times', () {
    test('a like set through the stats DAO (player) gets a time; removing it drops the time', () async {
      await boot(tracks: 6);
      final id = lib.ids.first;
      final liked = LikedAtStore(h.db);
      expect(await liked.load(), isEmpty);

      await h.db.statsDao.setRating(id, Rating.like);
      await Future<void>.delayed(const Duration(milliseconds: 5));
      await reco.whenIdle();
      final at = (await liked.load())[id];
      expect(at, h.db.clock.nowMs());
      expect(reco.recommender!.likedAt, {id: at});

      await h.db.statsDao.setRating(id, Rating.none);
      await Future<void>.delayed(const Duration(milliseconds: 5));
      await reco.whenIdle();
      expect(await liked.load(), isEmpty);
      expect(reco.recommender!.likedAt, isEmpty);
    });

    test('an existing like without a stored time gets one when the engine starts', () async {
      await boot(tracks: 6, before: () => h.db.statsDao.setRating(lib.ids.first, Rating.like));
      expect((await LikedAtStore(h.db).load()).keys, [lib.ids.first]);
    });
  });

  group('snapshot rebuilds', () {
    test('a new analysed track, a rating and the similarity setting trigger a debounced rebuild', () async {
      await boot(tracks: 6);
      final first = reco.snapshot!;
      expect(first.trackCount, 6);

      final id = await lib.addTrack('fresh');
      await lib.putEmbedding(id, embedding(500));
      await Future<void>.delayed(const Duration(milliseconds: 5));
      await reco.whenIdle();
      expect(reco.snapshot, isNot(same(first)));
      expect(reco.snapshot!.trackCount, 7);
      expect(reco.snapshot!.vectorCount, 7);

      await h.db.statsDao.setRating(id, Rating.dislike);
      await Future<void>.delayed(const Duration(milliseconds: 5));
      await reco.whenIdle();
      expect(reco.recommender!.ratings[id], Rating.dislike);

      await settings.set(AppSettings.similarityAlpha, 0.5);
      await Future<void>.delayed(const Duration(milliseconds: 5));
      await reco.whenIdle();
      expect(reco.recommender!.config.moodWeight, 0.5);

      await h.db.settingsDao.setString(AnalysisStore.ctxMetaKey, '{}');
      await Future<void>.delayed(const Duration(milliseconds: 5));
      await reco.whenIdle();
    });

    test(
      'refresh rebuilds immediately; changes while building are picked up; failures keep the old snapshot',
      () async {
        await boot(tracks: 5);
        final first = reco.snapshot!;
        await lib.addTrack('x');
        await reco.refresh();
        expect(reco.snapshot!.trackCount, 6);
        expect(reco.snapshot, isNot(same(first)));

        final other = await lib.addTrack('y');
        final running = reco.refresh();
        final second = reco.refresh();
        await Future.wait([running, second]);
        expect(reco.snapshot!.trackCount, 7);
        expect(other, isPositive);

        await h.db.customStatement('DROP TABLE embedding');
        final kept = reco.snapshot!;
        await reco.refresh();
        expect(reco.snapshot, same(kept));
      },
    );

    test('generation works on the previous snapshot while the next one is being built', () async {
      await boot(tracks: 10);
      await reco.startWave(lib.ids[0]);
      await h.settle();
      final id = await lib.addTrack('later');
      await lib.putEmbedding(id, embedding(600));
      await h.service.addToEnd([lib.ids[5]]); // rebuilds the tail now, from the old snapshot
      await h.settle();
      expect(recTracks(), isNotEmpty);
      await reco.whenIdle();
      expect(reco.snapshot!.trackCount, 11);
    });
  });

  group('mood label', () {
    test('the current track\'s top-2 mood tags, in the chosen language', () async {
      late int dark, epic;
      dark = jamendoTags.indexWhere((t) => t.id == 'dark');
      epic = jamendoTags.indexWhere((t) => t.id == 'epic');
      await boot(tracks: 3);
      await lib.putEmbedding(
        lib.ids[0],
        embedding(1, themes: {for (var i = 0; i < 56; i++) i: 0.01, dark: 0.7, epic: 0.5}),
      );
      final labels = <String?>[];
      reco.moodLabelChanges.listen(labels.add);

      await h.service.playTracks([lib.ids[0], lib.ids[1]]);
      await h.settle();
      expect(reco.moodLabel, 'тёмное · эпичное');
      expect(labels, ['тёмное · эпичное']);

      await h.service.next(); // lib.ids[1]: random tags, label may differ but must be set or null consistently
      await h.settle();
      expect(reco.moodLabel, labels.last);
    });

    test('english labels; no embedding or a broken one gives null', () async {
      await boot(tracks: 3, language: 'en');
      final dark = jamendoTags.indexWhere((t) => t.id == 'dark');
      await lib.putEmbedding(lib.ids[0], embedding(1, themes: {for (var i = 0; i < 56; i++) i: 0.01, dark: 0.7}));
      final plain = await lib.addTrack('plain');
      await h.service.playTracks([lib.ids[0], plain]);
      await h.settle();
      expect(reco.moodLabel, 'dark');
      await h.service.next();
      await h.settle();
      expect(reco.moodLabel, isNull, reason: 'no embedding');

      await h.db.embeddingsDao.put(
        EmbeddingRow(
          trackId: lib.ids[2],
          backbone: Uint8List(0),
          mood: Uint8List(4),
          style: Uint8List(0),
          valence: 5,
          arousal: 5,
          modelVer: RecoLibrary.ver,
          analyzedAt: 1,
        ),
      );
      await h.service.playTracks([lib.ids[2]]);
      await h.settle();
      expect(reco.moodLabel, isNull);
      expect(
        RecoIntegration.moodLabelFor(embedding(1, themes: {for (var i = 0; i < 56; i++) i: 0.01, dark: 0.9}), 'ru'),
        'тёмное',
      );
    });

    test('a locale change in the settings relabels the current track', () async {
      await boot(tracks: 2, language: 'ru');
      final dark = jamendoTags.indexWhere((t) => t.id == 'dark');
      await lib.putEmbedding(lib.ids[0], embedding(1, themes: {for (var i = 0; i < 56; i++) i: 0.01, dark: 0.7}));
      // `language` given at start pins it; use an integration without a fixed language
      final dyn = await RecoIntegration.start(
        db: h.db,
        settings: settings,
        playback: h.service,
        contextSnapshot: () => evening,
        preferNative: false,
      );
      await h.service.playTracks([lib.ids[0]]);
      await h.settle();
      expect(dyn.moodLabel, isNotNull);
      await settings.set(AppSettings.locale, 'en');
      await Future<void>.delayed(const Duration(milliseconds: 50));
      expect(dyn.moodLabel, 'dark');
      await settings.set(AppSettings.locale, 'ru-RU');
      await Future<void>.delayed(const Duration(milliseconds: 50));
      expect(dyn.moodLabel, 'тёмное');
      await dyn.dispose();
    });
  });

  group('bootstrap pieces', () {
    test('provider overrides follow the integration values', () async {
      await boot(tracks: 6);
      final dark = jamendoTags.indexWhere((t) => t.id == 'dark');
      await lib.putEmbedding(lib.ids[0], embedding(1, themes: {for (var i = 0; i < 56; i++) i: 0.01, dark: 0.7}));
      final container = ProviderContainer(overrides: recoOverrides(reco));
      addTearDown(container.dispose);
      expect(container.read(waveFreshShareProvider), isNull);
      expect(container.read(recommendedSnapshotProvider), same(reco.snapshot));
      container.listen(currentMoodLabelProvider, (_, _) {});
      container.listen(waveFreshShareProvider, (_, _) {});
      container.listen(recommendedSnapshotProvider, (_, _) {});

      await reco.startWave(lib.ids[0]);
      await h.settle();
      await Future<void>.delayed(Duration.zero);
      expect(container.read(waveFreshShareProvider), reco.freshShare);
      expect(container.read(waveFreshShareProvider), isNotNull);
      expect(container.read(currentMoodLabelProvider), startsWith('тёмное'));

      final previousSnapshot = reco.snapshot;
      await reco.refresh();
      await Future<void>.delayed(Duration.zero);
      expect(container.read(recommendedSnapshotProvider), same(reco.snapshot));
      expect(container.read(recommendedSnapshotProvider), isNot(same(previousSnapshot)));
    });

    test('queue callbacks add the hooks and keep the base ones', () async {
      await boot(tracks: 12);
      var opened = '';
      final cb = recoQueueCallbacks(reco, QueueCallbacks(onOpenArtist: (a) => opened = a));
      cb.onOpenArtist!('x');
      expect(opened, 'x');
      expect(cb.onRecommendationsSeen, isNotNull);

      cb.onSimilar!(lib.ids[4]);
      await Future<void>.delayed(const Duration(milliseconds: 50));
      await h.settle();
      expect(h.currentTrackId, lib.ids[4]);
      expect(h.service.snapshot.source, QueueSourceMode.recommendations);

      final custom = recoQueueCallbacks(reco, QueueCallbacks(onSimilar: (_) => opened = 'custom'));
      custom.onSimilar!(1);
      expect(opened, 'custom');
    });

    test('start accepts a ContextService; dispose detaches the hooks and is idempotent', () async {
      h = Harness();
      lib = RecoLibrary(h);
      await lib.seed(5);
      settings = AppSettings(h.db);
      h.start();
      reco = await RecoIntegration.start(
        db: h.db,
        settings: settings,
        playback: h.service,
        context: ContextService(clock: h.clock, calendar: CalendarProvider()),
        language: 'ru',
        preferNative: false,
      );
      await reco.startWave(lib.ids[0]);
      await h.settle();
      expect(recTracks(), hasLength(4));
      expect(h.service.externalRecommendations, isTrue);

      await reco.dispose();
      await reco.dispose();
      expect(h.service.externalRecommendations, isFalse);
      expect(h.service.sourceHintOf, isNull);
      expect(h.service.onPlayRecorded, isNull);
      expect(reco.snapshot, isNull);
    });
  });
}
