import 'package:flutter/material.dart' hide RepeatMode;
import 'package:flutter/semantics.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:oxwald_app/features/player/player_providers.dart';
import 'package:oxwald_app/l10n/l10n.dart';
import 'package:oxwald_app/ui/widgets/widgets.dart';
import 'package:oxwald_core/oxwald_core.dart';
import 'package:oxwald_player/oxwald_player.dart';

import '../../helpers.dart';
import 'queue_harness.dart';

void main() {
  late AppLocalizations l10n;
  late QueuePlayback playback;
  late QueueController q;
  late RecordedCallbacks rec;

  setUpAll(() async => l10n = await loadL10n('ru'));

  setUp(() {
    playback = QueuePlayback();
    q = playback.queue;
    rec = RecordedCallbacks();
  });

  /// Current track 1, «Далее из: Мой плейлист» 2..[count].
  void sourceQueue({int count = 6, String? label = 'Мой плейлист'}) =>
      q.setQueue(queueTracks([for (var i = 1; i <= count; i++) i]), sourceLabel: label);

  Future<void> pump(WidgetTester tester, {int library = 40, double textScale = 1.0}) => pumpQueue(
    tester,
    playback: playback,
    repo: queueLibrary(library),
    callbacks: rec.callbacks,
    textScale: textScale,
  );

  Finder rowOf(String title) => find.ancestor(of: find.text(title), matching: find.byType(Dismissible));

  group('sections', () {
    testWidgets('now playing, added by you, next from', (tester) async {
      sourceQueue();
      q.playNext(queueTracks([10, 11]));
      await pump(tester);

      expect(find.text('СЕЙЧАС ИГРАЕТ'), findsOneWidget);
      expect(find.text('ДОБАВЛЕНО ВАМИ · 2'), findsOneWidget);
      expect(find.text('ДАЛЕЕ ИЗ: МОЙ ПЛЕЙЛИСТ'), findsOneWidget);
      expect(find.text('Track 1'), findsOneWidget);
      expect(find.text('Artist 1 · 3:20'), findsOneWidget);
      expect(find.text('Track 10'), findsOneWidget);
      expect(find.text(l10n.queueCountedInWave), findsNothing);
      expect(find.text(l10n.queueClearNext), findsOneWidget);
      expect(find.text(l10n.queueToPlaylist), findsOneWidget);
    });

    testWidgets('no label → «Далее»; recommendations section', (tester) async {
      sourceQueue(count: 3, label: null);
      q
        ..playNext(queueTracks([10]))
        ..setSourceMode(QueueSourceMode.recommendations)
        ..appendRecommendations(queueTracks([20, 21]));
      await pump(tester);

      expect(find.text('ДАЛЕЕ'), findsOneWidget);
      expect(find.text('РЕКОМЕНДАЦИИ'), findsOneWidget);
      expect(find.text(l10n.queueCountedInWave), findsOneWidget);
      expect(find.text('Track 20'), findsOneWidget);

      q.setSeeds([1, 2, 3]);
      await tester.pump();
      expect(find.text('ВОЛНА · ПО 3 ТРЕКАМ'), findsOneWidget);
    });

    testWidgets('fresh share note from waveFreshShareProvider', (tester) async {
      sourceQueue(count: 2);
      q
        ..setSourceMode(QueueSourceMode.recommendations)
        ..appendRecommendations(queueTracks([20]));
      await pumpQueue(
        tester,
        playback: playback,
        repo: queueLibrary(30),
        overrides: [waveFreshShareProvider.overrideWithValue(0.25)],
      );
      expect(find.text('новое ≈ 25%'), findsOneWidget);
    });

    testWidgets('empty queue', (tester) async {
      await pump(tester);
      expect(find.text(l10n.queueEmpty), findsOneWidget);
      expect(find.text(l10n.queueClearNext), findsNothing);
    });

    testWidgets('missing metadata shows placeholders and reacts to queue changes', (tester) async {
      sourceQueue(count: 3);
      await pump(tester, library: 0);
      expect(find.text('СЕЙЧАС ИГРАЕТ'), findsOneWidget);
      q.addToEnd(queueTracks([99]));
      await tester.pump();
      expect(q.state.upcoming.length, 3);
    });
  });

  group('rows', () {
    testWidgets('tap jumps to the item', (tester) async {
      sourceQueue();
      await pump(tester);
      final uid = q.state.upcoming[1].uid;
      await tester.tap(find.text('Track 3'));
      await tester.pump();
      expect(playback.lastOf('jumpTo')!.args['queueUid'], uid);
      expect(q.state.current!.trackId, 3);
      expect([for (final i in q.sections.history) i.trackId], [1, 2]);
      expect(find.text(l10n.queueHistory.toUpperCase()), findsOneWidget);
    });

    testWidgets('drag handle reorders upcoming items', (tester) async {
      sourceQueue();
      await pump(tester);
      expect(upcomingIds(q), [2, 3, 4, 5, 6]);
      final handle = find.descendant(of: rowOf('Track 2'), matching: find.byIcon(Icons.drag_indicator));
      final gesture = await tester.startGesture(tester.getCenter(handle));
      await tester.pump();
      for (var i = 0; i < 10; i++) {
        await gesture.moveBy(const Offset(0, 14));
        await tester.pump(const Duration(milliseconds: 16));
      }
      await gesture.up();
      await tester.pumpAndSettle();
      expect(upcomingIds(q).first, isNot(2));
      expect(upcomingIds(q), containsAll([2, 3, 4, 5, 6]));
      expect(upcomingIds(q).indexOf(2), greaterThan(0));
    });

    testWidgets('swipe left removes with undo', (tester) async {
      sourceQueue();
      await pump(tester);
      await tester.drag(rowOf('Track 3'), const Offset(-600, 0));
      await tester.pumpAndSettle();
      expect(upcomingIds(q), [2, 4, 5, 6]);
      expect(find.text('Убрано из очереди: 1'), findsOneWidget);

      await tester.tap(find.text(l10n.queueUndo));
      await tester.pumpAndSettle();
      expect(upcomingIds(q), [2, 3, 4, 5, 6]);
      expect(find.text('Track 3'), findsOneWidget);
    });

    testWidgets('swipe right plays next (moves into «Добавлено вами»)', (tester) async {
      sourceQueue();
      await pump(tester);
      await tester.drag(rowOf('Track 5'), const Offset(600, 0));
      await tester.pumpAndSettle();
      expect(upcomingIds(q), [5, 2, 3, 4, 6]);
      expect(q.sections.addedByYou.map((i) => i.trackId), [5]);
      expect(find.text('ДОБАВЛЕНО ВАМИ · 1'), findsOneWidget);
    });

    testWidgets('track menu actions', (tester) async {
      sourceQueue();
      await pump(tester);

      Future<void> menu(String title, String action) async {
        await tester.tap(find.descendant(of: rowOf(title), matching: findIconButton(l10n.commonTrackActions)));
        await tester.pumpAndSettle();
        expect(find.text('Artist ${title.split(' ').last} · 3:20'), findsWidgets);
        await tester.tap(find.text(action));
        await tester.pumpAndSettle();
      }

      await menu('Track 2', l10n.queueMoveToEnd);
      expect(upcomingIds(q), [3, 4, 5, 6, 2]);
      await menu('Track 6', l10n.queuePlayNext);
      expect(upcomingIds(q), [6, 3, 4, 5, 2]);
      await menu('Track 4', l10n.queueRemove);
      expect(upcomingIds(q), [6, 3, 5, 2]);
      expect(find.text(l10n.queueUndo), findsOneWidget);
      await menu('Track 3', l10n.musicMenuGoToArtist);
      expect(rec.artists, ['Artist 3']);
      await menu('Track 3', l10n.musicMenuGoToAlbum);
      expect(rec.albums, [('Album 3', 'Artist 3')]);
      await menu('Track 5', l10n.queueSimilar);
      expect(rec.similar, [5]);

      // Dismissing the sheet does nothing.
      await tester.tap(find.descendant(of: rowOf('Track 5'), matching: findIconButton(l10n.commonTrackActions)));
      await tester.pumpAndSettle();
      await tester.tapAt(const Offset(195, 40));
      await tester.pumpAndSettle();
      expect(upcomingIds(q), [6, 3, 5, 2]);
    });
  });

  group('multiselect', () {
    Future<void> select(WidgetTester tester, List<String> titles) async {
      await tester.longPress(find.text(titles.first));
      await tester.pump();
      for (final t in titles.skip(1)) {
        await tester.tap(find.text(t));
        await tester.pump();
      }
    }

    testWidgets('long press enters selection; tap toggles; cancel', (tester) async {
      sourceQueue();
      await pump(tester);
      await select(tester, ['Track 2', 'Track 4']);
      expect(find.text('Выбрано: 2'), findsOneWidget);
      expect(find.byIcon(Icons.drag_indicator), findsNothing);
      await tester.tap(find.text('Track 4'));
      await tester.pump();
      expect(find.text('Выбрано: 1'), findsOneWidget);
      expect(playback.callsOf('jumpTo'), isEmpty);
      await tester.tap(findIconButton(l10n.selectionCancel));
      await tester.pump();
      expect(find.text(l10n.queueTitle), findsOneWidget);
    });

    testWidgets('system back clears the selection first', (tester) async {
      sourceQueue();
      await pump(tester);
      await select(tester, ['Track 2']);
      await tester.binding.handlePopRoute();
      await tester.pump();
      expect(find.textContaining('Выбрано'), findsNothing);
    });

    testWidgets('move to end / start', (tester) async {
      sourceQueue();
      await pump(tester);
      await select(tester, ['Track 3', 'Track 2']);
      await tester.tap(findIconButton(l10n.queueMoveToEnd));
      await tester.pump();
      expect(upcomingIds(q), [4, 5, 6, 2, 3]);
      expect(find.textContaining('Выбрано'), findsNothing);

      await select(tester, ['Track 6']);
      await tester.tap(findIconButton(l10n.queueMoveToStart));
      await tester.pump();
      expect(upcomingIds(q), [6, 4, 5, 2, 3]);
    });

    testWidgets('remove with undo; add to playlist', (tester) async {
      sourceQueue();
      await pump(tester);
      await select(tester, ['Track 2', 'Track 5']);
      await tester.tap(findIconButton(l10n.queueDelete));
      await tester.pumpAndSettle();
      expect(upcomingIds(q), [3, 4, 6]);
      expect(find.text('Убрано из очереди: 2'), findsOneWidget);
      await tester.tap(find.text(l10n.queueUndo));
      await tester.pumpAndSettle();
      expect(upcomingIds(q), [2, 3, 4, 5, 6]);

      await select(tester, ['Track 6', 'Track 3']);
      await tester.tap(findIconButton(l10n.selectionAddToPlaylist));
      await tester.pump();
      expect(rec.addToPlaylist, [
        [3, 6],
      ]);
    });

    testWidgets('selection drops items that left the queue', (tester) async {
      sourceQueue();
      await pump(tester);
      await select(tester, ['Track 2', 'Track 3']);
      q.remove(q.state.upcoming.first.uid);
      await tester.pump();
      expect(find.text('Выбрано: 1'), findsOneWidget);
    });
  });

  group('top and bottom actions', () {
    testWidgets('clear upcoming with undo', (tester) async {
      sourceQueue();
      await pump(tester);
      await tester.tap(find.text(l10n.queueClearNext));
      await tester.pumpAndSettle();
      expect(q.state.upcoming, isEmpty);
      expect(find.text('Track 2'), findsNothing);
      await tester.tap(find.text(l10n.queueUndo));
      await tester.pumpAndSettle();
      expect(upcomingIds(q), [2, 3, 4, 5, 6]);
    });

    testWidgets('«В плейлист» saves the queue snapshot', (tester) async {
      sourceQueue(count: 4);
      q.playNext(queueTracks([9]));
      await pump(tester);
      await tester.tap(find.text(l10n.queueToPlaylist));
      await tester.pump();
      expect(rec.saved, [
        [1, 9, 2, 3, 4],
      ]);
    });

    testWidgets('chips drive modes through the facade', (tester) async {
      sourceQueue();
      await pump(tester);
      await tester.tap(find.text(l10n.queueWave));
      await tester.pump();
      expect(playback.lastOf('setSourceMode')!.args['mode'], QueueSourceMode.recommendations);
      await tester.tap(find.text(l10n.queueWave));
      await tester.pump();
      expect(q.state.source, QueueSourceMode.normal);

      await tester.tap(find.text(l10n.queueShuffle));
      await tester.pump();
      expect(q.state.order, QueueOrder.shuffle);
      await tester.tap(find.text(l10n.queueShuffle));
      await tester.pump();
      expect(q.state.order, QueueOrder.sequential);

      await tester.tap(find.text(l10n.queueRepeatOff));
      await tester.pump();
      expect(q.state.repeat, RepeatMode.all);
      await tester.tap(find.text(l10n.queueRepeatAll));
      await tester.pump();
      expect(q.state.repeat, RepeatMode.one);
      await tester.tap(find.text(l10n.queueRepeatOne));
      await tester.pump();
      expect(q.state.repeat, RepeatMode.off);
    });

    testWidgets('«Ещё» menu: reshuffle, clear, save, hide', (tester) async {
      sourceQueue();
      q.setOrder(QueueOrder.shuffle);
      await pump(tester);

      Future<void> more(String label) async {
        await tester.tap(findIconButton(l10n.queueMore));
        await tester.pumpAndSettle();
        await tester.tap(find.text(label).last);
        await tester.pumpAndSettle();
      }

      await more(l10n.queueReshuffle);
      expect(playback.callsOf('reshuffle'), hasLength(1));
      await more(l10n.queueSaveAsPlaylist);
      expect(rec.saved.single, hasLength(6));
      await more(l10n.queueHideShuffled);
      expect(q.state.hidden, isTrue);
      expect(find.text(l10n.queueSurpriseTitle), findsOneWidget);

      q.setHidden(false);
      await tester.pump();
      await more(l10n.queueClearNext);
      expect(q.state.upcoming, isEmpty);

      // The switch inside the sheet toggles too.
      await tester.tap(findIconButton(l10n.queueMore));
      await tester.pumpAndSettle();
      expect(find.text(l10n.queueClearNext), findsOneWidget, reason: 'only the bottom bar button');
      await tester.tap(find.descendant(of: find.byType(BottomSheet), matching: find.byType(AppSwitch)));
      await tester.pumpAndSettle();
      expect(q.state.hidden, isTrue);
    });

    testWidgets('back button pops', (tester) async {
      sourceQueue();
      await pump(tester);
      await tester.tap(findIconButton(l10n.queueBackToPlayer));
      await tester.pump();
      expect(tester.takeException(), isNull);
    });
  });

  group('history', () {
    double topOf(WidgetTester t, String text) => t.getTopLeft(find.text(text)).dy;

    testWidgets('no history before the first track', (tester) async {
      sourceQueue();
      await pump(tester);
      expect(find.text(l10n.queueHistory.toUpperCase()), findsNothing);
    });

    testWidgets('played items sit above «Сейчас играет» in chronological order; it opens at the top; tap jumps', (
      tester,
    ) async {
      sourceQueue(count: 30);
      final third = q.state.items[3].uid;
      q.jumpTo(third);
      await pump(tester, library: 40);

      // «Сейчас играет» is at the top of the viewport, history is scrolled out above.
      final viewportTop = tester.getTopLeft(find.byKey(const ValueKey('queueScroll'))).dy;
      expect(find.text('СЕЙЧАС ИГРАЕТ'), findsOneWidget);
      expect(topOf(tester, 'СЕЙЧАС ИГРАЕТ'), lessThanOrEqualTo(viewportTop + 24));
      if (find.text('Track 1').evaluate().isNotEmpty) {
        expect(tester.getBottomLeft(find.text('Track 1')).dy, lessThanOrEqualTo(viewportTop));
      }

      await tester.drag(find.byKey(const ValueKey('queueScroll')), const Offset(0, 600));
      await tester.pump();
      expect(find.text(l10n.queueHistory.toUpperCase()), findsOneWidget);
      expect(find.text('Track 1'), findsOneWidget);
      expect(topOf(tester, l10n.queueHistory.toUpperCase()), lessThan(topOf(tester, 'Track 1')));
      expect(topOf(tester, 'Track 1'), lessThan(topOf(tester, 'Track 2')));
      expect(topOf(tester, 'Track 2'), lessThan(topOf(tester, 'Track 3')));
      expect(topOf(tester, 'Track 3'), lessThan(topOf(tester, 'СЕЙЧАС ИГРАЕТ')));
      expect(topOf(tester, 'СЕЙЧАС ИГРАЕТ'), lessThan(topOf(tester, 'Track 4')));
      expect(tester.widget<Opacity>(find.byKey(ValueKey('history-${q.state.items[0].uid}'))).opacity, lessThan(1));

      await tester.tap(find.text('Track 2'));
      await tester.pump();
      expect(playback.lastOf('jumpTo')!.args['queueUid'], q.state.items[1].uid);
    });

    testWidgets('history items have drag handles and can be dragged down into upcoming', (tester) async {
      sourceQueue(count: 10);
      q.jumpTo(q.state.items[3].uid); // history: [1, 2, 3], current: 4, upcoming: [5..10]
      await pump(tester, library: 20);
      await tester.drag(find.byKey(const ValueKey('queueScroll')), const Offset(0, 600));
      await tester.pumpAndSettle();

      final handle = find.descendant(of: rowOf('Track 2'), matching: find.byIcon(Icons.drag_indicator));
      expect(handle, findsOneWidget);
      expect(find.descendant(of: rowOf('Track 2'), matching: findIconButton(l10n.commonTrackActions)), findsOneWidget);

      final gesture = await tester.startGesture(tester.getCenter(handle));
      await tester.pump();
      for (var i = 0; i < 20; i++) {
        await gesture.moveBy(const Offset(0, 14));
        await tester.pump(const Duration(milliseconds: 16));
      }
      await gesture.up();
      await tester.pumpAndSettle();

      expect(q.state.current!.trackId, 4);
      expect(upcomingIds(q), contains(2));
      expect([for (final i in q.sections.history) i.trackId], isNot(contains(2)));
    });

    testWidgets('history items support swipe right to play next and menu actions', (tester) async {
      sourceQueue(count: 10);
      q.jumpTo(q.state.items[3].uid); // history: [1, 2, 3], current: 4, upcoming: [5..10]
      await pump(tester, library: 20);
      await tester.drag(find.byKey(const ValueKey('queueScroll')), const Offset(0, 600));
      await tester.pumpAndSettle();

      // Swipe right on Track 1 → Play Next.
      await tester.drag(rowOf('Track 1'), const Offset(600, 0));
      await tester.pumpAndSettle();
      expect(q.state.current!.trackId, 4);
      expect(upcomingIds(q).first, 1);
      expect(q.sections.addedByYou.map((i) => i.trackId), [1]);

      // Menu → Play Next on Track 2.
      await tester.tap(find.descendant(of: rowOf('Track 2'), matching: findIconButton(l10n.commonTrackActions)));
      await tester.pumpAndSettle();
      await tester.tap(find.text(l10n.queuePlayNext));
      await tester.pumpAndSettle();
      expect(q.sections.addedByYou.map((i) => i.trackId), [1, 2]);
      expect([for (final i in q.sections.history) i.trackId], [3]);
    });

    testWidgets('shown in hidden mode in chronological order and interactive', (tester) async {
      sourceQueue(count: 30);
      q
        ..setOrder(QueueOrder.shuffle)
        ..setHidden(true);
      q.jumpTo(q.state.active[3].uid);
      final h0 = q.sections.history[0].trackId;
      final h1 = q.sections.history[1].trackId;
      final h2 = q.sections.history[2].trackId;
      await pump(tester, library: 40);
      expect(q.view.concealed, isTrue);

      await tester.drag(find.byKey(const ValueKey('queueScroll')), const Offset(0, 600));
      await tester.pumpAndSettle();
      expect(find.text(l10n.queueHistory.toUpperCase()), findsOneWidget);
      expect(topOf(tester, 'Track $h0'), lessThan(topOf(tester, 'Track $h1')));
      expect(topOf(tester, 'Track $h1'), lessThan(topOf(tester, 'Track $h2')));
      expect(topOf(tester, 'Track $h2'), lessThan(topOf(tester, 'СЕЙЧАС ИГРАЕТ')));

      // Swipe right on a played item in hidden mode → moves to Added by you.
      await tester.drag(rowOf('Track $h0'), const Offset(600, 0));
      await tester.pumpAndSettle();
      expect(q.view.addedByYou.map((i) => i.trackId), contains(h0));
    });
  });

  group('hidden mode', () {
    testWidgets('only current, added by you, surprise card; show once; hide again', (tester) async {
      q.setQueue(queueTracks([for (var i = 1; i <= 214; i++) i]));
      q
        ..setOrder(QueueOrder.shuffle)
        ..playNext(queueTracks([300]))
        ..setHidden(true);
      await pump(tester, library: 300);

      expect(find.text('СЕЙЧАС ИГРАЕТ'), findsOneWidget);
      expect(find.text('ДОБАВЛЕНО ВАМИ · 1'), findsOneWidget);
      expect(find.text('Artist 300 · следующий'), findsOneWidget);
      expect(find.text(l10n.queueSurpriseTitle), findsOneWidget);
      expect(
        find.text('Ещё 213 треков из «Все треки» в случайном порядке. Каждый прозвучит один раз.'),
        findsOneWidget,
      );
      expect(find.text(l10n.queueClearNext), findsNothing);
      expect(find.byIcon(Icons.drag_indicator), findsNothing);

      await tester.tap(find.text(l10n.queueReshuffle));
      await tester.pump();
      expect(playback.callsOf('reshuffle'), hasLength(1));

      await tester.tap(find.text(l10n.queueShowOnce));
      await tester.pump();
      expect(q.isRevealed, isTrue);
      expect(find.text(l10n.queueSurpriseTitle), findsNothing);
      expect(find.text('ДАЛЕЕ'), findsOneWidget);

      await tester.tap(find.text(l10n.queueHideAgain));
      await tester.pump();
      expect(find.text(l10n.queueSurpriseTitle), findsOneWidget);
    });

    testWidgets('editable added-by-you block and the switch card', (tester) async {
      sourceQueue(count: 5, label: 'Плейлист');
      q
        ..playNext(queueTracks([30, 31]))
        ..setHidden(true);
      await pump(tester);
      expect(find.textContaining('из «Плейлист»'), findsOneWidget);
      expect(find.text(l10n.queueReshuffle), findsNothing, reason: 'sequential order');

      await tester.tap(findIconButton(l10n.queueRemove).first);
      await tester.pumpAndSettle();
      expect(q.view.addedByYou.map((i) => i.trackId), [31]);
      expect(find.text(l10n.queueUndo), findsOneWidget);

      await tester.tap(find.text('Track 31'));
      await tester.pump();
      expect(q.state.current!.trackId, 31);
      await tester.pump(const Duration(seconds: 5));
      await tester.pumpAndSettle();

      await tester.tap(find.bySemanticsLabel(RegExp(l10n.queueHideShuffled)));
      await tester.pump();
      expect(q.state.hidden, isFalse);
      expect(find.text(l10n.queueSurpriseTitle), findsNothing);
    });

    testWidgets('shuffle shows the hide switch at the end of the list', (tester) async {
      sourceQueue(count: 3);
      q.setOrder(QueueOrder.shuffle);
      await pump(tester);
      expect(find.text(l10n.queueHideShuffled), findsOneWidget);
      await tester.tap(find.bySemanticsLabel(RegExp(l10n.queueHideShuffled)));
      await tester.pump();
      expect(q.state.hidden, isTrue);
      expect(find.text(l10n.queueSurpriseTitle), findsOneWidget);
    });

    testWidgets('hidden with nothing upcoming has no card', (tester) async {
      sourceQueue(count: 1);
      q.setHidden(true);
      await pump(tester);
      expect(find.text(l10n.queueSurpriseTitle), findsNothing);
    });

    testWidgets('hidden and empty', (tester) async {
      q.setHidden(true);
      await pump(tester);
      expect(find.text(l10n.queueEmpty), findsOneWidget);
    });
  });

  group('seen tracking (§8.1.3)', () {
    void withRecommendations({int source = 3, int recs = 4}) {
      sourceQueue(count: source);
      q
        ..setSourceMode(QueueSourceMode.recommendations)
        ..appendRecommendations(queueTracks([for (var i = 0; i < recs; i++) 100 + i]));
    }

    testWidgets('reports after 1 s on screen', (tester) async {
      withRecommendations();
      await pumpQueue(tester, playback: playback, repo: queueLibrary(200), callbacks: rec.callbacks);
      await tester.pump(const Duration(milliseconds: 900));
      expect(rec.seen, isEmpty);
      await tester.pump(const Duration(milliseconds: 200));
      // Active: 1 (current), 2, 3, recs at 3..6.
      expect(rec.seen, [6]);
      await tester.pump(const Duration(seconds: 2));
      expect(rec.seen, [6], reason: 'reported once');
    });

    testWidgets('not reported when scrolled away before 1 s; reported after dwelling', (tester) async {
      withRecommendations(source: 40, recs: 3);
      await pumpQueue(tester, playback: playback, repo: queueLibrary(200), callbacks: rec.callbacks);
      await tester.pump(const Duration(seconds: 2));
      expect(rec.seen, isEmpty, reason: 'recommendations are below the fold');

      final position = tester.state<ScrollableState>(find.byType(Scrollable).first).position;
      Future<void> jump(double to) async {
        position.jumpTo(to);
        await tester.pump();
      }

      await jump(position.maxScrollExtent);
      expect(find.text('Track 100'), findsOneWidget);
      await tester.pump(const Duration(milliseconds: 900));
      await jump(0);
      await tester.pump(const Duration(seconds: 2));
      expect(rec.seen, isEmpty);

      await jump(position.maxScrollExtent);
      await tester.pump(const Duration(milliseconds: 1100));
      expect(rec.seen, [42]);
    });

    testWidgets('hidden queue never reports', (tester) async {
      withRecommendations();
      q.setHidden(true);
      await pumpQueue(tester, playback: playback, repo: queueLibrary(200), callbacks: rec.callbacks);
      await tester.pump(const Duration(seconds: 3));
      expect(rec.seen, isEmpty);
    });
  });

  group('accessibility & scale', () {
    testWidgets('large font 2.0 renders without overflow', (tester) async {
      sourceQueue();
      q
        ..setOrder(QueueOrder.shuffle)
        ..playNext(queueTracks([10]));
      await pump(tester, textScale: 2.0);
      expect(tester.takeException(), isNull);
      await tester.longPress(find.text('Track 10'));
      await tester.pump();
      expect(tester.takeException(), isNull);
      await tester.tap(findIconButton(l10n.selectionCancel));
      q.setHidden(true);
      await tester.pump();
      await tester.drag(find.byType(CustomScrollView), const Offset(0, -600));
      await tester.pumpAndSettle();
      expect(find.text(l10n.queueSurpriseTitle), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('semantics: drag handle label, custom actions', (tester) async {
      final handle = tester.ensureSemantics();
      sourceQueue();
      await pump(tester);
      expect(find.bySemanticsLabel(l10n.queueDrag), findsNWidgets(5));
      expect(find.bySemanticsLabel(l10n.queueBackToPlayer), findsOneWidget);

      final labels = customActionLabels(tester, 'Track 3');
      expect(labels, containsAll([l10n.queuePlayNext, l10n.queueRemove, l10n.queueMoveUp, l10n.queueMoveDown]));
      expect(customActionLabels(tester, 'Track 2'), isNot(contains(l10n.queueMoveUp)));
      expect(customActionLabels(tester, 'Track 6'), isNot(contains(l10n.queueMoveDown)));

      void perform(String label) => performCustomAction(tester, 'Track 3', label);

      perform(l10n.queueMoveDown);
      await tester.pump();
      expect(upcomingIds(q), [2, 4, 3, 5, 6]);
      perform(l10n.queueMoveUp);
      await tester.pump();
      expect(upcomingIds(q), [2, 3, 4, 5, 6]);
      perform(l10n.queuePlayNext);
      await tester.pump();
      expect(upcomingIds(q), [3, 2, 4, 5, 6]);
      handle.dispose();
    });

    testWidgets('semantics remove action', (tester) async {
      final handle = tester.ensureSemantics();
      sourceQueue(count: 3);
      await pump(tester);
      performCustomAction(tester, 'Track 3', l10n.queueRemove);
      await tester.pumpAndSettle();
      expect(upcomingIds(q), [2]);
      handle.dispose();
    });
  });

  testWidgets('5 000 items: lazy rows, smooth scroll', (tester) async {
    q.setQueue(queueTracks([for (var i = 1; i <= 5000; i++) i]), sourceLabel: 'Все треки');
    await pumpQueue(tester, playback: playback, repo: queueLibrary(5000), callbacks: rec.callbacks);
    expect(find.byType(Dismissible).evaluate().length, lessThan(40));
    await tester.fling(find.byType(CustomScrollView), const Offset(0, -3000), 5000);
    await tester.pumpAndSettle();
    expect(find.byType(Dismissible).evaluate().length, lessThan(40));
    expect(tester.takeException(), isNull);
  });
}

SemanticsNode _actionNode(WidgetTester tester, String title) {
  var node = tester.getSemantics(find.text(title));
  while (node.getSemanticsData().customSemanticsActionIds?.isEmpty ?? true) {
    node = node.parent!;
  }
  return node;
}

/// Custom semantics action labels of the row showing [title].
List<String> customActionLabels(WidgetTester tester, String title) => [
  for (final id in _actionNode(tester, title).getSemanticsData().customSemanticsActionIds!)
    CustomSemanticsAction.getAction(id)!.label!,
];

/// Performs the custom action [label] on the row showing [title].
void performCustomAction(WidgetTester tester, String title, String label) {
  final node = _actionNode(tester, title);
  final id = node.getSemanticsData().customSemanticsActionIds!.firstWhere(
    (i) => CustomSemanticsAction.getAction(i)!.label == label,
  );
  node.owner!.performAction(node.id, SemanticsAction.customAction, id);
}
