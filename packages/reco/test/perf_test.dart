import 'dart:math' as math;

import 'package:oxwald_reco/oxwald_reco.dart';
import 'package:test/test.dart';

import 'helpers.dart';

void main() {
  test('kNN over 20 000 tracks × 134 dims < 50 ms', () {
    final lib = randomLibrary(20000);
    final idx = VectorIndex(lib);
    final r = math.Random(2);
    final times = <int>[];
    for (var i = 0; i < 15; i++) {
      final q = randomVectors(r);
      final sw = Stopwatch()..start();
      final res = idx.knn(q, 50, exclude: {1, 2, 3});
      sw.stop();
      expect(res, hasLength(50));
      times.add(sw.elapsedMicroseconds);
    }
    times.sort();
    final median = times[times.length ~/ 2];
    // ignore: avoid_print
    print('knn 20k×134 median ${median / 1000} ms, max ${times.last / 1000} ms');
    expect(median, lessThan(50000));
  });
}
