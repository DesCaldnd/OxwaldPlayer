import 'dart:math';

import 'package:oxwald_core/oxwald_core.dart';
import 'package:oxwald_player/oxwald_player.dart';
import 'package:oxwald_reco/oxwald_reco.dart';
import 'package:test/test.dart';

import 'helpers.dart';

const _zero = ScoreComponents(sim: 0, taste: 0, ctx: 0, like: 0, recent: 0, skip: 0, fresh: 0, contextWeight: 0);

/// Deterministic generator: ids `1000·|seeds| + k` (k = 0, 1, …) skipping
/// [GenerateRequest.exclude], so the seed count is readable from the ids.
/// Every id divisible by 3 is «new for you», by 5 «long not heard».
class FakeGenerator {
  FakeGenerator({this.limit = 900});

  /// Largest k produced (models a small library).
  int limit;
  final calls = <GenerateRequest>[];

  /// Extra ids prepended to every answer (to test filtering).
  List<int> junk = const [];

  List<Recommendation> call(GenerateRequest r) {
    calls.add(r);
    final out = <Recommendation>[for (final id in junk) _rec(id)];
    for (var k = 0; k <= limit && out.length < r.count + junk.length; k++) {
      final id = 1000 * r.seeds.length + k;
      if (!r.exclude.contains(id)) out.add(_rec(id));
    }
    return out;
  }

  static Recommendation _rec(int id) => Recommendation(
    trackId: id,
    score: 1,
    hint: id % 3 == 0 ? RecoHint.newForYou : (id % 5 == 0 ? RecoHint.longNotHeard : RecoHint.none),
    components: _zero,
  );
}

QueueTrack qt(int id) => QueueTrack(id, artistKey: 'a$id');

List<int> trackIds(Iterable<QueueItem> items) => [for (final i in items) i.trackId];
List<int> uidsOf(Iterable<QueueItem> items) => [for (final i in items) i.uid];

class Rig {
  Rig({
    int limit = 900,
    Set<int> recent = const {},
    TrackVectors? session,
    NoveltyBandit? bandit,
    QueueState? initial,
    Map<int, RecoHint> hints = const {},
  }) : gen = FakeGenerator(limit: limit) {
    q = QueueController(random: Random(7), initial: initial);
    dq = DynamicQueue(
      queue: q,
      generate: gen.call,
      trackOf: qt,
      recentlyPlayed: () => recent,
      sessionVector: () => session,
      bandit: bandit,
      hints: hints,
    );
  }

  final FakeGenerator gen;
  late final QueueController q;
  late final DynamicQueue dq;

  QueueState get s => q.state;
  List<QueueItem> get generated => q.sections.recommendations;
  List<QueueItem> get allGenerated => [
    for (final i in s.items)
      if (i.isRecommendation) i,
  ];
  GenerateRequest get last => gen.calls.last;
}

void main() {
  group('§8.1.1 start', () {
    test('started track is the only seed; 20 generated ahead', () {
      final r = Rig(recent: {77});
      r.dq.start(qt(1), sourceLabel: 'Recs');
      expect(r.gen.calls, hasLength(1));
      expect(r.last.reason, GenerateReason.start);
      expect(r.last.seeds, [1]);
      expect(r.last.count, 20);
      expect(r.last.exclude, {1, 77});
      expect(r.last.sessionVector, isNull);
      expect(r.last.recentArtists, ['a1']);
      expect(r.s.current!.trackId, 1);
      expect(r.s.source, QueueSourceMode.recommendations);
      expect(r.s.seeds, [1]);
      expect(r.dq.seeds, [1]);
      expect(trackIds(r.generated), List.generate(20, (k) => 1000 + k));
      expect(r.last.toString(), contains('start'));
    });

    test('switching the source on seeds from the current track', () {
      final r = Rig();
      r.q.setQueue([qt(1), qt(2), qt(3)], startIndex: 1);
      expect(r.gen.calls, isEmpty, reason: 'normal source');
      r.q.setSourceMode(QueueSourceMode.recommendations);
      expect(r.last.seeds, [2]);
      expect(r.last.exclude, {1, 2, 3});
      expect(trackIds(r.s.items).sublist(0, 3), [1, 2, 3]);
      expect(r.generated, hasLength(20));
      // Off drops generated items; on again starts a new session.
      r.q.setSourceMode(QueueSourceMode.normal);
      expect(r.generated, isEmpty);
      r.q.next(); // 3
      r.q.setSourceMode(QueueSourceMode.recommendations);
      expect(r.last.reason, GenerateReason.start);
      expect(r.dq.seeds, [3]);
    });

    test('setQueue while recommendations are on starts a new session', () {
      final r = Rig()..dq.start(qt(1));
      r.q.playNext([qt(2)]);
      expect(r.dq.seeds, [1, 2]);
      r.q.setQueue([qt(5), qt(6)]);
      expect(r.last.reason, GenerateReason.start);
      expect(r.dq.seeds, [5]);
      expect(r.dq.seenUids, isEmpty);
      expect(trackIds(r.s.items).sublist(0, 2), [5, 6]);
      expect(r.generated.first.trackId, 1000);
    });

    test('empty queue in recommendations mode does nothing', () {
      final r = Rig();
      r.q.setSourceMode(QueueSourceMode.recommendations);
      expect(r.gen.calls, isEmpty);
    });
  });

  group('§14.3 acceptance', () {
    test('three seeds before the queue is seen; opened → visible unchanged', () {
      final r = Rig()..dq.start(qt(1));
      // Added two more without opening the queue.
      r.q.playNext([qt(2)]);
      r.q.addToEnd([qt(3)]);
      expect(r.dq.seeds, [1, 2, 3]);
      expect(r.last.seeds, [1, 2, 3]);
      expect(trackIds(r.generated), List.generate(20, (k) => 3000 + k), reason: 'rebuilt from three seeds');
      expect(trackIds(r.q.sections.addedByYou), [2, 3]);
      // Opened the queue: 10 generated rows were on screen for 1 s.
      final firstGen = r.s.active.indexWhere((i) => i.isRecommendation);
      r.dq.markSeen(firstGen + 9);
      final visible = r.generated.sublist(0, 10);
      r.q.playNext([qt(4)]);
      expect(r.dq.seeds, [1, 2, 3, 4]);
      expect(r.generated.sublist(0, 10), visible, reason: 'visible tracks unchanged (same uids)');
      expect(trackIds(r.generated.sublist(10)), everyElement(greaterThanOrEqualTo(4000)));
      expect(r.generated, hasLength(20));
      expect(r.last.exclude, containsAll([1, 2, 3, 4, ...trackIds(visible)]));
      expect(r.last.count, 10);
      expect(trackIds(r.q.sections.addedByYou), [2, 3, 4]);
    });
  });

  group('§8.1.2 seeds before seen', () {
    test('each added track is a seed and the whole generated part is rebuilt', () {
      final r = Rig()..dq.start(qt(1));
      final before = uidsOf(r.generated);
      r.q.addToEnd([qt(2), qt(3)]);
      expect(r.dq.seeds, [1, 2, 3]);
      expect(r.last.reason, GenerateReason.rebuild);
      expect(uidsOf(r.generated).toSet().intersection(before.toSet()), {
        before.first,
      }, reason: 'the item that was next before the insert is kept');
      expect(r.s.seeds, [1, 2, 3]);
      // Re-adding a seed track does not duplicate it.
      r.q.addToEnd([qt(2)]);
      expect(r.dq.seeds, [1, 2, 3]);
      // Excluded: everything in the queue except the replaced tail.
      expect(r.last.exclude, {1, 2, 3});
    });

    test('undo of a removed manual item is not a new seed', () {
      final r = Rig()..dq.start(qt(1));
      final added = r.q.addToEnd([qt(2)]);
      final calls = r.gen.calls.length;
      final token = r.q.remove(added.single.uid)!;
      r.q.undo(token);
      expect(r.gen.calls, hasLength(calls));
      expect(r.dq.seeds, [1, 2]);
    });
  });

  group('§8.1.3 seen', () {
    test('markSeenUid fixes generated items up to it', () {
      final r = Rig()..dq.start(qt(1));
      final g = r.generated;
      expect(r.dq.markSeenUid(g[4].uid), isTrue);
      expect(r.dq.markSeenUid(-5), isFalse);
      expect(r.dq.seenUids, uidsOf(g.sublist(0, 5)).toSet());
      r.q.addToEnd([qt(2)]);
      expect(r.generated.sublist(0, 5), g.sublist(0, 5));
      expect(r.last.count, 15);
    });

    test('everything seen: adds update seeds, nothing is rebuilt', () {
      final r = Rig()..dq.start(qt(1));
      final g = r.generated;
      r.dq.markSeen(1000); // clamps
      r.q.addToEnd([qt(2)]);
      expect(r.gen.calls, hasLength(1), reason: 'no unseen tail, 20 still ahead');
      expect(r.generated, g);
      expect(r.dq.seeds, [1, 2]);
    });

    test('"show once" in hidden mode counts as seen (controller seenUntil)', () {
      final r = Rig()..dq.start(qt(1));
      final g = r.generated;
      r.q.setHidden(true);
      r.q.revealOnce();
      r.q.playNext([qt(2)]);
      expect(r.generated, g);
      expect(r.dq.seenUids, uidsOf(g).toSet());
    });
  });

  group('§8.1.4 current and next are fixed', () {
    test('a generated current and next item survive a rebuild', () {
      final r = Rig()..dq.start(qt(1));
      r.q.next(); // current = 1000, next = 1001
      final cur = r.s.current!;
      final next = r.s.upcoming.first;
      r.q.addToEnd([qt(2)]);
      expect(r.s.current, cur);
      expect(r.s.upcoming.first.trackId, 2, reason: '"Add to end" goes before all generated items');
      expect(r.s.upcoming[1], next, reason: 'the former next stays fixed');
      expect(r.last.seeds, [1, 2]);
      expect(trackIds(r.generated.skip(1)), everyElement(greaterThanOrEqualTo(2000)));
      expect(r.generated, hasLength(20));
      expect(r.last.count, 19);
      // Another add: now the manual item was next; 1001 is no longer fixed.
      r.q.addToEnd([qt(3)]);
      expect(r.s.upcoming.first.trackId, 2);
      expect(trackIds(r.generated), everyElement(greaterThanOrEqualTo(3000)));
    });

    test('playNext makes the manual item the fixed next', () {
      final r = Rig()..dq.start(qt(1));
      r.q.playNext([qt(2)]);
      expect(trackIds(r.s.active).sublist(0, 2), [1, 2]);
      expect(r.generated, hasLength(20));
    });
  });

  group('§8.1.5 refill', () {
    test('fewer than 5 ahead: 20 more from the same seeds + session vector', () {
      final session = TrackVectors.of([1, 0], [0, 1]);
      final r = Rig(recent: {500}, session: session)..dq.start(qt(1));
      r.q.addToEnd([qt(2)]);
      final gen0 = uidsOf(r.generated);
      for (var i = 0; i < 16; i++) {
        r.q.next(); // 2, then generated
      }
      expect(r.gen.calls.where((c) => c.reason == GenerateReason.extend), isEmpty, reason: '5 left');
      r.q.next(); // 4 left
      final ext = r.last;
      expect(ext.reason, GenerateReason.extend);
      expect(ext.seeds, [1, 2]);
      expect(ext.count, 20);
      expect(ext.sessionVector, same(session));
      expect(ext.exclude, {500, ...trackIds(r.s.items.take(22))});
      expect(uidsOf(r.allGenerated).sublist(0, 20), gen0, reason: 'appended, nothing replaced');
      expect(r.allGenerated, hasLength(40));
      expect(r.s.upcoming.where((i) => i.isRecommendation), hasLength(24));
      expect(ext.recentArtists, hasLength(10));
      expect(ext.recentArtists.last, 'a${r.s.items[21].trackId}');
    });

    test('small library: partial batches, awaiting more resumes, empty answers do not loop', () {
      final r = Rig(limit: 5)..dq.start(qt(1));
      expect(r.allGenerated, hasLength(6)); // 1000..1005
      final calls = r.gen.calls.length;
      r.q.next();
      r.q.next(); // 4 ahead → extend → nothing new
      expect(r.gen.calls.length, calls + 1);
      expect(r.allGenerated, hasLength(6));
      r.gen.limit = 7;
      r.q.next(); // 3 ahead → 1006, 1007
      expect(trackIds(r.allGenerated).sublist(6), [1006, 1007]);
      while (r.q.next() == AdvanceOutcome.advanced) {}
      expect(r.s.status, QueueStatus.awaitingMore);
      r.gen.limit = 8;
      // The player retries at the end: the awaiting state triggers a refill.
      expect(r.q.onTrackCompleted(), AdvanceOutcome.awaitingMore);
      expect(r.q.next(), AdvanceOutcome.advanced);
      expect(r.s.current!.trackId, 1008);
    });

    test('rebuild with an empty answer keeps the current tail', () {
      final r = Rig()..dq.start(qt(1));
      final g = r.generated;
      r.gen.limit = -1;
      r.q.addToEnd([qt(2)]);
      expect(r.generated, g);
    });
  });

  group('§8.1.6 manual items', () {
    test('stay in "Added by you" and are never displaced', () {
      final r = Rig()..dq.start(qt(1));
      r.q.playNext([qt(2)]);
      r.dq.markSeen(5);
      r.q.addToEnd([qt(3)]);
      r.q.playNext([qt(4)]);
      expect(trackIds(r.q.sections.addedByYou), [2, 3, 4]);
      expect(r.s.active.where((i) => i.isManual).every((i) => r.dq.hintFor(i.uid) == null), isTrue);
      expect(r.dq.hintFor(r.s.current!.uid), isNull);
      for (var i = 0; i < 3; i++) {
        r.q.next();
      }
      expect(r.s.current!.trackId, 4);
      expect(r.s.upcoming.every((i) => i.isRecommendation), isTrue);
    });
  });

  group('§8.1.7 shuffle', () {
    test('only the formed recommendations are shuffled; hints follow uids', () {
      final r = Rig()..dq.start(qt(1));
      r.q.addToEnd([qt(2), qt(3)]);
      final g = r.generated;
      final hints = {for (final i in g) i.uid: r.dq.hintFor(i.uid)};
      final calls = r.gen.calls.length;
      r.q.toggleShuffle();
      expect(r.gen.calls, hasLength(calls), reason: 'no regeneration');
      final sh = r.s.shuffled!;
      expect(sh.first.trackId, 1);
      expect(trackIds(sh.sublist(1, 3)).toSet(), {2, 3});
      expect(uidsOf(sh.sublist(3)).toSet(), uidsOf(g).toSet());
      expect(uidsOf(sh.sublist(3)), isNot(uidsOf(g)));
      for (final i in sh.sublist(3)) {
        expect(r.dq.hintFor(i.uid), hints[i.uid]);
      }
      // Refill in shuffle mode appends in generation order.
      while (r.s.upcoming.where((i) => i.isRecommendation).length >= 5) {
        r.q.next();
      }
      expect(r.last.reason, GenerateReason.extend);
      final tail = r.s.shuffled!.sublist(r.s.shuffled!.length - 20);
      expect(trackIds(tail), [for (var k = 0; tail.length > k; k++) tail.first.trackId + k]);
    });
  });

  group('hints and bandit', () {
    PlayEvent ev(int track, EndReason reason, {bool withContext = true}) => PlayEvent(
      id: 'x$track',
      trackId: track,
      startedAt: nowMs,
      endedAt: nowMs + 1000,
      playedMs: reason == EndReason.completed ? 200000 : 1000,
      durationMs: 200000,
      endReason: reason,
      source: PlaySource.recommendations,
      context: withContext ? ctxEveningHome : null,
    );

    test('hintFor per uid; bandit gets reactions only for «new for you» items', () {
      final bandit = NoveltyBandit();
      final r = Rig(bandit: bandit)..dq.start(qt(1));
      final g = r.generated;
      final newItem = g.firstWhere((i) => i.trackId % 3 == 0);
      final oldItem = g.firstWhere((i) => i.trackId % 5 == 0 && i.trackId % 3 != 0);
      final plain = g.firstWhere((i) => i.trackId % 5 != 0 && i.trackId % 3 != 0);
      expect(r.dq.hintFor(newItem.uid), RecoHint.newForYou);
      expect(r.dq.hintFor(oldItem.uid), RecoHint.longNotHeard);
      expect(r.dq.hintFor(plain.uid), RecoHint.none);
      expect(r.dq.recommendationFor(newItem.uid)!.trackId, newItem.trackId);
      expect(r.dq.hints, hasLength(20));
      final key = noveltyContextKey(ctxEveningHome);
      expect(r.dq.recordPlay(oldItem.uid, ev(oldItem.trackId, EndReason.completed)), isFalse);
      expect(r.dq.recordPlay(r.s.current!.uid, ev(1, EndReason.completed)), isFalse);
      expect(bandit.posterior(key), bandit.priorPosterior);
      expect(r.dq.recordPlay(newItem.uid, ev(newItem.trackId, EndReason.completed)), isTrue);
      expect(bandit.posterior(key), bandit.priorPosterior.success());
      expect(r.dq.recordPlay(newItem.uid, ev(newItem.trackId, EndReason.next, withContext: false)), isFalse);
      // Replaced items lose their hints.
      r.q.addToEnd([qt(2)]);
      expect(r.dq.hintFor(newItem.uid), isNull);
      expect(r.dq.hints.keys.toSet(), uidsOf(r.generated).toSet());
    });

    test('no bandit: nothing recorded', () {
      final r = Rig()..dq.start(qt(1));
      final item = r.generated.firstWhere((i) => i.trackId % 3 == 0);
      expect(r.dq.recordPlay(item.uid, ev(item.trackId, EndReason.completed)), isFalse);
    });
  });

  group('generator output filtering', () {
    test('drops excluded, seeds, duplicates; truncates to count', () {
      final r = Rig(recent: {42});
      r.gen.junk = [1, 42, 7, 7];
      r.dq.start(qt(1));
      expect(trackIds(r.generated).first, 7);
      expect(trackIds(r.generated).where((id) => id == 7), hasLength(1));
      expect(r.generated, hasLength(20));
      expect(trackIds(r.generated), isNot(contains(42)));
    });

    test('default trackOf has no artist', () {
      final q = QueueController(random: Random(1));
      final gen = FakeGenerator();
      final dq = DynamicQueue(queue: q, generate: gen.call);
      dq.start(const QueueTrack(1));
      expect(q.sections.recommendations.every((i) => i.artistKey == null), isTrue);
      expect(gen.calls.single.recentArtists, isEmpty);
      expect(gen.calls.single.exclude, {1});
    });
  });

  group('restore and lifecycle', () {
    QueueState snapshot({List<int> seeds = const [9]}) {
      final q = QueueController(random: Random(1));
      final dq = DynamicQueue(queue: q, generate: FakeGenerator().call, trackOf: qt);
      dq.start(qt(9));
      q.next();
      dq.dispose();
      final s = q.state;
      return QueueState(
        items: s.items,
        currentIndex: s.currentIndex,
        source: s.source,
        seeds: seeds,
        seenUntil: 5,
        nextUid: s.nextUid,
      );
    }

    test('adopts seeds, seen and hints of a restored snapshot without regenerating', () {
      final initial = snapshot(seeds: [9, 10]);
      final someUid = initial.items[3].uid;
      final r = Rig(initial: initial, hints: {someUid: RecoHint.newForYou});
      expect(r.gen.calls, isEmpty);
      expect(r.dq.seeds, [9, 10]);
      expect(r.dq.hintFor(someUid), RecoHint.newForYou);
      expect(r.dq.seenUids, uidsOf(initial.items.sublist(1, 6)).toSet());
      r.q.addToEnd([qt(11)]);
      expect(r.dq.seeds, [9, 10, 11]);
      expect(uidsOf(r.generated).sublist(0, 4), uidsOf(initial.items.sublist(2, 6)));
    });

    test('restore without seeds seeds from the current track; restore() later too', () {
      final r = Rig(initial: snapshot(seeds: const []));
      expect(r.dq.seeds, [1000]);
      r.q.restore(snapshot(seeds: [5]));
      expect(r.dq.seeds, [5]);
      expect(r.gen.calls, isEmpty);
    });

    test('dispose stops reacting', () {
      final r = Rig()..dq.start(qt(1));
      r.dq.dispose();
      r.dq.dispose();
      r.q.addToEnd([qt(2)]);
      expect(r.gen.calls, hasLength(1));
      expect(r.dq.seeds, [1]);
    });
  });

  group('session vector', () {
    test('mean of normalized embeddings of counted session plays', () {
      final vectors = {
        1: TrackVectors.of([2, 0], [0, 3], valence: 2, arousal: 4),
        2: TrackVectors.of([0, 5], [0, 0], valence: 6, arousal: 8),
      };
      final events = [
        play(1, nowMs),
        play(2, nowMs),
        play(3, nowMs), // no vectors
        play(1, nowMs, playedMs: 1000, endReason: EndReason.next), // not counted
      ];
      final v = sessionVectorOf(events, vectors)!;
      expect(v.mood, [0.5, 0.5]);
      expect(v.style, [0, 0.5]);
      expect(v.valence, 4);
      expect(v.arousal, 6);
      expect(sessionVectorOf([], vectors), isNull);
      expect(meanTrackVectors([]), isNull);
    });
  });
}
