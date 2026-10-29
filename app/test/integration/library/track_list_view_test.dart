import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:oxwald_app/domain/library_repository.dart';
import 'package:oxwald_app/integration/library/library_collation.dart';
import 'package:oxwald_app/integration/library/track_list_view.dart';
import 'package:oxwald_core/oxwald_core.dart';
import 'package:oxwald_data/oxwald_data.dart';

Track _t(int id, String title) =>
    Track(id: id, path: '/$id', size: 1, mtime: 1, durationMs: 1, title: title, addedAt: id);

void main() {
  late StreamController<List<Track>> tracks;
  late StreamController<Map<int, PlaysAndRating>> stats;
  late StreamController<Set<int>> analyzed;

  setUp(() {
    tracks = StreamController();
    stats = StreamController();
    analyzed = StreamController();
  });

  Stream<List<TrackListItem>> watch(TrackQuery q) => TrackListView.watch(
    query: q,
    collator: LibraryCollator(),
    tracks: tracks.stream,
    stats: stats.stream,
    analyzed: analyzed.stream,
  );

  List<String> titles(List<TrackListItem> l) => [for (final i in l) i.track.title];

  test('emits once all inputs arrived, then on every input', () async {
    final out = <List<TrackListItem>>[];
    final sub = watch(const TrackQuery(sort: TrackSort.plays, descending: true)).listen(out.add);
    tracks.add([_t(1, 'b'), _t(2, 'a')]);
    stats.add({});
    await pumpEventQueue();
    expect(out, isEmpty);
    analyzed.add({2});
    await pumpEventQueue();
    expect(titles(out.last), ['a', 'b']);
    expect([for (final i in out.last) i.analyzed], [true, false]);
    stats.add({1: (plays: 3, rating: Rating.like)});
    await pumpEventQueue();
    expect(titles(out.last), ['b', 'a']);
    expect((out.last.first.plays, out.last.first.rating), (3, Rating.like));
    tracks.add([_t(1, 'b'), _t(2, 'a'), _t(3, 'c')]);
    await pumpEventQueue();
    expect(titles(out.last), ['b', 'a', 'c']);
    await sub.cancel();
  });

  test('liked and neverPlayed filter on stats; cached order survives stats updates', () async {
    final liked = <List<String>>[];
    final never = <List<String>>[];
    final tc = StreamController<List<Track>>.broadcast();
    final sc = StreamController<Map<int, PlaysAndRating>>.broadcast();
    final ac = StreamController<Set<int>>.broadcast();
    Stream<List<TrackListItem>> w(TrackFilterKind f) => TrackListView.watch(
      query: TrackQuery(filter: f),
      collator: LibraryCollator(),
      tracks: tc.stream,
      stats: sc.stream,
      analyzed: ac.stream,
    );
    final s1 = w(TrackFilterKind.liked).listen((l) => liked.add(titles(l)));
    final s2 = w(TrackFilterKind.neverPlayed).listen((l) => never.add(titles(l)));
    tc.add([_t(1, 'b'), _t(2, 'a'), _t(3, 'c')]);
    ac.add({});
    sc.add({1: (plays: 0, rating: Rating.like), 3: (plays: 2, rating: Rating.none)});
    await pumpEventQueue();
    expect(liked.last, ['b']);
    expect(never.last, ['a', 'b']);
    sc.add({2: (plays: 0, rating: Rating.like), 1: (plays: 0, rating: Rating.like)});
    await pumpEventQueue();
    expect(liked.last, ['a', 'b']);
    expect(never.last, ['a', 'b', 'c']);
    await s1.cancel();
    await s2.cancel();
  });

  test('forwards errors and supports pause / resume', () async {
    final out = <List<TrackListItem>>[];
    final errors = <Object>[];
    final sub = watch(const TrackQuery()).listen(out.add, onError: errors.add);
    tracks.addError(StateError('boom'));
    await pumpEventQueue();
    expect(errors, hasLength(1));
    sub.pause();
    tracks.add([_t(1, 'x')]);
    stats.add({});
    analyzed.add({});
    await pumpEventQueue();
    expect(out, isEmpty);
    sub.resume();
    await pumpEventQueue();
    expect(titles(out.single), ['x']);
    await sub.cancel();
    expect(tracks.hasListener, isFalse);
  });
}
