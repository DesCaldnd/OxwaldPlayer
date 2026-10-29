import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:oxwald_app/domain/providers.dart';
import 'package:oxwald_app/features/music/music_grouping_providers.dart';
import 'package:oxwald_app/features/playlists/add_to_playlist_sheet.dart';
import 'package:oxwald_app/features/queue/queue_providers.dart';
import 'package:oxwald_app/integration/ui_callbacks/ui_callbacks.dart';
import 'package:oxwald_app/integration/ui_callbacks/ui_callbacks_providers.dart';
import 'package:oxwald_app/l10n/l10n.dart';
import 'package:oxwald_app/ui/theme/app_theme.dart';
import 'package:oxwald_core/oxwald_core.dart';

import '../../fakes/fakes.dart';
import '../../helpers.dart';

class _Env {
  _Env() {
    router = GoRouter(
      navigatorKey: key,
      routes: [
        GoRoute(
          path: '/',
          builder: (_, _) => const Scaffold(body: Text('home')),
        ),
        GoRoute(
          path: '/music',
          builder: (_, _) => const Scaffold(body: Text('music')),
        ),
        GoRoute(
          path: '/tags',
          builder: (_, s) {
            tagsExtra = s.extra;
            return const Scaffold(body: Text('tags'));
          },
        ),
        GoRoute(
          path: '/player',
          builder: (_, _) => const Scaffold(body: Text('player')),
        ),
        GoRoute(
          path: '/settings',
          builder: (_, _) => const Scaffold(body: Text('settings')),
        ),
      ],
    );
  }

  final key = GlobalKey<NavigatorState>();
  late final GoRouter router;
  final repo = FakePlaylistsRepository(tracks: [for (var i = 1; i <= 5; i++) fakeTrack(i)]);
  final playback = FakePlaybackFacade();
  Object? tagsExtra;
  late ProviderContainer container;

  UiCallbacks get cb => container.read(_testCallbacks);

  Future<void> pump(WidgetTester tester) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          ...fakePlaylistOverrides(repo),
          playbackProvider.overrideWithValue(playback),
          rootNavigatorKeyProvider.overrideWithValue(key),
          _testCallbacks.overrideWith((ref) => UiCallbacks.forApp(ref, () => router)),
        ],
        child: MaterialApp.router(
          routerConfig: router,
          theme: buildDarkTheme(),
          locale: const Locale('ru'),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
        ),
      ),
    );
    await tester.pump();
    container = ProviderScope.containerOf(tester.element(find.text('home')));
  }
}

final _testCallbacks = Provider<UiCallbacks>((ref) => throw UnimplementedError());

void main() {
  testWidgets('addToPlaylist opens the sheet; empty ids and unmounted app do nothing', (tester) async {
    final e = _Env();
    e.repo.seed('Дорога', trackIds: [1]);
    await e.pump(tester);
    await e.cb.addToPlaylist(const []);
    await tester.pump();
    expect(find.byType(AddToPlaylistSheet), findsNothing);
    final f = e.cb.addToPlaylist([2, 3]);
    await tester.pumpAndSettle();
    expect(find.byType(AddToPlaylistSheet), findsOneWidget);
    await tester.tap(find.text('Дорога'));
    await tester.pumpAndSettle();
    await f;
    expect(e.repo.callsOf('addTracks'), hasLength(1));

    final detached = UiCallbacks(ref: e.container.read(_ref), context: () => null, router: () => e.router);
    await detached.addToPlaylist([1]);
    await detached.saveAsPlaylist([1]);
    expect(e.repo.callsOf('create'), isEmpty);
  });

  testWidgets('saveAsPlaylist asks for a name and creates the playlist', (tester) async {
    final e = _Env();
    await e.pump(tester);
    await e.cb.saveAsPlaylist(const []);
    await tester.pump();
    expect(find.byKey(const ValueKey('playlistNameField')), findsNothing);

    final f = e.cb.saveAsPlaylist([1, 2, 2]);
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const ValueKey('playlistNameField')), 'Очередь');
    final l10n = await loadL10n('ru');
    await tester.tap(find.text(l10n.playlistsCreate));
    await tester.pumpAndSettle();
    await f;
    final call = e.repo.callsOf('create').single;
    expect(call.args['name'], 'Очередь');
    expect(call.args['trackIds'], [1, 2, 2]);
    expect(find.text(l10n.playlistsAdded(2)), findsOneWidget);
  });

  testWidgets('saveAsPlaylist cancelled or failing creates nothing / reports the error', (tester) async {
    final e = _Env();
    await e.pump(tester);
    var f = e.cb.saveAsPlaylist([1]);
    await tester.pumpAndSettle();
    final l10n = await loadL10n('ru');
    await tester.tap(find.text(l10n.commonCancel));
    await tester.pumpAndSettle();
    await f;
    expect(e.repo.callsOf('create'), isEmpty);

    e.repo.failWith = StateError('x');
    f = e.cb.saveAsPlaylist([1]);
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const ValueKey('playlistNameField')), 'N');
    await tester.tap(find.text(l10n.playlistsCreate));
    await tester.pumpAndSettle();
    await f;
    expect(find.text(l10n.playlistsError), findsOneWidget);
  });

  testWidgets('editTags pushes /tags with the ids; nothing for an empty selection', (tester) async {
    final e = _Env();
    await e.pump(tester);
    e.cb.editTags(const []);
    await tester.pumpAndSettle();
    expect(find.text('tags'), findsNothing);
    e.cb.editTags([4, 5]);
    await tester.pumpAndSettle();
    expect(find.text('tags'), findsOneWidget);
    expect(e.tagsExtra, [4, 5]);
  });

  testWidgets('the analysis progress line of the music tab opens the settings', (tester) async {
    final e = _Env();
    await e.pump(tester);
    expect(e.cb.musicCallbacks().onOpenAnalysis, isNotNull);
    e.cb.musicCallbacks().onOpenAnalysis!();
    await tester.pumpAndSettle();
    expect(find.text('settings'), findsOneWidget);
  });

  testWidgets('openArtist / openAlbum go to the music tab and open the page', (tester) async {
    final e = _Env();
    await e.pump(tester);
    e.router.push<void>('/player');
    await tester.pumpAndSettle();
    e.cb.openArtist('Muse');
    await tester.pumpAndSettle();
    expect(find.text('music'), findsOneWidget);
    expect(e.container.read(musicPageStackProvider), [const MusicArtistRoute('Muse')]);
    e.cb.openAlbum('Absolution', 'Muse');
    expect(e.container.read(musicPageStackProvider).last, const MusicAlbumRoute('Absolution', 'Muse'));
  });

  testWidgets('similar switches to recommendations and plays the track', (tester) async {
    final e = _Env();
    await e.pump(tester);
    await e.cb.similar(3);
    expect(e.playback.methods, ['setSourceMode', 'playTracks']);
    expect(e.playback.lastOf('setSourceMode')!.args['mode'], QueueSourceMode.recommendations);
    expect(e.playback.lastOf('playTracks')!.args['trackIds'], [3]);
  });

  testWidgets('callback bundles are fully wired', (tester) async {
    final e = _Env();
    await e.pump(tester);
    final m = e.cb.musicCallbacks();
    expect(m.onAddToPlaylist, isNotNull);
    expect(m.onEditTags, isNotNull);
    final q = e.cb.queueCallbacks();
    expect(q.onOpenArtist, isNotNull);
    expect(q.onOpenAlbum, isNotNull);
    expect(q.onSimilar, isNotNull);
    expect(q.onAddToPlaylist, isNotNull);
    expect(q.onSaveAsPlaylist, isNotNull);
    m.onEditTags!([1]);
    await tester.pumpAndSettle();
    expect(e.tagsExtra, [1]);
  });

  testWidgets('uiCallbackOverrides provides the queue callbacks; music provider wraps UiCallbacks', (tester) async {
    final container = ProviderContainer(
      overrides: [
        ...uiCallbackOverrides(),
        uiCallbacksProvider.overrideWith((ref) => UiCallbacks(ref: ref, context: () => null, router: () => throw 1)),
      ],
    );
    addTearDown(container.dispose);
    expect(container.read(queueCallbacksProvider).onSimilar, isNotNull);
    expect(container.read(musicCallbacksProvider).onEditTags, isNotNull);
  });
}

final _ref = Provider<Ref>((ref) => ref);
