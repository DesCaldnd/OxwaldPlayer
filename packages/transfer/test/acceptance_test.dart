import 'dart:math';

import 'package:oxwald_core/oxwald_core.dart';
import 'package:oxwald_stats/oxwald_stats.dart';
import 'package:oxwald_transfer/oxwald_transfer.dart';
import 'package:test/test.dart';

import 'helpers.dart';

void main() {
  // Spec §14.2 stage 4: 5 000 tracks with statistics move without losses.
  test('5 000 tracks + 50 000 events + playlists/ratings: nothing is lost', () async {
    final src = openDb(), dst = openDb();
    addTearDown(src.close);
    addTearDown(dst.close);
    final rnd = Random(7);
    final sw = Stopwatch()..start();
    Track t(int i) => mkTrack(
      '$musicRoot/f${i % 100}/track$i.mp3',
      title: 'Title $i',
      artist: 'Artist ${i % 300}',
      album: 'Album ${i % 500}',
      headHash: 'hash$i',
      durationMs: 150000 + (i % 200) * 1000,
    );
    final ids = await src.tracksDao.upsertAll([for (var i = 0; i < 5000; i++) t(i)]);
    // The new device scanned the same files, in a different order.
    await dst.tracksDao.upsertAll([for (var i = 4999; i >= 0; i--) t(i)]);

    final events = [
      for (var i = 0; i < 50000; i++)
        () {
          final tr = rnd.nextInt(5000);
          final played = rnd.nextInt(260000);
          return mkEvent(
            'ev-$i',
            ids[tr],
            startedAt: 1700000000000 + i * 60000,
            playedMs: played,
            durationMs: 150000 + (tr % 200) * 1000,
            reason: EndReason.values[rnd.nextInt(EndReason.values.length)],
            ctx: i.isEven,
          );
        }(),
    ];
    await insertEvents(src, events);
    for (var i = 0; i < 5000; i += 3) {
      await src.statsDao.setRating(ids[i], i % 2 == 0 ? Rating.like : Rating.dislike);
    }
    for (var p = 0; p < 20; p++) {
      final id = await src.playlistsDao.create('List $p');
      await src.playlistsDao.addTracks(id, [for (var k = 0; k < 100; k++) ids[(p * 97 + k * 13) % 5000]]);
    }
    printOnFailure('seed: ${sw.elapsedMilliseconds} ms');

    sw.reset();
    final bytes = await exportBytes(src, options: const ExportOptions(appVersion: '1.0'));
    final exportMs = sw.elapsedMilliseconds;
    sw.reset();
    final reader = await readerOf(bytes);
    final verify = await reader.verify();
    final verifyMs = sw.elapsedMilliseconds;
    sw.reset();
    final report = await BackupImporter(dst).import(reader);
    final importMs = sw.elapsedMilliseconds;
    // ignore: avoid_print
    print(
      'transfer 5000 tracks / 50000 events: archive ${bytes.length ~/ 1024} KiB, '
      'export $exportMs ms, verify $verifyMs ms, import $importMs ms',
    );

    expect(verify.ok, isTrue);
    expect(report.summaryRu, 'Сопоставлено 5 000 из 5 000');
    expect(report.eventsAdded, 50000);
    expect(report.eventsUnmatched, 0);
    expect(report.playlistsCreated, 20);

    final a = await snapshot(src), b = await snapshot(dst);
    expect(b['events'], a['events']);
    expect(b['stats'], a['stats']);
    expect(b['playlists'], a['playlists']);
    expect((b['events']! as List).length, 50000);

    // Statistics equal a from-scratch recomputation over the merged events.
    final all = await dst.playEventsDao.eventsBetween(0, 1 << 62);
    final expected = recomputeTrackStats(all);
    for (final s in await dst.statsDao.allStats()) {
      final e = expected[s.trackId];
      if (e == null) continue;
      expect(
        (s.plays, s.quickSkips, s.totalMs, s.firstPlayed, s.lastPlayed),
        (e.plays, e.quickSkips, e.totalMs, e.firstPlayed, e.lastPlayed),
      );
    }
    expect(importMs + exportMs, lessThan(60000));
  }, timeout: const Timeout(Duration(minutes: 3)));
}
