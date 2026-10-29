import 'dart:convert';
import 'dart:math';

import 'package:oxwald_core/oxwald_core.dart';
import 'package:oxwald_player/oxwald_player.dart';
import 'package:test/test.dart';

Map<String, Object?> roundTrip(QueueState s) => (jsonDecode(jsonEncode(s.toJson())) as Map).cast<String, Object?>();

void main() {
  test('QueueItem json, equality and toString', () {
    const a = QueueItem(uid: 1, trackId: 2, origin: QueueOrigin.manual, artistKey: 'x');
    const b = QueueItem(uid: 1, trackId: 2, origin: QueueOrigin.recommendation);
    expect(QueueItem.fromJson(a.toJson()), a);
    expect(QueueItem.fromJson(b.toJson()), b);
    expect(b.toJson().containsKey('artist'), isFalse);
    expect(a == b, isFalse);
    expect(a.hashCode, QueueItem.fromJson(a.toJson()).hashCode);
    expect(a.isManual, isTrue);
    expect(b.isRecommendation, isTrue);
    expect(a.toString(), contains('manual x'));
    expect(b.toString(), 'QueueItem(#1 track=2 recommendation)');
  });

  test('empty state round-trips', () {
    final s = QueueState();
    final r = QueueState.fromJson(roundTrip(s));
    expect(r.toJson(), s.toJson());
    expect(r.current, isNull);
    expect(r.toJson()['version'], QueueState.jsonVersion);
  });

  test('full controller state survives a restart', () {
    final q = QueueController(random: Random(7))
      ..setQueue(
        [for (var i = 1; i <= 10; i++) QueueTrack(i, artistKey: i.isEven ? 'e' : null)],
        startIndex: 3,
        sourceLabel: 'Folder A',
      )
      ..setRepeat(RepeatMode.all)
      ..toggleShuffle()
      ..setSourceMode(QueueSourceMode.recommendations)
      ..appendRecommendations([const QueueTrack(500)])
      ..setSeeds([1, 2, 3])
      ..setHidden(true);
    q.playNext([const QueueTrack(42, artistKey: 'm')]);
    q.next();
    q.next();
    final json = roundTrip(q.state);
    expect(json['order'], 'shuffle');
    expect(json.containsKey('seen_until'), isTrue);

    final restored = QueueState.fromJson(json);
    expect(restored.items, q.state.items);
    expect(restored.shuffled, q.state.shuffled);
    expect(restored.currentIndex, q.state.currentIndex);
    expect(restored.repeat, RepeatMode.all);
    expect(restored.order, QueueOrder.shuffle);
    expect(restored.source, QueueSourceMode.recommendations);
    expect(restored.sourceLabel, 'Folder A');
    expect(restored.seeds, [1, 2, 3]);
    expect(restored.seenUntil, q.state.seenUntil);
    expect(restored.hidden, isTrue);
    expect(restored.status, q.state.status);

    final q2 = QueueController(random: Random(1), initial: restored);
    expect(q2.state.toJson(), q.state.toJson());
    // New uids continue after restored ones.
    final added = q2.addToEnd([const QueueTrack(77)]).single;
    expect(q.state.items.every((i) => i.uid < added.uid), isTrue);

    final q3 = QueueController(random: Random(1))..restore(restored);
    expect(q3.state.current, q.state.current);
    q3.toggleShuffle();
    expect(q3.state.current, q.state.current);
  });

  test('restoring a state with a stale nextUid still yields unique uids', () {
    final s = QueueState(
      items: const [QueueItem(uid: 9, trackId: 1, origin: QueueOrigin.source)],
      currentIndex: 0,
      nextUid: 1,
    );
    final q = QueueController(initial: s);
    expect(q.addToEnd([const QueueTrack(2)]).single.uid, 10);
  });

  group('fromJson rejects malformed input', () {
    Map<String, Object?> valid() => QueueState(
      items: const [
        QueueItem(uid: 1, trackId: 1, origin: QueueOrigin.source),
        QueueItem(uid: 2, trackId: 2, origin: QueueOrigin.source),
      ],
      currentIndex: 0,
      nextUid: 3,
    ).toJson();

    void bad(Map<String, Object?> j) => expect(() => QueueState.fromJson(j), throwsFormatException);

    test('valid baseline', () => expect(QueueState.fromJson(valid()).items.length, 2));
    test('index out of range', () => bad(valid()..['current_index'] = 5));
    test('index -1 with items', () => bad(valid()..['current_index'] = -1));
    test('missing field', () => bad(valid()..remove('repeat')));
    test('bad enum', () => bad(valid()..['status'] = 'nope'));
    test('wrong type', () => bad(valid()..['items'] = 'x'));
    test('duplicate uids', () {
      final j = valid();
      final items = (j['items']! as List).cast<Map<String, Object?>>();
      items[1] = {...items[1], 'uid': 1};
      bad(j);
    });
    test('shuffled not a permutation', () {
      final j = valid();
      j['shuffled'] = [(j['items']! as List).first];
      bad(j);
    });
    test('shuffled with foreign uid', () {
      final j = valid();
      j['shuffled'] = [
        (j['items']! as List).first,
        const QueueItem(uid: 99, trackId: 9, origin: QueueOrigin.source).toJson(),
      ];
      bad(j);
    });
  });

  test('state lists are unmodifiable', () {
    final s = QueueState(items: const [QueueItem(uid: 1, trackId: 1, origin: QueueOrigin.source)], currentIndex: 0);
    expect(() => s.items.add(s.items.first), throwsUnsupportedError);
    expect(s.upcoming, isEmpty);
    expect(s.isEmpty, isFalse);
  });
}
