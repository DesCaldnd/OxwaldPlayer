import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:oxwald_app/domain/playlists.dart';
import 'package:oxwald_app/features/playlists/add_to_playlist_sheet.dart';
import 'package:oxwald_app/l10n/l10n.dart';

import '../../helpers.dart';
import 'playlists_harness.dart';

/// A page with a button that opens the sheet for [ids].
class _Host extends ConsumerWidget {
  const _Host(this.ids);

  final List<int> ids;

  @override
  Widget build(BuildContext context, WidgetRef ref) => Center(
    child: ElevatedButton(
      key: const ValueKey('open'),
      onPressed: () => showAddToPlaylistSheet(context, ref, ids),
      child: const Text('open'),
    ),
  );
}

PlaylistsHarness seeded() {
  final h = PlaylistsHarness();
  h.repo.seed('Дорога', trackIds: [1, 2, 3, 4]);
  h.repo.seed('Для зала', trackIds: [9]);
  h.repo.seed('auto', isAuto: true, kind: AutoPlaylistKind.liked);
  return h;
}

Future<void> open(WidgetTester tester, PlaylistsHarness h, List<int> ids, {double textScale = 1.0}) async {
  await h.pump(tester, _Host(ids), textScale: textScale);
  await tester.tap(find.byKey(const ValueKey('open')));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('lists manual playlists and a new-playlist row', (tester) async {
    final h = seeded();
    await open(tester, h, [5, 6]);
    final l10n = await loadL10n('ru');
    expect(find.text(l10n.selectionAddToPlaylist), findsOneWidget);
    expect(find.text(l10n.selectionNewPlaylist), findsOneWidget);
    expect(find.text('Дорога'), findsOneWidget);
    expect(find.text(l10n.commonTracks(4)), findsOneWidget);
    expect(find.text('Для зала'), findsOneWidget);
    expect(find.text('auto'), findsNothing);
  });

  testWidgets('empty selection opens nothing', (tester) async {
    final h = seeded();
    await open(tester, h, const []);
    expect(find.byType(AddToPlaylistSheet), findsNothing);
  });

  testWidgets('adds new tracks straight away and closes', (tester) async {
    final h = seeded();
    await open(tester, h, [5, 6]);
    final l10n = await loadL10n('ru');
    await tester.tap(find.byKey(const ValueKey('addTo-1')));
    await tester.pumpAndSettle();
    expect(h.repo.idsOf(1), [1, 2, 3, 4, 5, 6]);
    expect(find.byType(AddToPlaylistSheet), findsNothing);
    expect(find.text(l10n.playlistsAdded(2)), findsOneWidget);
  });

  testWidgets('new playlist is created with the tracks', (tester) async {
    final h = seeded();
    await open(tester, h, [5, 6, 5]);
    final l10n = await loadL10n('ru');
    await tester.tap(find.byKey(const ValueKey('addToNewPlaylist')));
    await tester.pumpAndSettle();
    // cancel first: the sheet stays
    await tester.tap(find.text(l10n.commonCancel));
    await tester.pumpAndSettle();
    expect(h.repo.callsOf('create'), isEmpty);
    expect(find.byType(AddToPlaylistSheet), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('addToNewPlaylist')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const ValueKey('playlistNameField')), 'Свежий');
    await tester.tap(find.text(l10n.playlistsCreate));
    await tester.pumpAndSettle();
    final create = h.repo.callsOf('create').single.args;
    expect(create['name'], 'Свежий');
    expect(create['trackIds'], [5, 6, 5]);
    expect(find.byType(AddToPlaylistSheet), findsNothing);
    expect(find.text(l10n.playlistsAdded(2)), findsOneWidget);
  });

  testWidgets('new playlist failure keeps the sheet open', (tester) async {
    final h = seeded();
    await open(tester, h, [5]);
    final l10n = await loadL10n('ru');
    h.repo.failWith = StateError('x');
    await tester.tap(find.byKey(const ValueKey('addToNewPlaylist')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const ValueKey('playlistNameField')), 'X');
    await tester.tap(find.text(l10n.playlistsCreate));
    await tester.pumpAndSettle();
    expect(find.text(l10n.playlistsError), findsOneWidget);
    expect(find.byType(AddToPlaylistSheet), findsOneWidget);
  });

  testWidgets('duplicates: «Добавить остальные» adds only the new ones', (tester) async {
    final h = seeded();
    await open(tester, h, [1, 2, 3, 7]);
    final l10n = await loadL10n('ru');
    await tester.tap(find.byKey(const ValueKey('addTo-1')));
    await tester.pumpAndSettle();
    expect(find.text(l10n.playlistsDuplicateTitle(3, 4)), findsOneWidget);
    expect(h.repo.idsOf(1), [1, 2, 3, 4]);
    await tester.tap(find.byKey(const ValueKey('duplicateAddRest')));
    await tester.pumpAndSettle();
    expect(h.repo.idsOf(1), [1, 2, 3, 4, 7]);
    expect(h.repo.callsOf('addTracks').last.args['policy'], PlaylistDuplicatePolicy.skipDuplicates);
    expect(find.text(l10n.playlistsAdded(1)), findsOneWidget);
    expect(find.byType(AddToPlaylistSheet), findsNothing);
  });

  testWidgets('duplicates: «Добавить все» adds everything', (tester) async {
    final h = seeded();
    await open(tester, h, [1, 2, 7]);
    final l10n = await loadL10n('ru');
    await tester.tap(find.byKey(const ValueKey('addTo-1')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('duplicateAddAll')));
    await tester.pumpAndSettle();
    expect(h.repo.idsOf(1), [1, 2, 3, 4, 1, 2, 7]);
    expect(find.text(l10n.playlistsAdded(3)), findsOneWidget);
  });

  testWidgets('duplicates: cancel keeps everything as it was', (tester) async {
    final h = seeded();
    await open(tester, h, [1, 7]);
    await tester.tap(find.byKey(const ValueKey('addTo-1')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('duplicateCancel')));
    await tester.pumpAndSettle();
    expect(h.repo.idsOf(1), [1, 2, 3, 4]);
    expect(find.byType(AddToPlaylistSheet), findsOneWidget);
  });

  testWidgets('all tracks already present: only «Добавить все» / cancel', (tester) async {
    final h = seeded();
    await open(tester, h, [1, 2]);
    final l10n = await loadL10n('ru');
    await tester.tap(find.byKey(const ValueKey('addTo-1')));
    await tester.pumpAndSettle();
    expect(find.text(l10n.playlistsDuplicateAllTitle(2)), findsOneWidget);
    expect(find.byKey(const ValueKey('duplicateAddRest')), findsNothing);
    await tester.tap(find.byKey(const ValueKey('duplicateAddAll')));
    await tester.pumpAndSettle();
    expect(h.repo.idsOf(1), [1, 2, 3, 4, 1, 2]);
  });

  testWidgets('add failure reports and keeps the sheet', (tester) async {
    final h = seeded();
    await open(tester, h, [5]);
    final l10n = await loadL10n('ru');
    h.repo.failWith = StateError('x');
    await tester.tap(find.byKey(const ValueKey('addTo-1')));
    await tester.pumpAndSettle();
    expect(find.text(l10n.playlistsError), findsOneWidget);
    expect(find.byType(AddToPlaylistSheet), findsOneWidget);
  });

  testWidgets('failure on the confirmed second add is reported', (tester) async {
    final h = seeded();
    await open(tester, h, [1, 7]);
    final l10n = await loadL10n('ru');
    await tester.tap(find.byKey(const ValueKey('addTo-1')));
    await tester.pumpAndSettle();
    h.repo.failWith = StateError('x');
    await tester.tap(find.byKey(const ValueKey('duplicateAddAll')));
    await tester.pumpAndSettle();
    expect(find.text(l10n.playlistsError), findsOneWidget);
  });

  for (final scale in [1.0, 2.0]) {
    testWidgets('sheet survives text scale $scale and is labelled', (tester) async {
      final handle = tester.ensureSemantics();
      final h = seeded();
      await open(tester, h, [5], textScale: scale);
      final l10n = await loadL10n('ru');
      expect(tester.takeException(), isNull);
      expect(find.bySemanticsLabel(l10n.selectionNewPlaylist), findsOneWidget);
      expect(find.bySemanticsLabel(RegExp('Дорога')), findsOneWidget);
      handle.dispose();
    });
  }

  testWidgets('English locale renders the duplicate dialog', (tester) async {
    final h = seeded();
    await h.pump(tester, const _Host([1, 7]), locale: const Locale('en'));
    await tester.tap(find.byKey(const ValueKey('open')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('addTo-1')));
    await tester.pumpAndSettle();
    expect(find.text('Already have 1 of 2, add the rest?'), findsOneWidget);
  });
}
