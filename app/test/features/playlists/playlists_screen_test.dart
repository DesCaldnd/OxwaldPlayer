import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:oxwald_app/domain/playlists.dart';
import 'package:oxwald_app/features/playlists/playlist_screen.dart';
import 'package:oxwald_app/features/playlists/playlists_screen.dart';
import 'package:oxwald_app/l10n/l10n.dart';
import 'package:oxwald_core/oxwald_core.dart';

import '../../fakes/fakes.dart';
import '../../helpers.dart';
import 'playlists_harness.dart';

PlaylistsHarness seeded() {
  final h = PlaylistsHarness();
  final r = h.repo;
  r.seed('liked', kind: AutoPlaylistKind.liked, isAuto: true, trackIds: [1, 2, 3]);
  r.seed('never', kind: AutoPlaylistKind.neverPlayed, isAuto: true, trackIds: [4]);
  r.seed('calm', kind: AutoPlaylistKind.moodCalm, isAuto: true);
  r.seed('Дорога', trackIds: [1, 2, 3, 4]);
  r.seed('Фокус', trackIds: [5, 6]);
  return h;
}

void main() {
  testWidgets('shows auto, mood and user sections', (tester) async {
    final h = seeded();
    await h.pump(tester, const PlaylistsScreen());
    final l10n = await loadL10n('ru');
    expect(find.text(l10n.playlistsTitle), findsOneWidget);
    expect(find.text(l10n.playlistsSmartSection), findsOneWidget);
    expect(find.text(l10n.playlistsMoodSection), findsOneWidget);
    expect(find.text(l10n.playlistsMine), findsOneWidget);
    expect(find.text(l10n.playlistsLiked), findsOneWidget);
    expect(find.text(l10n.playlistsNeverPlayed), findsOneWidget);
    expect(find.text(l10n.playlistsMoodCalm), findsOneWidget);
    expect(find.text(l10n.commonTracks(3)), findsOneWidget);
    expect(find.text('Дорога'), findsOneWidget);
    expect(find.text(l10n.commonMetaJoin(l10n.commonTracks(4), l10n.commonDurationM(12))), findsOneWidget);
    expect(find.text(l10n.playlistsImportM3u), findsOneWidget);
    expect(find.text(l10n.playlistsExport), findsOneWidget);
  });

  testWidgets('empty library hides auto sections and export', (tester) async {
    final h = PlaylistsHarness();
    await h.pump(tester, const PlaylistsScreen());
    final l10n = await loadL10n('ru');
    expect(find.text(l10n.playlistsSmartSection), findsNothing);
    expect(find.text(l10n.playlistsMoodSection), findsNothing);
    expect(find.text(l10n.playlistsExport), findsNothing);
    expect(find.text(l10n.playlistsImportM3u), findsOneWidget);
  });

  testWidgets('cover mosaic and custom cover render', (tester) async {
    Track withCover(int id) => Track(
      id: id,
      path: '/m/$id.mp3',
      size: 1,
      mtime: 0,
      durationMs: 1000,
      title: 'T$id',
      album: 'A$id',
      coverRef: 'ref$id',
      addedAt: 0,
    );
    final h = PlaylistsHarness(repo: FakePlaylistsRepository(tracks: [withCover(1), withCover(2)]));
    h.repo.seed('Custom', trackIds: [1], customCover: '/img/c.jpg');
    h.repo.seed('Plain', trackIds: [1, 2]);
    await h.pump(tester, const PlaylistsScreen());
    expect(find.text('Custom'), findsOneWidget);
    expect(find.text('Plain'), findsOneWidget);
    expect(h.repo.summaryOf(2)!.coverRefs, ['ref1', 'ref2']);
    expect(tester.takeException(), isNull);
  });

  testWidgets('create: name dialog creates and opens the playlist', (tester) async {
    final h = seeded();
    await h.pumpRouted(tester);
    final l10n = await loadL10n('ru');
    await tester.tap(findIconButton(l10n.playlistsNew));
    await tester.pumpAndSettle();
    // empty name is refused
    await tester.tap(find.text(l10n.playlistsCreate));
    await tester.pumpAndSettle();
    expect(h.repo.callsOf('create'), isEmpty);
    await tester.enterText(find.byKey(const ValueKey('playlistNameField')), '  Новый  ');
    await tester.tap(find.text(l10n.playlistsCreate));
    await tester.pumpAndSettle();
    expect(h.repo.callsOf('create').single.args['name'], 'Новый');
    expect(find.byType(PlaylistScreen), findsOneWidget);
  });

  testWidgets('create: cancel and submit via keyboard', (tester) async {
    final h = seeded();
    await h.pump(tester, const PlaylistsScreen());
    final l10n = await loadL10n('ru');
    await tester.tap(findIconButton(l10n.playlistsNew));
    await tester.pumpAndSettle();
    await tester.tap(find.text(l10n.commonCancel));
    await tester.pumpAndSettle();
    expect(h.repo.callsOf('create'), isEmpty);
    await tester.tap(findIconButton(l10n.playlistsNew));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const ValueKey('playlistNameField')), 'Из клавиатуры');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();
    expect(h.repo.names, contains('Из клавиатуры'));
  });

  testWidgets('create failure shows an error', (tester) async {
    final h = seeded()..repo.failWith = StateError('boom');
    await h.pump(tester, const PlaylistsScreen());
    final l10n = await loadL10n('ru');
    await tester.tap(findIconButton(l10n.playlistsNew));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const ValueKey('playlistNameField')), 'X');
    await tester.tap(find.text(l10n.playlistsCreate));
    await tester.pumpAndSettle();
    expect(find.text(l10n.playlistsError), findsOneWidget);
  });

  testWidgets('tapping cards and tiles opens the playlist page', (tester) async {
    final h = seeded();
    await h.pumpRouted(tester);
    final l10n = await loadL10n('ru');
    await tester.tap(find.text(l10n.playlistsLiked));
    await tester.pumpAndSettle();
    expect(find.byType(PlaylistScreen), findsOneWidget);
    await tester.tap(findIconButton(l10n.commonBack));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Дорога'));
    await tester.pumpAndSettle();
    expect(find.byType(PlaylistScreen), findsOneWidget);
  });

  testWidgets('tile play button plays the playlist', (tester) async {
    final h = seeded();
    await h.pump(tester, const PlaylistsScreen());
    final l10n = await loadL10n('ru');
    await tester.tap(find.byIcon(Icons.play_arrow_rounded).first);
    await tester.pumpAndSettle();
    await tester.pump(const Duration(milliseconds: 10));
    final call = h.playback.lastOf('playTracks')!;
    expect(call.args['trackIds'] ?? call.args.values.first, [1, 2, 3, 4]);
    expect(call.args['source'], PlaySource.playlist);
    expect(call.args['label'], 'Дорога');
  });

  testWidgets('import: picked file imports and reports', (tester) async {
    final h = seeded();
    h.picker.playlistFile = '/sd/Road.m3u8';
    await h.pump(tester, const PlaylistsScreen());
    final l10n = await loadL10n('ru');
    await tester.tap(find.byKey(const ValueKey('playlistsImport')));
    await tester.pumpAndSettle();
    expect(h.repo.callsOf('importM3u').single.args['path'], '/sd/Road.m3u8');
    expect(find.text(l10n.playlistsImported('Road', 3, 1)), findsOneWidget);
    expect(find.text('Road'), findsOneWidget);
  });

  testWidgets('import: cancelled picker and failures', (tester) async {
    final h = seeded();
    await h.pump(tester, const PlaylistsScreen());
    final l10n = await loadL10n('ru');
    await tester.tap(find.byKey(const ValueKey('playlistsImport')));
    await tester.pumpAndSettle();
    expect(h.picker.fileCalls, 1);
    expect(h.repo.callsOf('importM3u'), isEmpty);
    h.picker.playlistFile = '/sd/bad.m3u';
    h.repo.failWith = const FormatException('bad');
    await tester.tap(find.byKey(const ValueKey('playlistsImport')));
    await tester.pumpAndSettle();
    expect(find.text(l10n.playlistsError), findsOneWidget);
  });

  testWidgets('export all user playlists into the picked directory', (tester) async {
    final h = seeded();
    h.picker.exportDir = '/sd/Playlists';
    await h.pump(tester, const PlaylistsScreen());
    final l10n = await loadL10n('ru');
    await tester.tap(find.byKey(const ValueKey('playlistsExportAll')));
    await tester.pumpAndSettle();
    expect([for (final c in h.repo.callsOf('exportM3u')) c.args['dir']], ['/sd/Playlists', '/sd/Playlists']);
    expect(find.text(l10n.playlistsExportedMany(2)), findsOneWidget);
  });

  testWidgets('export all: cancelled picker does nothing', (tester) async {
    final h = seeded();
    await h.pump(tester, const PlaylistsScreen());
    await tester.tap(find.byKey(const ValueKey('playlistsExportAll')));
    await tester.pumpAndSettle();
    expect(h.picker.dirCalls, 1);
    expect(h.repo.callsOf('exportM3u'), isEmpty);
  });

  for (final scale in [1.0, 2.0]) {
    testWidgets('layout survives text scale $scale and exposes semantics', (tester) async {
      final handle = tester.ensureSemantics();
      final h = seeded();
      await h.pump(tester, const PlaylistsScreen(), textScale: scale);
      final l10n = await loadL10n('ru');
      expect(tester.takeException(), isNull);
      expect(find.bySemanticsLabel(l10n.playlistsNew), findsOneWidget);
      expect(find.bySemanticsLabel(RegExp('${l10n.playlistsLiked}')), findsWidgets);
      expect(find.bySemanticsLabel(l10n.playlistsPlay), findsWidgets);
      handle.dispose();
    });
  }
}
