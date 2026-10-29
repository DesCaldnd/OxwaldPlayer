import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:oxwald_core/oxwald_core.dart';

import '../../domain/providers.dart';
import '../../features/music/music_grouping_providers.dart';
import '../../features/music/music_sheets.dart';
import '../../features/playlists/add_to_playlist_sheet.dart';
import '../../features/playlists/playlists_screen.dart' show guardPlaylistAction;
import '../../features/playlists/playlists_widgets.dart';
import '../../features/queue/queue_providers.dart';
import '../../features/settings/settings_screen.dart' show SettingsScreen;
import '../../features/tag_editor/tag_editor_screen.dart';
import '../../l10n/l10n.dart';
import '../../router/app_routes.dart';
import '../../ui/widgets/app_bottom_sheet.dart';

/// Root navigator key shared by the router and the callbacks (dialogs / sheets open on it).
final rootNavigatorKeyProvider = Provider<GlobalKey<NavigatorState>>((ref) {
  return GlobalKey<NavigatorState>(debugLabel: 'root');
});

/// Cross-feature actions the screens cannot do themselves: «В плейлист», «Сохранить как плейлист», tag editor,
/// artist / album navigation and «Похожие».
class UiCallbacks {
  UiCallbacks({required this.ref, required this.context, required this.router});

  final Ref ref;

  /// A context below the app's `Navigator` (themed, localized); null while the app is not mounted.
  final BuildContext? Function() context;
  final GoRouter Function() router;

  /// Wires the app: root navigator key + `appRouterProvider`-independent router lookup.
  factory UiCallbacks.forApp(Ref ref, GoRouter Function() router) => UiCallbacks(
    ref: ref,
    context: () => ref.read(rootNavigatorKeyProvider).currentState?.overlay?.context,
    router: router,
  );

  /// «В плейлист»: the add-to-playlist sheet.
  Future<void> addToPlaylist(List<int> trackIds) async {
    final ctx = context();
    if (ctx == null || trackIds.isEmpty) return;
    final repo = ref.read(playlistsRepositoryProvider);
    await showAppBottomSheet<void>(
      context: ctx,
      builder: (_) => AddToPlaylistSheet(repository: repo, trackIds: List.unmodifiable(trackIds)),
    );
  }

  /// «Сохранить как плейлист»: asks for a name, creates the playlist and confirms.
  Future<void> saveAsPlaylist(List<int> trackIds) async {
    final ctx = context();
    if (ctx == null || trackIds.isEmpty) return;
    final l10n = ctx.l10n;
    final messenger = ScaffoldMessenger.maybeOf(ctx);
    final name = await showPlaylistNameDialog(ctx, title: l10n.playlistsNew, confirmLabel: l10n.playlistsCreate);
    if (name == null || !ctx.mounted) return;
    final repo = ref.read(playlistsRepositoryProvider);
    final id = await guardPlaylistAction(ctx, () => repo.create(name, trackIds: trackIds));
    if (id == null) return;
    messenger?.showSnackBar(SnackBar(content: Text(l10n.playlistsAdded(trackIds.toSet().length))));
  }

  /// «Теги»: the batch tag editor (`/tags`, ids as `extra`).
  void editTags(List<int> trackIds) {
    if (trackIds.isEmpty) return;
    router().push<void>(TagEditorScreen.location, extra: List<int>.of(trackIds));
  }

  /// Tap on the analysis progress line of the music tab: settings (the «Анализ настроения» row lives there).
  void openAnalysisSettings() => router().push<void>(SettingsScreen.location);

  /// Leaves the full-screen routes for the music tab and opens the artist page there.
  void openArtist(String artist) {
    router().go(AppTab.music.path);
    ref.read(musicPageStackProvider.notifier).openArtist(artist);
  }

  /// Leaves the full-screen routes for the music tab and opens the album page there.
  void openAlbum(String album, String artist) {
    router().go(AppTab.music.path);
    ref.read(musicPageStackProvider.notifier).openAlbum(album, artist);
  }

  /// «Похожие»: recommendations source starting from [trackId].
  Future<void> similar(int trackId) async {
    final playback = ref.read(playbackProvider);
    await playback.setSourceMode(QueueSourceMode.recommendations);
    await playback.playTracks([trackId]);
  }

  /// For `MusicScreen(callbacks: ...)`; the screen itself opens artist / album pages inside its tab.
  MusicCallbacks musicCallbacks() =>
      MusicCallbacks(onAddToPlaylist: addToPlaylist, onEditTags: editTags, onOpenAnalysis: openAnalysisSettings);

  /// For [queueCallbacksProvider].
  QueueCallbacks queueCallbacks() => QueueCallbacks(
    onOpenArtist: openArtist,
    onOpenAlbum: openAlbum,
    onSimilar: similar,
    onAddToPlaylist: addToPlaylist,
    onSaveAsPlaylist: saveAsPlaylist,
  );
}
