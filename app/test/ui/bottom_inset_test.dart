import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:oxwald_app/app.dart';
import 'package:oxwald_app/domain/equalizer.dart' show MemoryEqualizerStore;
import 'package:oxwald_app/domain/providers.dart';
import 'package:oxwald_app/features/books/books_screen.dart';
import 'package:oxwald_app/features/equalizer/eq_screen.dart';
import 'package:oxwald_app/features/music/music_providers.dart';
import 'package:oxwald_app/features/player/background/mood_providers.dart';
import 'package:oxwald_app/features/playlists/playlist_screen.dart';
import 'package:oxwald_app/features/playlists/playlists_screen.dart';
import 'package:oxwald_app/features/stats/stats_screen.dart';
import 'package:oxwald_app/features/transfer/transfer_screen.dart';
import 'package:oxwald_app/domain/transfer.dart';
import 'package:oxwald_app/domain/playlists.dart';
import 'package:oxwald_app/router/app_router.dart';
import 'package:oxwald_app/ui/widgets/widgets.dart';
import 'package:oxwald_platform/oxwald_platform.dart' show OutputDevice;

import '../fakes/fakes.dart';
import '../features/books/books_harness.dart';
import '../features/equalizer/fake_eq_engine.dart';
import '../features/music/music_grouping_harness.dart';
import '../features/music/music_harness.dart';
import '../features/player/player_test_utils.dart';
import '../features/playlists/playlists_harness.dart';
import '../features/queue/queue_harness.dart';
import '../features/settings/settings_harness.dart';
import '../features/stats/stats_harness.dart';
import '../features/transfer/transfer_support.dart';
import '../helpers.dart';

/// Every scrollable list screen must end with its last row fully above the bottom UI: the system navigation bar on
/// pushed screens (simulated with a 34 px view inset), plus the mini player and the bottom nav inside the tab shell.
void main() {
  /// Short screen so even small fixtures scroll.
  void shrink(WidgetTester tester, [Size size = const Size(390, 560)]) => tester.view.physicalSize = size;

  group('pushed screens keep the last row above the system inset', () {
    testWidgets('playlist page (mood auto playlist)', (tester) async {
      setSystemBottomInset(tester);
      final h = PlaylistsHarness();
      h.repo.seed('calm', isAuto: true, kind: AutoPlaylistKind.moodCalm, trackIds: [for (var i = 1; i <= 12; i++) i]);
      await h.pump(tester, const PlaylistScreen(playlistId: 1));
      await expectEndClearOf(tester);
      expect(find.text('Song 12'), findsOneWidget);
    });

    testWidgets('playlists tab root', (tester) async {
      setSystemBottomInset(tester);
      final h = PlaylistsHarness();
      for (var i = 0; i < 14; i++) {
        h.repo.seed('Плейлист $i', trackIds: [1, 2]);
      }
      await h.pump(tester, const PlaylistsScreen());
      await expectEndClearOf(tester);
    });

    testWidgets('books shelf', (tester) async {
      setSystemBottomInset(tester);
      final h = BooksHarness(
        repo: FakeBooksRepository.of([
          for (var i = 1; i <= 12; i++)
            fakeBook(i, title: 'Книга $i', totalMs: 5 * hour, positionMs: hour, updatedAt: i),
        ]),
      );
      await pumpBooks(tester, h, const BooksScreen());
      await expectEndClearOf(tester);
    });

    testWidgets('settings', (tester) async {
      setSystemBottomInset(tester);
      final h = SettingsHarness();
      await h.pump(tester);
      await expectEndClearOf(tester);
    });

    testWidgets('stats', (tester) async {
      setSystemBottomInset(tester);
      final repo = FakeStatsRepository(
        userStatsFor: (p, shift) => sampleStats(period: p, shift: shift),
      );
      await pumpStats(tester, const StatsScreen(), repo: repo);
      await expectEndClearOf(tester);
    });

    testWidgets('equalizer', (tester) async {
      setSystemBottomInset(tester);
      final devices = StreamController<OutputDevice>.broadcast();
      final books = StreamController<bool>.broadcast();
      final container = ProviderContainer(
        overrides: [
          equalizerEngineProvider.overrideWithValue(FakeEqualizerEngine()),
          equalizerStoreProvider.overrideWithValue(MemoryEqualizerStore()),
          equalizerDevicesProvider.overrideWithValue(devices.stream),
          equalizerBookModeProvider.overrideWithValue(books.stream),
        ],
      );
      addTearDown(container.dispose);
      addTearDown(devices.close);
      addTearDown(books.close);
      await pumpApp(
        tester,
        UncontrolledProviderScope(container: container, child: const EqualizerScreen()),
        wrapInScaffold: false,
      );
      await tester.pumpAndSettle();
      shrink(tester, const Size(390, 700));
      await tester.pump();
      await expectEndClearOf(tester);
    });

    testWidgets('transfer', (tester) async {
      setSystemBottomInset(tester);
      final fake = FakeTransferService(
        overviewValue: const TransferOverview(
          events: 1,
          ratings: 1,
          playlists: 1,
          books: 1,
          analyzedTracks: 1,
          folders: ['/storage/emulated/0/Music'],
        ),
      );
      await pumpApp(
        tester,
        ProviderScope(overrides: [transferServiceProvider.overrideWithValue(fake)], child: const TransferScreen()),
        wrapInScaffold: false,
      );
      await tester.pump();
      shrink(tester, const Size(390, 520));
      await tester.pump();
      await expectEndClearOf(tester);
    });

    testWidgets('queue', (tester) async {
      final playback = QueuePlayback();
      playback.queue.setQueue(queueTracks([for (var i = 1; i <= 30; i++) i]), sourceLabel: 'Мой плейлист');
      await pumpQueue(tester, playback: playback, repo: queueLibrary(40));
      // The bottom bar ("clear / save") sits below the list.
      final l10n = await loadL10n('ru');
      final barTop = tester.getTopLeft(find.text(l10n.queueClearNext)).dy;
      await expectEndClearOf(tester, limit: barTop);
    });

    testWidgets('music: all tracks', (tester) async {
      setSystemBottomInset(tester);
      final h = MusicHarness(
        items: [
          for (var i = 1; i <= 30; i++)
            TrackListItem(
              track: fakeTrack(i, title: 'Трек $i', artist: 'Артист $i'),
              plays: 0,
            ),
        ],
      );
      await h.pump(tester);
      await expectEndClearOf(tester);
    });

    for (final grouping in [MusicGrouping.artists, MusicGrouping.albums, MusicGrouping.folders]) {
      testWidgets('music: ${grouping.name}', (tester) async {
        setSystemBottomInset(tester);
        final h = groupingHarness()..repo.musicFolders = flatFolders;
        await pumpGrouping(tester, h, grouping);
        shrink(tester, Size(390, grouping == MusicGrouping.folders ? 300 : 380));
        await tester.pump();
        await expectEndClearOf(tester);
      });
    }
  });

  group('tab shell: mini player + bottom nav + system inset', () {
    testWidgets('playlists tab ends above the mini player', (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      setSystemBottomInset(tester);
      final h = PlaylistsHarness(playback: TestPlayback(initial: playingSnapshot()));
      for (var i = 0; i < 20; i++) {
        h.repo.seed('Плейлист $i', trackIds: [1, 2]);
      }
      final container = ProviderContainer(
        overrides: [
          ...h.overrides,
          moodBackgroundSettingsProvider.overrideWith(StaticMoodSettings.new),
          appRouterProvider.overrideWith((ref) {
            final r = buildAppRouter(
              initialTab: AppTab.playlists,
              tabBuilders: {AppTab.playlists: (_) => const PlaylistsScreen()},
            );
            ref.onDispose(r.dispose);
            return r;
          }),
        ],
      );
      addTearDown(container.dispose);
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const OxwaldApp(locale: Locale('ru')),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byType(MiniPlayer), findsOneWidget);
      final miniTop = tester.getTopLeft(find.byType(MiniPlayer)).dy;
      await expectEndClearOf(tester, limit: miniTop);
      final navLabel = find.text('Книги');
      expect(tester.getTopLeft(navLabel).dy, greaterThan(tester.getBottomLeft(find.byType(MiniPlayer)).dy));
      expect(tester.getBottomLeft(navLabel).dy, lessThanOrEqualTo(844 - 34));
    });
  });
}
