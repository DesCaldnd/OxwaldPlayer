import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:oxwald_app/domain/playlists.dart';
import 'package:oxwald_app/features/playlists/playlist_screen.dart';
import 'package:oxwald_app/features/playlists/playlists_providers.dart';
import 'package:oxwald_core/oxwald_core.dart';

import '../../helpers.dart';
import 'playlists_harness.dart';

/// Manual playlist «Дорога» with tracks 1..5 (id 1) and an autoplaylist (id 2).
PlaylistsHarness seeded() {
  final h = PlaylistsHarness();
  h.repo.seed('Дорога', trackIds: [1, 2, 3, 4, 5]);
  h.repo.seed('liked', isAuto: true, kind: AutoPlaylistKind.liked, trackIds: [3, 1]);
  return h;
}

List<String> titles(WidgetTester tester) => [
  for (final w in tester.widgetList<Text>(find.textContaining('Song'))) w.data!,
];

Future<void> openMenu(WidgetTester tester, String key) async {
  await tester.tap(find.byKey(ValueKey(key)));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('header shows name, count, duration and the tracks', (tester) async {
    final h = seeded();
    await h.pump(tester, const PlaylistScreen(playlistId: 1));
    final l10n = await loadL10n('ru');
    expect(find.text('Дорога'), findsOneWidget);
    // 5 tracks, (181+182+183+184+185) s = 15.25 min -> 15 min
    expect(find.text(l10n.commonMetaJoin(l10n.commonTracks(5), l10n.commonDurationM(15))), findsOneWidget);
    expect(titles(tester), ['Song 1', 'Song 2', 'Song 3', 'Song 4', 'Song 5']);
    expect(find.byIcon(Icons.drag_handle), findsNWidgets(5));
    expect(find.text('Artist 1 · 3:01'), findsOneWidget);
  });

  testWidgets('empty playlist shows the empty hint', (tester) async {
    final h = PlaylistsHarness();
    h.repo.seed('Пусто');
    await h.pump(tester, const PlaylistScreen(playlistId: 1));
    final l10n = await loadL10n('ru');
    expect(find.text(l10n.playlistsEmpty), findsOneWidget);
  });

  testWidgets('unknown playlist shows not-found', (tester) async {
    final h = seeded();
    await h.pump(tester, const PlaylistScreen(playlistId: 99));
    final l10n = await loadL10n('ru');
    expect(find.text(l10n.playlistsNotFound), findsOneWidget);
  });

  testWidgets('play, shuffle and track tap start playback', (tester) async {
    final h = seeded();
    await h.pump(tester, const PlaylistScreen(playlistId: 1));
    await tester.tap(find.byKey(const ValueKey('playlistPlay')));
    await tester.pumpAndSettle();
    var call = h.playback.lastOf('playTracks')!;
    expect(call.args['trackIds'], [1, 2, 3, 4, 5]);
    expect(call.args['source'], PlaySource.playlist);
    await tester.tap(find.byKey(const ValueKey('playlistShuffle')));
    await tester.pumpAndSettle();
    expect(h.playback.lastOf('setOrder'), isNotNull);
    call = h.playback.lastOf('playTracks')!;
    expect(call.args['startIndex'], 4);
    expect(call.args['source'], PlaySource.shuffle);
    await tester.tap(find.text('Song 3'));
    await tester.pumpAndSettle();
    call = h.playback.lastOf('playTracks')!;
    expect(call.args['startIndex'], 2);
  });

  testWidgets('play on an empty playlist does nothing', (tester) async {
    final h = PlaylistsHarness();
    h.repo.seed('Пусто');
    await h.pump(tester, const PlaylistScreen(playlistId: 1));
    await tester.tap(find.byKey(const ValueKey('playlistPlay')));
    await tester.tap(find.byKey(const ValueKey('playlistShuffle')));
    await tester.pumpAndSettle();
    expect(h.playback.callsOf('playTracks'), isEmpty);
  });

  testWidgets('drag reorder moves the item', (tester) async {
    final h = seeded();
    await h.pump(tester, const PlaylistScreen(playlistId: 1));
    await tester.drag(find.byIcon(Icons.drag_handle).first, const Offset(0, 190));
    await tester.pumpAndSettle();
    final move = h.repo.callsOf('move').single.args;
    expect(move['itemId'], 1);
    expect(move['after'], 3);
    expect(move['before'], 4);
    expect(h.repo.idsOf(1), [2, 3, 1, 4, 5]);
    expect(titles(tester).take(3), ['Song 2', 'Song 3', 'Song 1']);
  });

  testWidgets('dropping in place does not move; moving up uses the next item', (tester) async {
    final h = seeded();
    await h.pump(tester, const PlaylistScreen(playlistId: 1));
    await tester.drag(find.byIcon(Icons.drag_handle).first, const Offset(0, 5));
    await tester.pumpAndSettle();
    expect(h.repo.callsOf('move'), isEmpty);
    await tester.drag(find.byIcon(Icons.drag_handle).at(3), const Offset(0, -100));
    await tester.pumpAndSettle();
    final move = h.repo.callsOf('move').single.args;
    expect(move['itemId'], 4);
    expect(move['after'], 1);
    expect(move['before'], 2);
    expect(h.repo.idsOf(1), [1, 4, 2, 3, 5]);
  });

  testWidgets('moving to the very top has no predecessor', (tester) async {
    final h = seeded();
    await h.pump(tester, const PlaylistScreen(playlistId: 1));
    await tester.drag(find.byIcon(Icons.drag_handle).at(3), const Offset(0, -150));
    await tester.pumpAndSettle();
    final move = h.repo.callsOf('move').single.args;
    expect(move['itemId'], 4);
    expect(move['after'], isNull);
    expect(move['before'], 1);
  });

  testWidgets('swipe removes the track', (tester) async {
    final h = seeded();
    await h.pump(tester, const PlaylistScreen(playlistId: 1));
    final l10n = await loadL10n('ru');
    await tester.drag(find.text('Song 2'), const Offset(-600, 0));
    await tester.pumpAndSettle();
    expect(h.repo.callsOf('removeItems').single.args['itemIds'], [2]);
    expect(h.repo.idsOf(1), [1, 3, 4, 5]);
    expect(find.text('Song 2'), findsNothing);
    expect(find.text(l10n.commonDelete), findsNothing);
  });

  testWidgets('semantics action removes the track', (tester) async {
    final handle = tester.ensureSemantics();
    final h = seeded();
    await h.pump(tester, const PlaylistScreen(playlistId: 1));
    final l10n = await loadL10n('ru');
    final node = tester.getSemantics(find.text('Song 4'));
    var found = false;
    void visit(SemanticsNode n) {
      if (n.getSemanticsData().customSemanticsActionIds?.isNotEmpty ?? false) {
        final id = n.getSemanticsData().customSemanticsActionIds!.first;
        if (CustomSemanticsAction.getAction(id)!.label == l10n.commonDelete && n.label.contains('Song 4')) {
          found = true;
          // ignore: invalid_use_of_protected_member
          SemanticsBinding.instance.performSemanticsAction(
            SemanticsActionEvent(
              type: SemanticsAction.customAction,
              viewId: tester.view.viewId,
              nodeId: n.id,
              arguments: id,
            ),
          );
        }
      }
      n.visitChildren((c) {
        visit(c);
        return true;
      });
    }

    var root = node;
    while (root.parent != null) {
      root = root.parent!;
    }
    visit(root);
    expect(found, isTrue);
    await tester.pumpAndSettle();
    expect(h.repo.idsOf(1), [1, 2, 3, 5]);
    handle.dispose();
  });

  testWidgets('sort menu orders by title/duration and disables drag', (tester) async {
    final h = PlaylistsHarness();
    h.repo.seed('Mix', trackIds: [10, 2, 7]);
    await h.pump(tester, const PlaylistScreen(playlistId: 1));
    expect(titles(tester), ['Song 10', 'Song 2', 'Song 7']);
    await openMenu(tester, 'playlistSortMenu');
    await tester.tap(find.byKey(const ValueKey('sort-title')));
    await tester.pumpAndSettle();
    expect(titles(tester), ['Song 2', 'Song 7', 'Song 10']);
    expect(find.byIcon(Icons.drag_handle), findsNothing);
    await openMenu(tester, 'playlistSortMenu');
    await tester.tap(find.byKey(const ValueKey('sort-duration')));
    await tester.pumpAndSettle();
    expect(titles(tester), ['Song 2', 'Song 7', 'Song 10']);
    await openMenu(tester, 'playlistSortMenu');
    await tester.tap(find.byKey(const ValueKey('sort-artist')));
    await tester.pumpAndSettle();
    // Artist 1 (7, 10) before Artist 2 (2)
    expect(titles(tester), ['Song 7', 'Song 10', 'Song 2']);
    await openMenu(tester, 'playlistSortMenu');
    await tester.tap(find.byKey(const ValueKey('sort-dateAdded')));
    await tester.pumpAndSettle();
    expect(titles(tester).length, 3);
    await openMenu(tester, 'playlistSortMenu');
    await tester.tap(find.byKey(const ValueKey('sort-manual')));
    await tester.pumpAndSettle();
    expect(titles(tester), ['Song 10', 'Song 2', 'Song 7']);
    expect(find.byIcon(Icons.drag_handle), findsNWidgets(3));
  });

  testWidgets('rename through the menu', (tester) async {
    final h = seeded();
    await h.pump(tester, const PlaylistScreen(playlistId: 1));
    final l10n = await loadL10n('ru');
    await openMenu(tester, 'playlistMoreMenu');
    await tester.tap(find.text(l10n.playlistsRename));
    await tester.pumpAndSettle();
    expect(find.widgetWithText(TextField, 'Дорога'), findsOneWidget);
    await tester.enterText(find.byKey(const ValueKey('playlistNameField')), 'Трасса');
    await tester.tap(find.text(l10n.playlistsSave));
    await tester.pumpAndSettle();
    expect(h.repo.callsOf('rename').single.args['name'], 'Трасса');
    expect(find.text('Трасса'), findsOneWidget);
  });

  testWidgets('rename to the same name or cancel does nothing', (tester) async {
    final h = seeded();
    await h.pump(tester, const PlaylistScreen(playlistId: 1));
    final l10n = await loadL10n('ru');
    await openMenu(tester, 'playlistMoreMenu');
    await tester.tap(find.text(l10n.playlistsRename));
    await tester.pumpAndSettle();
    await tester.tap(find.text(l10n.playlistsSave));
    await tester.pumpAndSettle();
    await openMenu(tester, 'playlistMoreMenu');
    await tester.tap(find.text(l10n.playlistsRename));
    await tester.pumpAndSettle();
    await tester.tap(find.text(l10n.commonCancel));
    await tester.pumpAndSettle();
    expect(h.repo.callsOf('rename'), isEmpty);
  });

  testWidgets('delete asks for confirmation', (tester) async {
    final h = seeded();
    await h.pump(tester, const PlaylistScreen(playlistId: 1));
    final l10n = await loadL10n('ru');
    await openMenu(tester, 'playlistMoreMenu');
    await tester.tap(find.text(l10n.playlistsDelete));
    await tester.pumpAndSettle();
    expect(find.text(l10n.playlistsDeleteBody('Дорога')), findsOneWidget);
    await tester.tap(find.text(l10n.commonCancel));
    await tester.pumpAndSettle();
    expect(h.repo.exists(1), isTrue);
    await openMenu(tester, 'playlistMoreMenu');
    await tester.tap(find.text(l10n.playlistsDelete));
    await tester.pumpAndSettle();
    await tester.tap(find.text(l10n.commonDelete));
    await tester.pumpAndSettle();
    expect(h.repo.exists(1), isFalse);
  });

  testWidgets('delete failure keeps the page and reports', (tester) async {
    final h = seeded();
    await h.pump(tester, const PlaylistScreen(playlistId: 1));
    final l10n = await loadL10n('ru');
    h.repo.failWith = StateError('x');
    await openMenu(tester, 'playlistMoreMenu');
    await tester.tap(find.text(l10n.playlistsDelete));
    await tester.pumpAndSettle();
    await tester.tap(find.text(l10n.commonDelete));
    await tester.pumpAndSettle();
    expect(find.text(l10n.playlistsError), findsOneWidget);
    expect(h.repo.exists(1), isTrue);
  });

  testWidgets('change cover uses the picker', (tester) async {
    final h = seeded();
    await h.pump(tester, const PlaylistScreen(playlistId: 1));
    final l10n = await loadL10n('ru');
    await openMenu(tester, 'playlistMoreMenu');
    await tester.tap(find.text(l10n.playlistsChangeCover));
    await tester.pumpAndSettle();
    expect(h.repo.callsOf('setCover'), isEmpty);
    h.picker.coverImage = '/sd/cover.jpg';
    await openMenu(tester, 'playlistMoreMenu');
    await tester.tap(find.text(l10n.playlistsChangeCover));
    await tester.pumpAndSettle();
    expect(h.repo.callsOf('setCover').single.args['path'], '/sd/cover.jpg');
    expect(h.repo.summaryOf(1)!.customCover, '/sd/cover.jpg');
  });

  testWidgets('export writes into the picked directory', (tester) async {
    final h = seeded();
    await h.pump(tester, const PlaylistScreen(playlistId: 1));
    final l10n = await loadL10n('ru');
    await openMenu(tester, 'playlistMoreMenu');
    await tester.tap(find.text(l10n.playlistsExportM3u));
    await tester.pumpAndSettle();
    expect(h.repo.callsOf('exportM3u'), isEmpty);
    h.picker.exportDir = '/sd/out';
    await openMenu(tester, 'playlistMoreMenu');
    await tester.tap(find.text(l10n.playlistsExportM3u));
    await tester.pumpAndSettle();
    expect(h.repo.callsOf('exportM3u').single.args['dir'], '/sd/out');
    expect(find.text(l10n.playlistsExported('/sd/out/Дорога.m3u8')), findsOneWidget);
  });

  testWidgets('autoplaylist is read-only: no handles, swipe, rename or delete', (tester) async {
    final h = seeded();
    await h.pump(tester, const PlaylistScreen(playlistId: 2));
    final l10n = await loadL10n('ru');
    expect(find.text(l10n.playlistsLiked), findsOneWidget);
    expect(titles(tester), ['Song 3', 'Song 1']);
    expect(find.byIcon(Icons.drag_handle), findsNothing);
    expect(find.byType(Dismissible), findsNothing);
    await openMenu(tester, 'playlistMoreMenu');
    expect(find.text(l10n.playlistsRename), findsNothing);
    expect(find.text(l10n.playlistsDelete), findsNothing);
    expect(find.text(l10n.playlistsExportM3u), findsOneWidget);
  });

  testWidgets('a failing move is reported', (tester) async {
    final h = seeded();
    await h.pump(tester, const PlaylistScreen(playlistId: 1));
    final l10n = await loadL10n('ru');
    h.repo.failWith = StateError('x');
    await tester.drag(find.byIcon(Icons.drag_handle).first, const Offset(0, 140));
    await tester.pumpAndSettle();
    expect(find.text(l10n.playlistsError), findsOneWidget);
  });

  group('sorting helper', () {
    test('manual keeps the order, dateAdded is newest first', () {
      final a = PlaylistTrack(track: fakeTrackAt(1, 10));
      final b = PlaylistTrack(track: fakeTrackAt(2, 30));
      final c = PlaylistTrack(track: fakeTrackAt(3, 20));
      expect(sortPlaylistTracks([a, b, c], PlaylistSort.manual), [a, b, c]);
      expect(sortPlaylistTracks([a, b, c], PlaylistSort.dateAdded), [b, c, a]);
    });
  });

  for (final scale in [1.0, 2.0]) {
    testWidgets('layout survives text scale $scale and exposes semantics', (tester) async {
      final handle = tester.ensureSemantics();
      final h = seeded();
      await h.pump(tester, const PlaylistScreen(playlistId: 1), textScale: scale);
      final l10n = await loadL10n('ru');
      expect(tester.takeException(), isNull);
      expect(find.bySemanticsLabel(l10n.commonBack), findsOneWidget);
      expect(find.bySemanticsLabel(l10n.playlistsCoverLabel), findsOneWidget);
      expect(find.bySemanticsLabel(l10n.commonPlay), findsOneWidget);
      expect(find.bySemanticsLabel(l10n.commonShuffle), findsOneWidget);
      handle.dispose();
    });
  }
}

Track fakeTrackAt(int id, int addedAt) =>
    Track(id: id, path: '/m/$id.mp3', size: 1, mtime: 0, durationMs: 1000, title: 'T$id', addedAt: addedAt);
