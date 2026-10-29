import 'dart:math';

import 'package:oxwald_player/oxwald_player.dart';
import 'package:test/test.dart';

QueueItem item(int uid, String? artist) =>
    QueueItem(uid: uid, trackId: uid * 10, origin: QueueOrigin.source, artistKey: artist);

int clashes(List<QueueItem> list, String? prev) {
  var c = 0;
  var p = prev;
  for (final i in list) {
    if (i.artistKey != null && i.artistKey == p) c++;
    p = i.artistKey;
  }
  return c;
}

/// Minimum clashes over all permutations (brute force, small n).
int bruteMin(List<QueueItem> items, String? prev, int? avoidFirst) {
  var best = 1 << 30;
  final used = List<bool>.filled(items.length, false);
  final cur = <QueueItem>[];
  void rec() {
    if (cur.length == items.length) {
      final c = clashes(cur, prev);
      if (c < best) best = c;
      return;
    }
    for (var i = 0; i < items.length; i++) {
      if (used[i]) continue;
      if (cur.isEmpty && items.length > 1 && items[i].uid == avoidFirst) continue;
      used[i] = true;
      cur.add(items[i]);
      rec();
      cur.removeLast();
      used[i] = false;
    }
  }

  rec();
  return best;
}

List<QueueItem> randomItems(Random r, int n, {int artists = 4, double nullRate = 0.15}) => [
  for (var i = 0; i < n; i++) item(i + 1, r.nextDouble() < nullRate ? null : 'a${r.nextInt(artists)}'),
];

void main() {
  test('empty and single', () {
    expect(honestShuffle([], Random(1)), isEmpty);
    final one = [item(1, 'x')];
    expect(honestShuffle(one, Random(1), previousArtist: 'x', avoidFirstUid: 1), one);
  });

  test('does not mutate the input', () {
    final input = randomItems(Random(3), 20);
    final copy = List.of(input);
    honestShuffle(input, Random(4));
    expect(input, copy);
  });

  test('deterministic for a given seed', () {
    final input = randomItems(Random(5), 30);
    expect(honestShuffle(input, Random(9)), honestShuffle(input, Random(9)));
  });

  test('different seeds give different permutations', () {
    final input = randomItems(Random(5), 30, artists: 10);
    final perms = {for (var s = 0; s < 20; s++) honestShuffle(input, Random(s)).map((i) => i.uid).join(',')};
    expect(perms.length, greaterThan(15));
  });

  test('fuzz: permutation + minimal same-artist clashes (vs brute force)', () {
    for (var seed = 0; seed < 1500; seed++) {
      final r = Random(seed);
      final n = r.nextInt(8);
      final items = randomItems(r, n, artists: 1 + r.nextInt(4), nullRate: 0.2);
      final prev = r.nextBool() ? 'a${r.nextInt(3)}' : null;
      final avoid = n > 0 && r.nextBool() ? items[r.nextInt(n)].uid : null;
      final out = honestShuffle(items, Random(seed * 7 + 1), previousArtist: prev, avoidFirstUid: avoid);
      expect(out.map((i) => i.uid).toList()..sort(), [for (final i in items) i.uid], reason: 'seed $seed');
      if (avoid != null && n > 1) expect(out.first.uid, isNot(avoid), reason: 'seed $seed');
      expect(
        clashes(out, prev),
        bruteMin(items, prev, avoid),
        reason: 'seed $seed $items prev=$prev avoid=$avoid -> $out',
      );
    }
  });

  test('fuzz (large): permutation and no clashes when arrangeable', () {
    for (var seed = 0; seed < 300; seed++) {
      final r = Random(seed);
      final n = 1 + r.nextInt(200);
      final items = randomItems(r, n, artists: 1 + r.nextInt(30), nullRate: r.nextDouble() * 0.3);
      final out = honestShuffle(items, Random(seed));
      expect(out.toSet().length, n);
      expect(out.toSet(), items.toSet());
      final counts = <String, int>{};
      for (final i in items) {
        if (i.artistKey != null) counts[i.artistKey!] = (counts[i.artistKey!] ?? 0) + 1;
      }
      final m = counts.values.fold(0, max);
      final optimum = max(0, 2 * m - n - 1);
      expect(clashes(out, null), optimum, reason: 'seed $seed');
    }
  });

  test('roughly uniform first position', () {
    final items = [for (var i = 1; i <= 5; i++) item(i, null)];
    final hits = <int, int>{};
    for (var s = 0; s < 5000; s++) {
      final f = honestShuffle(items, Random(s)).first.uid;
      hits[f] = (hits[f] ?? 0) + 1;
    }
    for (final v in hits.values) {
      expect(v, inInclusiveRange(850, 1150));
    }
  });
}
