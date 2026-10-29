import 'package:flutter/material.dart' show CustomScrollView;
import 'package:flutter_test/flutter_test.dart';
import 'package:oxwald_app/domain/providers.dart';
import 'package:oxwald_app/ui/widgets/track_tile.dart';
import 'package:oxwald_core/oxwald_core.dart';

import '../features/music/music_harness.dart';
import '../fakes/fakes.dart';

/// Rebuild-count benchmark of the «Все» list: 600 and 5000 rows, playback position ticks (~4 Hz), current-track
/// changes, no-op repository re-emissions (analysis progress) and a fling. Row builds are counted through
/// [TrackTile.debugBuildHook]; the numbers are printed so before/after runs can be compared.
List<TrackListItem> _items(int n) => [
  for (var i = 1; i <= n; i++)
    TrackListItem(
      track: fakeTrack(
        i,
        title: 'Song ${i.toString().padLeft(5, '0')}',
        artist: 'Artist ${i % 40}',
        album: 'Album ${i % 90}',
      ),
      plays: i % 3,
    ),
];

PlaybackSnapshot _snap(Track? current, int positionMs) =>
    PlaybackSnapshot(current: current, positionMs: positionMs, durationMs: 200000, playing: true);

void main() {
  tearDown(() => TrackTile.debugBuildHook = null);

  for (final n in [600, 5000]) {
    group('$n rows', () {
      testWidgets('position ticks, track change, no-op re-emit, fling', (tester) async {
        final items = _items(n);
        final h = MusicHarness(items: items, snapshot: _snap(items[2].track, 0));
        var builds = 0;
        final perTitle = <String, int>{};
        TrackTile.debugBuildHook = (title) {
          builds++;
          perTitle[title] = (perTitle[title] ?? 0) + 1;
        };
        await h.pump(tester);
        final visible = perTitle.length;
        expect(visible, greaterThan(5));
        expect(visible, lessThan(40), reason: 'only the viewport (+cache extent) is built');

        // 1. 100 position ticks (25 s at 4 Hz): rows must not rebuild.
        var before = builds;
        for (var i = 1; i <= 100; i++) {
          h.playback.emit(_snap(items[2].track, i * 250));
          await tester.pump(const Duration(milliseconds: 250));
        }
        final tickBuilds = builds - before;

        // 2. The current track changes: only the old and the new row may rebuild.
        before = builds;
        h.playback.emit(_snap(items[4].track, 0));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 50));
        final changeBuilds = builds - before;

        // 3. Repository re-emits an equal list (analysis progress, play counts of other tracks).
        before = builds;
        for (var i = 0; i < 20; i++) {
          h.repo.setItems(_items(n));
          await tester.pump();
          await tester.pump(const Duration(milliseconds: 50));
        }
        final reemitBuilds = builds - before;

        // 3b. Analysis progress: library counts change per analysed file.
        before = builds;
        for (var i = 0; i < 20; i++) {
          h.repo.setCounts(LibraryCounts(tracks: n, totalMs: n * 200000, analyzed: i));
          await tester.pump();
          await tester.pump(const Duration(milliseconds: 50));
        }
        final countsBuilds = builds - before;

        // 4. Fling through the list: each row is built ~once.
        perTitle.clear();
        before = builds;
        for (var i = 0; i < 4; i++) {
          await tester.fling(find.byType(CustomScrollView), const Offset(0, -1500), 3000);
          await tester.pumpAndSettle();
        }
        final flingBuilds = builds - before;
        final worstRow = perTitle.values.fold<int>(0, (m, v) => v > m ? v : m);

        // ignore: avoid_print
        print(
          'BENCH rows=$n viewport=$visible ticks(100)=$tickBuilds trackChange=$changeBuilds '
          'reEmit(20)=$reemitBuilds counts(20)=$countsBuilds fling=$flingBuilds distinctRows=${perTitle.length} worstRowBuilds=$worstRow',
        );

        expect(tickBuilds, 0, reason: 'position ticks must not rebuild rows');
        expect(changeBuilds, lessThanOrEqualTo(2), reason: 'only old + new current row');
        expect(reemitBuilds, 0, reason: 'equal repository emissions must not rebuild rows');
        expect(countsBuilds, 0, reason: 'analysis progress must not rebuild rows');
        expect(worstRow, lessThanOrEqualTo(2), reason: 'a row is built once per appearance while flinging');
        expect(find.byType(TrackTile), findsWidgets);
      });
    });
  }
}
