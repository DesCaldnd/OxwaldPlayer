import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:oxwald_app/domain/cover_image_cache.dart';

void main() {
  late Map<String, Completer<String?>> gates;
  late List<String> started;
  late CoverImageCache cache;

  CoverImageCache make({int max = 2, int capacity = 1000}) => CoverImageCache(
    maxConcurrent: max,
    capacity: capacity,
    extract: (path, {int maxPx = 512}) {
      started.add('$path@$maxPx');
      return (gates['$path@$maxPx'] ??= Completer<String?>()).future;
    },
  );

  setUp(() {
    gates = {};
    started = [];
    cache = make();
  });

  test('CoverSize picks the thumbnail for small views', () {
    expect(CoverSize.forDp(56), CoverSize.thumb);
    expect(CoverSize.forDp(160), CoverSize.full);
  });

  test('peek: files, missing refs and extractor-less caches need no work', () {
    expect(cache.peek('/a/cover.jpg', '/a/1.mp3', CoverSize.thumb).path, '/a/cover.jpg');
    expect(cache.peek(null, '/a/1.mp3', CoverSize.thumb), isA<CoverLookup>().having((l) => l.known, 'known', true));
    expect(cache.peek('', '/a/1.mp3', CoverSize.thumb).path, isNull);
    expect(cache.peek('weird', '/a/1.mp3', CoverSize.thumb).known, isTrue);
    expect(cache.peek('embedded', '', CoverSize.thumb).path, isNull);
    expect(CoverImageCache().peek('embedded', '/a/1.mp3', CoverSize.thumb).path, isNull);
    expect(cache.peek('embedded', '/a/1.mp3', CoverSize.thumb).known, isFalse);
  });

  test('dedupes concurrent requests, caches the answer and sizes separately', () async {
    final got = <String?>[];
    cache.request('/a/1.mp3', CoverSize.thumb, got.add);
    cache.request('/a/1.mp3', CoverSize.thumb, got.add);
    await pumpEventQueue();
    expect(started, ['/a/1.mp3@160']);
    gates['/a/1.mp3@160']!.complete('/c/t.jpg');
    await pumpEventQueue();
    expect(got, ['/c/t.jpg', '/c/t.jpg']);
    expect(cache.peek('embedded', '/a/1.mp3', CoverSize.thumb).path, '/c/t.jpg');
    expect(cache.peek('embedded', '/a/1.mp3', CoverSize.full).known, isFalse);
    expect(await cache.resolve('/a/1.mp3', CoverSize.thumb), '/c/t.jpg');
    expect(cache.extractCalls, 1);
  });

  test('throttles, serves the newest request first and drops cancelled ones', () async {
    final leases = [for (var i = 0; i < 6; i++) cache.request('/$i.mp3', CoverSize.thumb, (_) {})];
    await pumpEventQueue();
    expect(started, ['/5.mp3@160', '/4.mp3@160']);
    expect(cache.queued, 4);
    leases[3].cancel();
    leases[2].cancel();
    gates['/5.mp3@160']!.complete(null);
    await pumpEventQueue();
    expect(started.last, '/1.mp3@160');
    gates['/4.mp3@160']!.complete('x');
    gates['/1.mp3@160']!.complete('y');
    await pumpEventQueue();
    gates['/0.mp3@160']!.complete('z');
    await pumpEventQueue();
    expect(started.length, 4);
    expect(cache.peakActive, 2);
    expect(cache.queued, 0);
  });

  test('a cancelled lease does not hear the answer but a shared job keeps running', () async {
    final a = <String?>[], b = <String?>[];
    final la = cache.request('/a.mp3', CoverSize.full, a.add);
    cache.request('/a.mp3', CoverSize.full, b.add);
    await pumpEventQueue();
    la.cancel();
    la.cancel();
    gates['/a.mp3@512']!.complete('p');
    await pumpEventQueue();
    expect(a, isEmpty);
    expect(b, ['p']);
  });

  test('failures count as no cover; the LRU evicts the oldest', () async {
    final small = make(capacity: 2);
    final got = <String?>[];
    small.request('/bad.mp3', CoverSize.thumb, got.add);
    await pumpEventQueue();
    started.clear();
    gates['/bad.mp3@160']!.completeError(StateError('x'));
    await pumpEventQueue();
    expect(got, [null]);
    expect(small.peek('embedded', '/bad.mp3', CoverSize.thumb).known, isTrue);
    for (final n in ['1', '2']) {
      small.request('/$n.mp3', CoverSize.thumb, (_) {});
      await pumpEventQueue();
      gates['/$n.mp3@160']!.complete('/c/$n.jpg');
      await pumpEventQueue();
    }
    expect(small.peek('embedded', '/bad.mp3', CoverSize.thumb).known, isFalse);
    expect(small.peek('embedded', '/2.mp3', CoverSize.thumb).path, '/c/2.jpg');
    small.clear();
    expect(small.peek('embedded', '/2.mp3', CoverSize.thumb).known, isFalse);
  });

  test('prefetch runs one idle job after urgent work and is promoted by a real request', () async {
    cache.prefetch(['/p1.mp3', '/p2.mp3', '/p1.mp3'], CoverSize.thumb);
    CoverImageCache().prefetch(['/x'], CoverSize.thumb);
    await pumpEventQueue();
    expect(started, ['/p1.mp3@160']);
    final got = <String?>[];
    cache.request('/p2.mp3', CoverSize.thumb, got.add);
    await pumpEventQueue();
    expect(started, ['/p1.mp3@160', '/p2.mp3@160']);
    gates['/p2.mp3@160']!.complete('q');
    gates['/p1.mp3@160']!.complete('r');
    await pumpEventQueue();
    expect(got, ['q']);
    cache.prefetch(['/p1.mp3'], CoverSize.thumb);
    expect(cache.queued, 0);
  });
}
