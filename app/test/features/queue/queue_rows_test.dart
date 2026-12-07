import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:oxwald_app/domain/providers.dart';
import 'package:oxwald_app/features/queue/queue_rows.dart';
import 'package:oxwald_app/features/queue/queue_screen.dart';
import 'package:oxwald_app/features/queue/seen_tracker.dart';
import 'package:oxwald_app/l10n/l10n.dart';
import 'package:oxwald_app/router/app_router.dart';
import 'package:oxwald_app/ui/theme/app_theme.dart';
import 'package:oxwald_core/oxwald_core.dart';
import 'package:oxwald_player/oxwald_player.dart';

import '../../fakes/fakes.dart';
import 'queue_harness.dart';

void main() {
  group('buildQueueRows / reorderTarget', () {
    late QueueController q;
    setUp(() {
      q = QueueController()
        ..setQueue(queueTracks([1, 2, 3, 4]))
        ..playNext(queueTracks([10, 11]))
        ..setSourceMode(QueueSourceMode.recommendations)
        ..appendRecommendations(queueTracks([20]));
    });

    test('headers precede non-empty sections with now playing and active indices', () {
      final rows = buildQueueRows(q.sections, q.state.currentIndex);
      final kinds = [
        for (final r in rows)
          switch (r) {
            QueueHeaderRow() => 'h:${r.section.name}:${r.count}',
            QueueNowPlayingRow() => 'np:${r.activeIndex}',
            QueueItemRow() => r.activeIndex,
          },
      ];
      expect(kinds, ['np:0', 'h:addedByYou:2', 1, 2, 'h:nextFrom:3', 3, 4, 5, 'h:recommendations:1', 6]);
    });

    test('includes chronological history rows before now playing', () {
      q = QueueController()..setQueue(queueTracks([1, 2, 3, 4, 5, 6]));
      q.jumpTo(q.state.items[3].uid); // current = Track 4 (index 3)
      final rows = buildQueueRows(q.sections, q.state.currentIndex);
      final kinds = [
        for (final r in rows)
          switch (r) {
            QueueHeaderRow() => 'h:${r.section.name}:${r.count}',
            QueueNowPlayingRow() => 'np:${r.item.trackId}@${r.activeIndex}',
            QueueItemRow() => '${r.section.name}:${r.item.trackId}@${r.activeIndex}',
          },
      ];
      expect(kinds, [
        'h:history:3',
        'history:1@0',
        'history:2@1',
        'history:3@2',
        'np:4@3',
        'h:nextFrom:2',
        'nextFrom:5@4',
        'nextFrom:6@5',
      ]);
    });

    test('maps upcoming moves to active indices', () {
      final rows = buildQueueRows(q.sections, q.state.currentIndex);
      // rows: [np:0, h:added, 10@1, 11@2, h:next, 2@3, 3@4, 4@5, h:rec, 20@6]
      // Track 10 (row 2) → final row 7, after track 4.
      final uid10 = (rows[2] as QueueItemRow).item.uid;
      expect(reorderTarget(rows, 2, 7), (uid: uid10, toIndex: 5));
      // Track 4 (row 7) → row 1 (right after now playing, before header).
      final t = reorderTarget(rows, 7, 1)!;
      expect(t.toIndex, 1);
      q.move(t.uid, t.toIndex);
      expect([for (final i in q.state.upcoming) i.trackId], [4, 10, 11, 2, 3, 20]);
    });

    test('dragging history item down past now playing moves it into upcoming', () {
      q = QueueController()..setQueue(queueTracks([1, 2, 3, 4, 5, 6]));
      q.jumpTo(q.state.items[3].uid); // history: [1, 2, 3], current: 4, upcoming: [5, 6]
      final rows = buildQueueRows(q.sections, q.state.currentIndex);
      // rows: [0: h:history, 1: T1, 2: T2, 3: T3, 4: np(T4), 5: h:nextFrom, 6: T5, 7: T6]

      // Drag Track 2 (row 2) to row 4 (immediately after Now Playing).
      final t = reorderTarget(rows, 2, 4)!;
      expect(t.toIndex, 3);
      q.move(t.uid, t.toIndex);
      expect(q.state.current!.trackId, 4);
      expect([for (final i in q.sections.history) i.trackId], [1, 3]);
      expect([for (final i in q.state.upcoming) i.trackId], [2, 5, 6]);

      // Drag Track 1 (row 1) to after Track 5.
      final rows2 = buildQueueRows(q.sections, q.state.currentIndex);
      // rows2: [0: h:history, 1: T1, 2: T3, 3: np(T4), 4: h:nextFrom, 5: T2, 6: T5, 7: T6]
      final t2 = reorderTarget(rows2, 1, 6)!;
      q.move(t2.uid, t2.toIndex);
      expect(q.state.current!.trackId, 4);
      expect([for (final i in q.sections.history) i.trackId], [3]);
      expect([for (final i in q.state.upcoming) i.trackId], [2, 5, 1, 6]);
    });

    test('dragging upcoming item up past now playing moves it into history', () {
      q = QueueController()..setQueue(queueTracks([1, 2, 3, 4, 5, 6]));
      q.jumpTo(q.state.items[3].uid); // history: [1, 2, 3], current: 4, upcoming: [5, 6]
      final rows = buildQueueRows(q.sections, q.state.currentIndex);
      // Drag Track 5 (row 6) to row 2 (between Track 1 and Track 2).
      final t = reorderTarget(rows, 6, 2)!;
      expect(t.toIndex, 1);
      q.move(t.uid, t.toIndex);
      expect(q.state.current!.trackId, 4);
      expect([for (final i in q.sections.history) i.trackId], [1, 5, 2, 3]);
      expect([for (final i in q.state.upcoming) i.trackId], [6]);
    });

    test('no-ops: header drag, now playing drag, same place, out of range', () {
      final rows = buildQueueRows(q.sections, q.state.currentIndex);
      expect(reorderTarget(rows, 0, 3), isNull); // now playing
      expect(reorderTarget(rows, 1, 3), isNull); // addedByYou header
      expect(reorderTarget(rows, 3, 3), isNull); // same place
      expect(reorderTarget(rows, 12, 1), isNull); // out of range
      expect(reorderTarget(rows, -1, 1), isNull); // negative
      // Past the next header lands on the same active position.
      expect(reorderTarget(rows, 3, 4), isNull);
    });
  });

  testWidgets('SeenProbe re-registers on uid change; dispose cancels timers', (tester) async {
    final seen = <int>[];
    final tracker = RecommendationSeenTracker(indexOf: (uid) => uid, onSeen: seen.add);
    Widget build(int uid) => Directionality(
      textDirection: TextDirection.ltr,
      child: ListView(
        children: [SeenProbe(tracker: tracker, uid: uid, child: const SizedBox(height: 50))],
      ),
    );
    await tester.pumpWidget(build(3));
    await tester.pumpWidget(build(5));
    await tester.pump(const Duration(milliseconds: 1100));
    expect(seen, [5]);
    expect(tracker.reported, 5);

    await tester.pumpWidget(build(7));
    await tester.pump();
    tracker.dispose();
    tracker.check();
    tracker.scheduleCheck();
    await tester.pump(const Duration(seconds: 2));
    expect(seen, [5]);
  });

  testWidgets('track cache tolerates repository errors', (tester) async {
    final container = ProviderContainer(overrides: [libraryRepositoryProvider.overrideWithValue(_ThrowingRepo())]);
    addTearDown(container.dispose);
    await container.read(queueTrackCacheProvider.notifier).ensure([1, 2]);
    expect(container.read(queueTrackCacheProvider), isEmpty);
    await container.read(queueTrackCacheProvider.notifier).ensure(const []);
  });

  testWidgets('/queue route slides up over the shell', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final playback = QueuePlayback();
    playback.queue.setQueue(queueTracks([1, 2]));
    final router = buildAppRouter();
    addTearDown(router.dispose);
    await tester.pumpWidget(
      ProviderScope(
        overrides: fakeOverrides(queueLibrary(3), playback),
        child: MaterialApp.router(
          routerConfig: router,
          theme: buildDarkTheme(),
          locale: const Locale('ru'),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
        ),
      ),
    );
    await tester.pumpAndSettle();
    unawaited(router.push<void>('/queue'));
    await tester.pumpAndSettle();
    expect(find.byType(QueueScreen), findsOneWidget);
    expect(find.text('Track 2'), findsOneWidget);
    final context = tester.element(find.byType(QueueScreen));
    expect(GoRouter.of(context).canPop(), isTrue);
    await tester.tap(find.bySemanticsLabel('Назад к плееру'));
    await tester.pumpAndSettle();
    expect(find.byType(QueueScreen), findsNothing);
  });
}

class _ThrowingRepo extends FakeLibraryRepository {
  _ThrowingRepo() : super(items: const []);

  @override
  Future<List<Track>> tracksByIds(List<int> ids) => Future.error(StateError('db'));
}
