import 'dart:math';

import 'package:oxwald_core/oxwald_core.dart';
import 'package:oxwald_player/oxwald_player.dart';
import 'package:test/test.dart';

List<QueueTrack> tracks(Iterable<int> ids, {String? Function(int id)? artist}) => [
  for (final id in ids) QueueTrack(id, artistKey: artist?.call(id) ?? 'artist$id'),
];

List<int> ids(List<QueueItem> list) => [for (final i in list) i.trackId];

QueueController make({int seed = 1, int threshold = 5, void Function(int)? needMore}) =>
    QueueController(random: Random(seed), recommendationThreshold: threshold, onNeedMore: needMore);

/// Structural invariants every state must satisfy.
void checkInvariants(QueueState s) {
  final uids = s.items.map((i) => i.uid).toList();
  expect(uids.toSet().length, uids.length, reason: 'unique uids');
  if (s.shuffled != null) {
    expect(s.shuffled!.length, s.items.length);
    expect(s.shuffled!.map((i) => i.uid).toSet(), uids.toSet());
    expect(s.order, QueueOrder.shuffle);
  } else {
    expect(s.order, QueueOrder.sequential);
  }
  if (s.items.isEmpty) {
    expect(s.currentIndex, -1);
  } else {
    expect(s.currentIndex, inInclusiveRange(0, s.active.length - 1));
  }
  for (final i in s.items) {
    expect(i.uid, lessThan(s.nextUid));
  }
}

void main() {
  group('basics', () {
    test('empty controller', () {
      final q = make();
      expect(q.state.isEmpty, isTrue);
      expect(q.state.current, isNull);
      expect(q.state.upcoming, isEmpty);
      expect(q.next(), AdvanceOutcome.empty);
      expect(q.onTrackCompleted(), AdvanceOutcome.empty);
      expect(q.previous(), isFalse);
      expect(q.jumpTo(1), isFalse);
      expect(q.sections.nowPlaying, isNull);
      expect(q.sections.history, isEmpty);
      expect(q.view.remainingCount, 0);
      expect(q.visibleNext, isNull);
      expect(q.remove(5), isNull);
      expect(q.clearUpcoming(), isNull);
      expect(q.move(3, 0), isFalse);
      expect(q.moveToStart([1]), isFalse);
      expect(q.playNext([]), isEmpty);
      expect(q.addToEnd([]), isEmpty);
      checkInvariants(q.state);
    });

    test('default Random works', () {
      final q = QueueController()
        ..setQueue(tracks([1, 2, 3]))
        ..toggleShuffle();
      checkInvariants(q.state);
    });

    test('setQueue starts at startIndex and walks sequentially', () {
      final q = make()..setQueue(tracks([1, 2, 3]), startIndex: 1, sourceLabel: 'Album X');
      expect(q.state.current!.trackId, 2);
      expect(q.state.sourceLabel, 'Album X');
      expect(q.state.items.every((i) => i.origin == QueueOrigin.source), isTrue);
      expect(q.next(), AdvanceOutcome.advanced);
      expect(q.state.current!.trackId, 3);
      expect(q.previous(), isTrue);
      expect(q.previous(), isTrue);
      expect(q.state.current!.trackId, 1);
      expect(q.previous(), isFalse);
      q.setQueue(tracks([7, 8]), startIndex: 99);
      expect(q.state.current!.trackId, 8);
      q.setQueue([]);
      expect(q.state.isEmpty, isTrue);
    });

    test('same track may appear twice with distinct uids', () {
      final q = make()..setQueue(tracks([1, 1, 2]));
      q.playNext(tracks([1]));
      expect(ids(q.state.items), [1, 1, 1, 2]);
      expect(q.state.items.map((i) => i.uid).toSet().length, 4);
    });

    test('listeners and stream receive every state', () async {
      final q = make();
      final seen = <QueueState>[];
      final streamed = <QueueState>[];
      void l(QueueState s) => seen.add(s);
      q.listen(l);
      final sub = q.changes.listen(streamed.add);
      q.setQueue(tracks([1, 2]));
      q.next();
      q.unlisten(l);
      q.setRepeat(RepeatMode.all);
      expect(seen.length, 2);
      expect(streamed.length, 3);
      expect(streamed.last.repeat, RepeatMode.all);
      await sub.cancel();
      await q.dispose();
      q.setRepeat(RepeatMode.off); // after dispose: no throw
    });

    test('jumpTo selects an item and clears ended', () {
      final q = make()..setQueue(tracks([1, 2, 3]));
      final uid = q.state.items[2].uid;
      expect(q.jumpTo(uid), isTrue);
      expect(q.onTrackCompleted(), AdvanceOutcome.ended);
      expect(q.state.status, QueueStatus.ended);
      expect(q.jumpTo(q.state.items[0].uid), isTrue);
      expect(q.state.status, QueueStatus.active);
      expect(q.state.seenUntil, 2);
    });
  });

  group('§6.1 repeat axis', () {
    test('repeat off: end of queue signals ended', () {
      final q = make()..setQueue(tracks([1, 2]));
      expect(q.onTrackCompleted(), AdvanceOutcome.advanced);
      expect(q.onTrackCompleted(), AdvanceOutcome.ended);
      expect(q.state.status, QueueStatus.ended);
      expect(q.state.current!.trackId, 2);
      expect(q.next(), AdvanceOutcome.ended);
      expect(q.previous(), isTrue);
      expect(q.state.status, QueueStatus.active);
    });

    test('repeat all: start over', () {
      final q = make()
        ..setQueue(tracks([1, 2]))
        ..setRepeat(RepeatMode.all);
      q.next();
      expect(q.onTrackCompleted(), AdvanceOutcome.restarted);
      expect(q.state.current!.trackId, 1);
      expect(q.state.seenUntil, 0);
    });

    test('repeat one has priority on track end, explicit next advances', () {
      final q = make()
        ..setQueue(tracks([1, 2]))
        ..setRepeat(RepeatMode.one);
      expect(q.onTrackCompleted(), AdvanceOutcome.repeatedOne);
      expect(q.state.current!.trackId, 1);
      expect(q.next(), AdvanceOutcome.advanced);
      expect(q.state.current!.trackId, 2);
      expect(q.onTrackCompleted(), AdvanceOutcome.repeatedOne);
      expect(q.next(), AdvanceOutcome.restarted);
      expect(q.state.current!.trackId, 1);
    });

    test('all combinations of axes are valid', () {
      for (final r in RepeatMode.values) {
        for (final o in QueueOrder.values) {
          for (final s in QueueSourceMode.values) {
            final q = make(seed: r.index * 9 + o.index * 3 + s.index)
              ..setQueue(tracks(List.generate(6, (i) => i + 1)))
              ..setRepeat(r)
              ..setOrder(o)
              ..setSourceMode(s);
            for (var k = 0; k < 20; k++) {
              q.onTrackCompleted();
              checkInvariants(q.state);
              q.next();
              checkInvariants(q.state);
            }
            expect(q.state.repeat, r);
            expect(q.state.order, o);
            expect(q.state.source, s);
          }
        }
      }
    });
  });

  group('§6.1 recommendations source', () {
    test('needMore fired when few generated items remain; end awaits more', () {
      final calls = <int>[];
      final q = make(threshold: 3, needMore: calls.add)..setQueue(tracks([1, 2]));
      expect(calls, isEmpty);
      q.setSourceMode(QueueSourceMode.recommendations);
      expect(calls, [0]);
      q.setSourceMode(QueueSourceMode.recommendations); // no-op
      expect(calls, [0]);
      q.appendRecommendations(tracks([100, 101, 102, 103]));
      expect(calls, [0], reason: '4 >= 3 remaining');
      expect(q.sections.recommendations.map((i) => i.trackId), [100, 101, 102, 103]);
      expect(q.sections.nextFrom.map((i) => i.trackId), [2]);
      q.next(); // 2
      q.next(); // 100 -> 3 remain
      expect(calls, [0]);
      q.next(); // 101 -> 2 remain
      expect(calls, [0, 2]);
      q.next(); // 102: pending, not re-fired
      expect(calls, [0, 2]);
      q.next(); // 103
      expect(q.onTrackCompleted(), AdvanceOutcome.awaitingMore);
      expect(q.state.status, QueueStatus.awaitingMore);
      expect(calls, [0, 2]);
      q.appendRecommendations(tracks([104]));
      expect(calls, [0, 2, 1]);
      expect(q.next(), AdvanceOutcome.advanced);
      expect(q.state.current!.trackId, 104);
      expect(q.next(), AdvanceOutcome.awaitingMore);
      expect(calls, [0, 2, 1], reason: 'still pending until the generator appends');
    });

    test('recommendations end beats repeat-all', () {
      final q = make()
        ..setQueue(tracks([1]))
        ..setRepeat(RepeatMode.all)
        ..setSourceMode(QueueSourceMode.recommendations);
      expect(q.onTrackCompleted(), AdvanceOutcome.awaitingMore);
    });

    test('turning recommendations off drops upcoming generated items', () {
      final q = make()
        ..setQueue(tracks([1, 2]))
        ..setSourceMode(QueueSourceMode.recommendations)
        ..appendRecommendations(tracks([100, 101]));
      q.next();
      q.next(); // 100 current
      q.setSourceMode(QueueSourceMode.normal);
      expect(ids(q.state.items), [1, 2, 100]);
      expect(q.state.current!.trackId, 100);
      q.setSourceMode(QueueSourceMode.recommendations);
      q.next();
      expect(q.state.status, QueueStatus.awaitingMore);
      q.setSourceMode(QueueSourceMode.normal);
      expect(q.state.status, QueueStatus.ended);
      // Recommendation items not trailing are shown in "Next from".
      expect(q.sections.recommendations, isEmpty);
    });

    test('appendRecommendations into an empty queue sets current', () {
      final q = make()..setSourceMode(QueueSourceMode.recommendations);
      q.appendRecommendations([]);
      expect(q.state.current, isNull);
      q.appendRecommendations(tracks([5, 6]));
      expect(q.state.current!.trackId, 5);
    });

    test('recommendations are appended to both lists in shuffle and kept last', () {
      final q = make()
        ..setQueue(tracks([1, 2, 3, 4]))
        ..setSourceMode(QueueSourceMode.recommendations)
        ..appendRecommendations(tracks([100]))
        ..toggleShuffle();
      expect(q.state.shuffled!.last.trackId, 100);
      q.appendRecommendations(tracks([101]));
      expect(q.state.shuffled!.last.trackId, 101);
      expect(q.state.items.last.trackId, 101);
      q.addToEnd(tracks([50]));
      expect(ids(q.state.shuffled!).sublist(4), [50, 100, 101]);
      expect(ids(q.state.items).sublist(4), [50, 100, 101]);
      expect(q.snapshotTrackIds().length, 5);
      expect(q.snapshotTrackIds(includeRecommendations: true).length, 7);
    });

    test('replaceRecommendations swaps only upcoming generated items, atomically', () {
      final calls = <int>[];
      final q = make(threshold: 2, needMore: calls.add)
        ..setQueue(tracks([1, 2]))
        ..setSourceMode(QueueSourceMode.recommendations)
        ..appendRecommendations(tracks([100, 101, 102, 103]));
      q.next(); // 2
      q.next(); // 100 current
      final rec = {for (final i in q.state.items) i.trackId: i.uid};
      final states = <QueueState>[];
      q.listen(states.add);
      final rev = q.revision;
      final added = q.replaceRecommendations([
        rec[100]!,
        rec[102]!,
        rec[103]!,
        q.state.items.first.uid,
        999,
      ], tracks([200, 201]));
      expect(ids(added), [200, 201]);
      expect(ids(q.state.items), [1, 2, 100, 101, 200, 201], reason: 'current and source items are kept');
      expect(q.state.current!.trackId, 100);
      expect(q.revision, rev + 1);
      expect(states, hasLength(1));
      expect(added.every((i) => i.isRecommendation), isTrue);
      checkInvariants(q.state);
    });

    test('replaceRecommendations in shuffle mode updates both lists', () {
      final q = make()
        ..setQueue(tracks([1, 2, 3]))
        ..setSourceMode(QueueSourceMode.recommendations)
        ..appendRecommendations(tracks([100, 101]))
        ..toggleShuffle();
      final uid101 = q.state.items.last.uid;
      q.replaceRecommendations([uid101], tracks([300]));
      expect(ids(q.state.items), [1, 2, 3, 100, 300]);
      expect(q.state.shuffled!.last.trackId, 300);
      expect(q.state.shuffled!.map((i) => i.trackId), isNot(contains(101)));
      checkInvariants(q.state);
    });

    test('shuffle with recommendations shuffles only the formed generated items, kept last', () {
      final q = make(seed: 3)
        ..setQueue(tracks([1, 2, 3, 4]))
        ..setSourceMode(QueueSourceMode.recommendations)
        ..appendRecommendations(tracks(List.generate(10, (i) => 100 + i)))
        ..toggleShuffle();
      final sh = ids(q.state.shuffled!);
      expect(sh.first, 1);
      expect(sh.sublist(1, 4).toSet(), {2, 3, 4});
      expect(sh.sublist(4).toSet(), {for (var i = 0; i < 10; i++) 100 + i});
      expect(sh.sublist(4), isNot(List.generate(10, (i) => 100 + i)), reason: 'generated items are shuffled');
      expect(ids(q.state.items).sublist(4), List.generate(10, (i) => 100 + i), reason: 'original order untouched');
      q.appendRecommendations(tracks([200, 201]));
      expect(ids(q.state.shuffled!).sublist(14), [200, 201], reason: 'later items are appended in order');
      // Only recommendations after the current item: shuffled after it.
      final r = make(seed: 2)
        ..setSourceMode(QueueSourceMode.recommendations)
        ..appendRecommendations(tracks([10, 11, 12, 13]))
        ..toggleShuffle();
      expect(ids(r.state.shuffled!).first, 10);
      expect(ids(r.state.shuffled!).toSet(), {10, 11, 12, 13});
      checkInvariants(q.state);
      checkInvariants(r.state);
    });
  });

  group('§6.2 shuffle', () {
    test('turning shuffle on: current first, rest shuffled, original untouched', () {
      final q = make()..setQueue(tracks(List.generate(20, (i) => i + 1)), startIndex: 7);
      final original = List.of(q.state.items);
      q.setOrder(QueueOrder.shuffle);
      q.setOrder(QueueOrder.shuffle); // no-op
      final s = q.state;
      expect(s.order, QueueOrder.shuffle);
      expect(s.items, original);
      expect(s.shuffled!.first.trackId, 8);
      expect(s.currentIndex, 0);
      expect(s.shuffled!.toSet(), original.toSet());
      expect(ids(s.shuffled!), isNot(ids(original)));
      checkInvariants(s);
    });

    test('turning shuffle off returns to original order at current track', () {
      final q = make()
        ..setQueue(tracks(List.generate(10, (i) => i + 1)))
        ..toggleShuffle();
      q.next();
      q.next();
      final playing = q.state.current!;
      q.toggleShuffle();
      expect(q.state.shuffled, isNull);
      expect(ids(q.state.items), List.generate(10, (i) => i + 1));
      expect(q.state.current, playing);
      expect(q.state.currentIndex, playing.trackId - 1);
    });

    test('reordering in the copy changes only the copy', () {
      final q = make()
        ..setQueue(tracks(List.generate(8, (i) => i + 1)))
        ..toggleShuffle();
      final original = List.of(q.state.items);
      final last = q.state.shuffled!.last;
      expect(q.move(last.uid, 1), isTrue);
      expect(q.state.shuffled![1], last);
      expect(q.state.items, original);
      expect(q.moveToEnd([q.state.shuffled![1].uid]), isTrue);
      expect(q.state.items, original);
    });

    test('play next / add to end in shuffle add to both lists', () {
      final q = make()
        ..setQueue(tracks([1, 2, 3, 4, 5]), startIndex: 2)
        ..toggleShuffle();
      final pn = q.playNext(tracks([50])).single;
      expect(q.state.shuffled![1], pn);
      final origIdx = q.state.items.indexOf(pn);
      expect(q.state.items[origIdx - 1].trackId, 3, reason: 'after current in original');
      final pn2 = q.playNext(tracks([51])).single;
      expect(q.state.shuffled![2], pn2, reason: 'appended to end of manual block');
      expect(q.state.items.indexOf(pn2), origIdx + 1);
      final end = q.addToEnd(tracks([60])).single;
      expect(q.state.shuffled!.last, end);
      expect(q.state.items.last, end);
      checkInvariants(q.state);
    });

    test('removing in the copy removes from original too', () {
      final q = make()
        ..setQueue(tracks([1, 2, 3, 4, 5]))
        ..toggleShuffle();
      final victim = q.state.shuffled![3];
      q.remove(victim.uid);
      expect(q.state.items.contains(victim), isFalse);
      expect(q.state.shuffled!.contains(victim), isFalse);
      checkInvariants(q.state);
    });

    test('reshuffle keeps current first and turns shuffle on', () {
      final q = make()..setQueue(tracks(List.generate(12, (i) => i + 1)), startIndex: 4);
      q.reshuffle();
      expect(q.state.order, QueueOrder.shuffle);
      final first = ids(q.state.shuffled!);
      q.next();
      final cur = q.state.current!;
      q.reshuffle();
      expect(q.state.shuffled!.first, cur);
      expect(ids(q.state.shuffled!), isNot(first));
      expect(q.state.currentIndex, 0);
    });

    test('shuffle on empty queue and setQueue while shuffled', () {
      final q = make()..toggleShuffle();
      expect(q.state.shuffled, isEmpty);
      q.setQueue(tracks([1, 2, 3, 4]), startIndex: 2);
      expect(q.state.shuffled!.first.trackId, 3);
      q.setQueue([]);
      expect(q.state.shuffled, isEmpty);
      expect(q.state.order, QueueOrder.shuffle);
    });

    test('shuffle avoids same artist consecutively', () {
      String artistOf(int id) => 'a${id % 3}';
      for (var seed = 0; seed < 200; seed++) {
        final q = make(seed: seed)..setQueue(tracks(List.generate(12, (i) => i), artist: artistOf));
        q.toggleShuffle();
        final s = q.state.shuffled!;
        for (var i = 1; i < s.length; i++) {
          expect(s[i].artistKey, isNot(s[i - 1].artistKey), reason: 'seed $seed');
        }
      }
    });

    test('fuzz: repeat-all passes are honest permutations', () {
      for (var seed = 0; seed < 300; seed++) {
        final r = Random(seed);
        final n = 1 + r.nextInt(15);
        final artists = 1 + r.nextInt(5);
        final q = make(seed: seed)
          ..setQueue(
            tracks(List.generate(n, (i) => i), artist: (id) => r.nextInt(5) == 0 ? null : 'a${id % artists}'),
            startIndex: r.nextInt(n),
          )
          ..setRepeat(RepeatMode.all)
          ..toggleShuffle();
        final all = q.state.items.map((i) => i.uid).toSet();
        // Feasibility of a clash-free pass (no previous-artist constraint).
        final counts = <String, int>{};
        for (final i in q.state.items) {
          if (i.artistKey != null) counts[i.artistKey!] = (counts[i.artistKey!] ?? 0) + 1;
        }
        final m = counts.values.fold(0, max);
        final arrangeable = m * 2 <= n; // with slack for the boundary constraint
        List<QueueItem> pass = List.of(q.state.shuffled!);
        for (var p = 0; p < 6; p++) {
          expect(pass.map((i) => i.uid).toSet(), all, reason: 'seed $seed pass $p');
          expect(pass.length, n);
          if (arrangeable) {
            for (var i = 1; i < n; i++) {
              final a = pass[i].artistKey;
              expect(a == null || a != pass[i - 1].artistKey, isTrue, reason: 'seed $seed pass $p: $pass');
            }
          }
          for (var k = 0; k < n - 1; k++) {
            expect(q.onTrackCompleted(), AdvanceOutcome.advanced);
          }
          final last = q.state.current!;
          expect(q.onTrackCompleted(), AdvanceOutcome.restarted);
          final nextPass = List.of(q.state.shuffled!);
          expect(q.state.currentIndex, 0);
          if (n > 1) {
            expect(nextPass.first.uid, isNot(last.uid), reason: 'seed $seed');
            if (arrangeable && last.artistKey != null) {
              expect(nextPass.first.artistKey, isNot(last.artistKey), reason: 'seed $seed boundary');
            }
          }
          expect(q.state.items.map((i) => i.uid).toList(), isNot(isEmpty));
          pass = nextPass;
        }
      }
    });
  });

  group('§6.4 management', () {
    test('play next forms an "Added by you" block after current', () {
      final q = make()..setQueue(tracks([1, 2, 3, 4]), sourceLabel: 'Mix');
      q.playNext(tracks([10]));
      q.playNext(tracks([11, 12]));
      expect(ids(q.state.items), [1, 10, 11, 12, 2, 3, 4]);
      final s = q.sections;
      expect(s.nowPlaying!.trackId, 1);
      expect(ids(s.addedByYou), [10, 11, 12]);
      expect(s.nextFromLabel, 'Mix');
      expect(ids(s.nextFrom), [2, 3, 4]);
      expect(s.recommendations, isEmpty);
      q.next(); // 10 now playing; block shrinks
      expect(ids(q.sections.addedByYou), [11, 12]);
      expect(ids(q.sections.history), [1]);
      q.playNext(tracks([13]));
      expect(ids(q.state.items), [1, 10, 11, 12, 13, 2, 3, 4]);
    });

    test('add to end appends manual item at the end', () {
      final q = make()..setQueue(tracks([1, 2]));
      final it = q.addToEnd(tracks([9])).single;
      expect(it.origin, QueueOrigin.manual);
      expect(ids(q.state.items), [1, 2, 9]);
      expect(ids(q.sections.nextFrom), [2, 9]);
    });

    test('playNext / addToEnd into an empty queue set current', () {
      final q = make()..playNext(tracks([1]));
      expect(q.state.current!.trackId, 1);
      final q2 = make()..addToEnd(tracks([2, 3]));
      expect(q2.state.current!.trackId, 2);
      final q3 = make()
        ..toggleShuffle()
        ..addToEnd(tracks([4, 5]));
      expect(q3.state.current!.trackId, 4);
      checkInvariants(q3.state);
    });

    test('move clamps target index and keeps current uid', () {
      final q = make()..setQueue(tracks([1, 2, 3, 4]));
      final cur = q.state.current!;
      q.move(q.state.items[3].uid, -5);
      expect(ids(q.state.items), [4, 1, 2, 3]);
      expect(q.state.current, cur);
      expect(q.state.currentIndex, 1);
      q.move(q.state.items[0].uid, 100);
      expect(ids(q.state.items), [1, 2, 3, 4]);
      expect(q.move(999, 0), isFalse);
    });

    test('remove + undo restores exact positions in both lists', () {
      final q = make()
        ..setQueue(tracks(List.generate(10, (i) => i + 1)))
        ..toggleShuffle();
      final before = q.state;
      final victims = [before.shuffled![3].uid, before.shuffled![7].uid, before.shuffled![5].uid];
      final token = q.removeAll(victims)!;
      expect(token.count, 3);
      expect(q.state.items.length, 7);
      expect(q.undo(token), 3);
      expect(q.state.items, before.items);
      expect(q.state.shuffled, before.shuffled);
      expect(q.undo(token), 0, reason: 'already restored');
    });

    test('remove ignores current item and unknown uids', () {
      final q = make()..setQueue(tracks([1, 2]));
      expect(q.remove(q.state.current!.uid), isNull);
      expect(q.removeAll([12345]), isNull);
    });

    test('undo after removal in sequential then shuffle on', () {
      final q = make()..setQueue(tracks([1, 2, 3, 4]));
      final token = q.remove(q.state.items[2].uid)!;
      q.toggleShuffle();
      q.undo(token);
      expect(ids(q.state.items), [1, 2, 3, 4]);
      expect(q.state.shuffled![1].trackId, 3, reason: 'right after current');
      checkInvariants(q.state);
    });

    test('undo into a replaced empty queue picks a current item', () {
      final q = make()..setQueue(tracks([1, 2, 3]));
      final token = q.clearUpcoming()!;
      q.setQueue([]);
      expect(q.undo(token), 2);
      expect(q.state.current!.trackId, 2);
      expect(q.state.status, QueueStatus.active);
    });

    test('undo with positions beyond a shrunk queue clamps', () {
      final q = make()
        ..setQueue(tracks(List.generate(6, (i) => i + 1)))
        ..toggleShuffle();
      final token = q.remove(q.state.shuffled!.last.uid)!;
      q.clearUpcoming();
      q.undo(token);
      checkInvariants(q.state);
      expect(q.state.items.length, 2);
    });

    test('multi-select move to start / end', () {
      final q = make()..setQueue(tracks([1, 2, 3, 4, 5, 6]));
      final u = {for (final i in q.state.items) i.trackId: i.uid};
      expect(q.moveToStart([u[5]!, u[3]!, u[1]!]), isTrue); // current ignored
      expect(ids(q.state.items), [1, 3, 5, 2, 4, 6]);
      expect(q.moveToEnd([u[3]!, u[2]!]), isTrue);
      expect(ids(q.state.items), [1, 5, 4, 6, 3, 2]);
      expect(q.moveToEnd([u[1]!]), isFalse);
    });

    test('clear upcoming removes everything after current (both lists)', () {
      final q = make()
        ..setQueue(tracks(List.generate(8, (i) => i + 1)), startIndex: 3)
        ..toggleShuffle();
      q.next();
      q.next();
      final kept = q.state.shuffled!.sublist(0, 3);
      final token = q.clearUpcoming()!;
      expect(q.state.shuffled, kept);
      expect(q.state.items.toSet(), kept.toSet());
      expect(q.state.upcoming, isEmpty);
      expect(q.clearUpcoming(), isNull);
      q.undo(token);
      expect(q.state.items.length, 8);
    });

    test('snapshot for save-as-playlist follows the active order', () {
      final q = make()
        ..setQueue(tracks([1, 2, 3, 4]))
        ..toggleShuffle();
      expect(q.snapshotTrackIds(), ids(q.state.shuffled!));
      q.toggleShuffle();
      expect(q.snapshotTrackIds(), [1, 2, 3, 4]);
    });

    test('seeds placeholder is stored', () {
      final q = make()..setSeeds([4, 5]);
      expect(q.state.seeds, [4, 5]);
      expect(() => q.state.seeds.add(1), throwsUnsupportedError);
    });
  });

  group('§6.3 hidden queue', () {
    test('concealed view exposes only current, marker, count and Added by you', () {
      final q = make()
        ..setQueue(tracks([1, 2, 3, 4]))
        ..setHidden(true);
      var v = q.view;
      expect(v.concealed, isTrue);
      expect(v.current!.trackId, 1);
      expect(v.surpriseNext, isTrue);
      expect(v.remainingCount, 3);
      expect(v.addedByYou, isEmpty);
      expect(v.sections, isNull);
      expect(v.visibleNext, isNull);
      q.playNext(tracks([10]));
      q.addToEnd(tracks([11]));
      v = q.view;
      expect(ids(v.addedByYou), [10, 11]);
      expect(v.visibleNext!.trackId, 10, reason: 'user-added next is not a secret');
      expect(v.surpriseNext, isFalse);
      expect(v.remainingCount, 5);
      // Manual items stay editable.
      q.remove(v.addedByYou.first.uid);
      expect(ids(q.view.addedByYou), [11]);
      expect(q.visibleNext, isNull);
    });

    test('show once reveals until next queue change or explicit hide', () {
      final q = make()
        ..setQueue(tracks([1, 2, 3]))
        ..setHidden(true)
        ..revealOnce();
      expect(q.isRevealed, isTrue);
      final rev = q.revision;
      expect(q.state.hidden, isTrue);
      expect(q.view.concealed, isFalse);
      expect(q.view.sections, isNotNull);
      expect(q.visibleNext!.trackId, 2);
      expect(q.state.seenUntil, 2);
      q.next(); // advancing is not a queue change
      expect(q.revision, rev);
      expect(q.view.concealed, isFalse);
      q.addToEnd(tracks([4]));
      expect(q.view.concealed, isTrue);
      q.revealOnce();
      q.hideAgain();
      expect(q.view.concealed, isTrue);
      q.revealOnce();
      q.setHidden(false);
      q.setHidden(true);
      expect(q.view.concealed, isTrue);
    });

    test('visible view (not hidden) and repeat-all wrap preview', () {
      final q = make()..setQueue(tracks([1, 2]));
      expect(q.view.concealed, isFalse);
      expect(q.view.surpriseNext, isFalse);
      expect(q.visibleNext!.trackId, 2);
      q.next();
      expect(q.visibleNext, isNull);
      q.setRepeat(RepeatMode.all);
      expect(q.visibleNext!.trackId, 1);
      q.toggleShuffle();
      q.next();
      expect(q.visibleNext, isNull, reason: 'next shuffled pass not known yet');
      q.setHidden(true);
      expect(q.view.surpriseNext, isFalse);
      q.revealOnce();
      expect(make().view.concealed, isFalse);
    });
  });

  group('§14.3 acceptance', () {
    test('shuffle on → copy; play-next in both; shuffle off → original order, same track', () {
      final q = make(seed: 42)..setQueue(tracks(List.generate(15, (i) => i + 1)), startIndex: 4);
      final original = ids(q.state.items);
      q.toggleShuffle();
      expect(q.state.order, QueueOrder.shuffle);
      expect(q.state.shuffled!.first.trackId, 5);
      expect(ids(q.state.items), original);
      q.next();
      q.next();
      final playing = q.state.current!;
      final added = q.playNext(tracks([99])).single;
      expect(q.state.shuffled!.contains(added), isTrue);
      expect(q.state.items.contains(added), isTrue);
      expect(q.state.shuffled![q.state.currentIndex + 1], added);
      q.toggleShuffle();
      expect(q.state.order, QueueOrder.sequential);
      expect(q.state.current, playing);
      final expected = List.of(original)..insert(original.indexOf(playing.trackId) + 1, 99);
      expect(ids(q.state.items), expected);
    });

    test('hidden queue: only current and Added by you visible', () {
      final q = make()
        ..setQueue(tracks([1, 2, 3, 4, 5]))
        ..setHidden(true);
      q.playNext(tracks([20, 21]));
      final v = q.view;
      expect(v.current!.trackId, 1);
      expect(ids(v.addedByYou), [20, 21]);
      expect(v.sections, isNull);
      expect(v.remainingCount, 6);
      q.next();
      q.next(); // past the manual block
      expect(q.view.visibleNext, isNull);
      expect(q.view.surpriseNext, isTrue);
      expect(q.view.addedByYou, isEmpty);
    });
  });

  test('fuzz: random operation sequences keep invariants', () {
    for (var seed = 0; seed < 300; seed++) {
      final r = Random(seed);
      final q = make(seed: seed, threshold: 2, needMore: (_) {})
        ..setQueue(tracks(List.generate(r.nextInt(12), (i) => i), artist: (id) => 'a${id % 4}'));
      final undos = <QueueUndo>[];
      for (var step = 0; step < 60; step++) {
        final s = q.state;
        final active = s.active;
        int? anyUid() => active.isEmpty ? null : active[r.nextInt(active.length)].uid;
        final origBefore = s.order == QueueOrder.shuffle ? ids(s.items) : null;
        var reorderOnly = false;
        switch (r.nextInt(16)) {
          case 0:
            q.next();
          case 1:
            q.onTrackCompleted();
          case 2:
            q.previous();
          case 3:
            q.toggleShuffle();
          case 4:
            q.setRepeat(RepeatMode.values[r.nextInt(3)]);
          case 5:
            q.playNext(tracks([100 + step]));
          case 6:
            q.addToEnd(tracks([200 + step]));
          case 7:
            final u = anyUid();
            if (u != null) {
              q.move(u, r.nextInt(active.length + 2) - 1);
              reorderOnly = true;
            }
          case 8:
            final t = q.removeAll([for (var k = 0; k < 3; k++) ?anyUid()]);
            if (t != null) undos.add(t);
          case 9:
            if (undos.isNotEmpty) q.undo(undos.removeAt(r.nextInt(undos.length)));
          case 10:
            q.moveToStart([?anyUid(), ?anyUid()]);
            reorderOnly = true;
          case 11:
            q.moveToEnd([?anyUid()]);
            reorderOnly = true;
          case 12:
            final t = q.clearUpcoming();
            if (t != null) undos.add(t);
          case 13:
            q.setSourceMode(QueueSourceMode.values[r.nextInt(2)]);
          case 14:
            q.appendRecommendations(tracks([300 + step]));
          case 15:
            final u = anyUid();
            if (u != null) q.jumpTo(u);
        }
        checkInvariants(q.state);
        if (reorderOnly && origBefore != null) {
          expect(ids(q.state.items), origBefore, reason: 'copy reorder must not touch original');
        }
        final restored = QueueState.fromJson(q.state.toJson());
        expect(restored.toJson(), q.state.toJson());
      }
    }
  });
}
