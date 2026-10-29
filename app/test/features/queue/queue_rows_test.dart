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
  group('buildUpcomingRows / reorderTarget', () {
    late QueueController q;
    setUp(() {
      q = QueueController()
        ..setQueue(queueTracks([1, 2, 3, 4]))
        ..playNext(queueTracks([10, 11]))
        ..setSourceMode(QueueSourceMode.recommendations)
        ..appendRecommendations(queueTracks([20]));
    });

    test('headers precede non-empty sections with active indices', () {
      final rows = buildUpcomingRows(q.sections, q.state.currentIndex);
      final kinds = [
        for (final r in rows) r is QueueHeaderRow ? 'h:${r.section.name}:${r.count}' : (r as QueueItemRow).activeIndex,
      ];
      expect(kinds, ['h:addedByYou:2', 1, 2, 'h:nextFrom:3', 3, 4, 5, 'h:recommendations:1', 6]);
    });

    test('maps list moves to active indices', () {
      final rows = buildUpcomingRows(q.sections, q.state.currentIndex);
      // Track 10 (row 1) → final row 6, after track 4.
      final uid10 = (rows[1] as QueueItemRow).item.uid;
      expect(reorderTarget(rows, 0, 1, 6), (uid: uid10, toIndex: 5));
      // Track 4 (row 6) → top of the list (row 0, before the header).
      final t = reorderTarget(rows, 0, 6, 0)!;
      expect(t.toIndex, 1);
      q.move(t.uid, t.toIndex);
      expect([for (final i in q.state.upcoming) i.trackId], [4, 10, 11, 2, 3, 20]);
    });

    test('no-ops: header drag, same place, out of range', () {
      final rows = buildUpcomingRows(q.sections, q.state.currentIndex);
      expect(reorderTarget(rows, 0, 0, 3), isNull);
      expect(reorderTarget(rows, 0, 2, 2), isNull);
      expect(reorderTarget(rows, 0, 9, 1), isNull);
      expect(reorderTarget(rows, 0, -1, 1), isNull);
      // Past the next header lands on the same active position.
      expect(reorderTarget(rows, 0, 2, 3), isNull);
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
