import 'dart:math';

import 'queue_item.dart';

/// Honest shuffle (§6.2): returns a permutation of [items] (each exactly once)
/// that avoids two consecutive items by the same artist whenever such an
/// arrangement exists. When it does not exist, the number of same-artist
/// neighbours is kept minimal.
///
/// [previousArtist] is the artist of the item played right before the result
/// (it must not be repeated at position 0 when avoidable). [avoidFirstUid]
/// forbids a particular item at position 0 (used so that a new repeat-all pass
/// does not start with the last item of the previous pass) unless it is the
/// only item. Items with a `null` artist never clash with anything.
///
/// The choice at each step is uniform over all items that keep the remainder
/// arrangeable, so the result is driven only by [random].
List<QueueItem> honestShuffle(
  List<QueueItem> items,
  Random random, {
  String? previousArtist,
  int? avoidFirstUid,
}) {
  final buckets = <String, List<QueueItem>>{};
  final free = <QueueItem>[];
  for (final item in items) {
    final a = item.artistKey;
    if (a == null) {
      free.add(item);
    } else {
      (buckets[a] ??= <QueueItem>[]).add(item);
    }
  }
  final artists = buckets.keys.toList();
  final result = <QueueItem>[];
  var prev = previousArtist;
  var n = items.length;

  while (n > 0) {
    final avoid = result.isEmpty && n > 1 ? avoidFirstUid : null;
    // Top two counts among named artists.
    var m1 = 0, m2 = 0;
    String? a1;
    for (final a in artists) {
      final c = buckets[a]!.length;
      if (c > m1) {
        m2 = m1;
        m1 = c;
        a1 = a;
      } else if (c > m2) {
        m2 = c;
      }
    }
    final rest = n - 1;
    final ceilRest = (rest + 1) ~/ 2;
    final floorRest = rest ~/ 2;

    int eligible(List<QueueItem> pool) =>
        pool.length - (avoid != null && pool.any((i) => i.uid == avoid) ? 1 : 0);

    // Feasible weights (number of eligible items per choice).
    final weights = <String?, int>{};
    var total = 0;
    for (final a in artists) {
      final pool = buckets[a]!;
      if (pool.isEmpty || a == prev) continue;
      final othersMax = a == a1 ? m2 : m1;
      if (pool.length - 1 <= floorRest && othersMax <= ceilRest) {
        final w = eligible(pool);
        if (w > 0) {
          weights[a] = w;
          total += w;
        }
      }
    }
    if (free.isNotEmpty && m1 <= ceilRest) {
      final w = eligible(free);
      if (w > 0) {
        weights[null] = w;
        total += w;
      }
    }

    String? chosen;
    var chooseFree = false;
    if (total > 0) {
      var r = random.nextInt(total);
      for (final e in weights.entries) {
        if (r < e.value) {
          chosen = e.key;
          chooseFree = e.key == null;
          break;
        }
        r -= e.value;
      }
    } else {
      // No clash-free arrangement exists: minimise clashes by taking the most
      // frequent other artist, then a free item, then anything left.
      var best = 0;
      for (final a in artists) {
        final pool = buckets[a]!;
        if (a == prev || eligible(pool) == 0) continue;
        if (pool.length > best) {
          best = pool.length;
          chosen = a;
        }
      }
      if (chosen == null) {
        if (eligible(free) > 0) {
          chooseFree = true;
        } else {
          // Only [prev]'s artist is left; it has an eligible item because the
          // avoided item is only excluded while another item remains.
          chosen = prev;
        }
      }
    }

    final pool = chooseFree ? free : buckets[chosen]!;
    var idx = random.nextInt(pool.length);
    if (avoid != null && pool[idx].uid == avoid && pool.length > 1) {
      idx = (idx + 1 + random.nextInt(pool.length - 1)) % pool.length;
    }
    final picked = pool[idx];
    pool[idx] = pool.last;
    pool.removeLast();
    result.add(picked);
    prev = picked.artistKey;
    n--;
  }
  return result;
}
