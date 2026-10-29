import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:oxwald_core/oxwald_core.dart' show formatDuration;

import '../../domain/playlists.dart';
import '../../domain/providers.dart';
import '../../l10n/l10n.dart';
import '../../ui/theme/app_theme.dart';
import '../../ui/widgets/app_icon_button.dart';
import '../../ui/widgets/track_tile.dart';
import 'playlists_format.dart';
import 'playlists_ports.dart';
import 'playlists_providers.dart';
import 'playlists_screen.dart' show guardPlaylistAction;
import 'playlists_widgets.dart';

enum _MoreAction { rename, cover, export, delete }

/// One playlist (pushed at `/playlist/:id`): header, tracks with manual reorder and swipe-to-remove.
class PlaylistScreen extends ConsumerStatefulWidget {
  const PlaylistScreen({super.key, required this.playlistId});

  final int playlistId;

  static const routePath = '/playlist/:id';
  static String location(int id) => '/playlist/$id';

  @override
  ConsumerState<PlaylistScreen> createState() => _PlaylistScreenState();
}

class _PlaylistScreenState extends ConsumerState<PlaylistScreen> {
  PlaylistSort _sort = PlaylistSort.manual;

  /// Optimistic state until the repository stream re-emits.
  List<int>? _pendingOrder;
  final Set<int> _hidden = {};

  int get _id => widget.playlistId;
  PlaylistsRepository get _repo => ref.read(playlistsRepositoryProvider);

  List<PlaylistTrack> _visible(List<PlaylistTrack> tracks) {
    var list = [
      for (final t in tracks)
        if (!_hidden.contains(t.itemId)) t,
    ];
    final pending = _pendingOrder;
    if (pending != null && list.length == pending.length) {
      final byItem = {for (final t in list) t.itemId: t};
      if (pending.every(byItem.containsKey)) list = [for (final i in pending) byItem[i]!];
    }
    return sortPlaylistTracks(list, _sort);
  }

  Future<void> _reorder(List<PlaylistTrack> shown, int oldIndex, int newIndex) async {
    if (newIndex == oldIndex) return;
    final order = [...shown];
    final moved = order.removeAt(oldIndex);
    order.insert(newIndex, moved);
    setState(() => _pendingOrder = [for (final t in order) t.itemId!]);
    await guardPlaylistAction(
      context,
      () => _repo.move(
        _id,
        moved.itemId!,
        afterItemId: newIndex > 0 ? order[newIndex - 1].itemId : null,
        beforeItemId: newIndex < order.length - 1 ? order[newIndex + 1].itemId : null,
      ),
    );
  }

  Future<void> _remove(PlaylistTrack t) async {
    final itemId = t.itemId!;
    setState(() => _hidden.add(itemId));
    await guardPlaylistAction(context, () => _repo.removeItems(_id, [itemId]));
  }

  Future<void> _rename(PlaylistSummary p) async {
    final l10n = context.l10n;
    final name = await showPlaylistNameDialog(
      context,
      title: l10n.playlistsRename,
      confirmLabel: l10n.playlistsSave,
      initial: p.name,
    );
    if (name == null || name == p.name || !mounted) return;
    await guardPlaylistAction(context, () => _repo.rename(_id, name));
  }

  Future<void> _changeCover() async {
    final path = await ref.read(playlistFilePickerProvider).pickCoverImage();
    if (path == null || !mounted) return;
    await guardPlaylistAction(context, () => _repo.setCover(_id, path));
  }

  Future<void> _export(PlaylistSummary p) async {
    final l10n = context.l10n;
    final messenger = ScaffoldMessenger.maybeOf(context);
    final dir = await ref.read(playlistFilePickerProvider).pickExportDirectory();
    if (dir == null || !mounted) return;
    final path = await guardPlaylistAction(context, () => _repo.exportM3u(_id, dir));
    if (path != null) messenger?.showSnackBar(SnackBar(content: Text(l10n.playlistsExported(path))));
  }

  Future<void> _delete(PlaylistSummary p) async {
    if (!await confirmDeletePlaylist(context, p.name) || !mounted) return;
    final navigator = Navigator.of(context);
    final ok = await guardPlaylistAction(context, () async {
      await _repo.delete(_id);
      return true;
    });
    if (ok ?? false) await navigator.maybePop();
  }

  void _onMore(PlaylistSummary p, _MoreAction a) => switch (a) {
    _MoreAction.rename => _rename(p),
    _MoreAction.cover => _changeCover(),
    _MoreAction.export => _export(p),
    _MoreAction.delete => _delete(p),
  };

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final l10n = context.l10n;
    ref.listen(playlistTracksProvider(_id), (_, _) {
      if (_pendingOrder != null || _hidden.isNotEmpty) {
        setState(() {
          _pendingOrder = null;
          _hidden.clear();
        });
      }
    });
    final playlists = ref.watch(playlistsProvider);
    final summary = ref.watch(playlistProvider(_id));
    final tracksAsync = ref.watch(playlistTracksProvider(_id));
    final shown = _visible(tracksAsync.value ?? const []);
    final manual = summary != null && !summary.isAuto;
    final reorderable = manual && _sort == PlaylistSort.manual;
    final loaded = playlists.hasValue;

    return Scaffold(
      backgroundColor: t.bg,
      body: Column(
        children: [
          _TopBar(
            sort: _sort,
            onSort: (s) => setState(() => _sort = s),
            onMore: summary == null ? null : (a) => _onMore(summary, a),
            manual: manual,
          ),
          Expanded(
            child: summary == null
                ? (loaded
                      ? Center(
                          child: Text(
                            l10n.playlistsNotFound,
                            style: AppTypography.sectionTitle.copyWith(color: t.textSecondary),
                          ),
                        )
                      : const SizedBox.shrink())
                : ReorderableListView.builder(
                    key: const ValueKey('playlistTracks'),
                    buildDefaultDragHandles: false,
                    padding: EdgeInsets.only(bottom: context.contentBottomPadding),
                    header: _Header(
                      playlist: summary,
                      onPlay: () => ref.read(playlistActionsProvider).play(_id, summary.name, ids: _ids(shown)),
                      onShuffle: () => ref.read(playlistActionsProvider).shuffle(_id, summary.name, ids: _ids(shown)),
                    ),
                    itemCount: shown.length,
                    onReorderItem: (o, n) => _reorder(shown, o, n),
                    itemBuilder: (context, i) => _row(context, shown, i, summary, reorderable),
                  ),
          ),
        ],
      ),
    );
  }

  List<int> _ids(List<PlaylistTrack> shown) => [for (final t in shown) t.track.id];

  Widget _row(BuildContext context, List<PlaylistTrack> shown, int i, PlaylistSummary summary, bool reorderable) {
    final l10n = context.l10n;
    final item = shown[i];
    final track = item.track;
    final artist = track.displayArtist;
    final subtitle = artist.isEmpty
        ? formatDuration(track.durationMs)
        : l10n.commonMetaJoin(artist, formatDuration(track.durationMs));
    Widget tile = TrackTile(
      title: track.title,
      subtitle: subtitle,
      coverSeed: track.album.isNotEmpty ? track.album : track.title,
      coverRef: track.coverRef,
      audioPath: track.path,
      trailing: reorderable ? TrackTileTrailing.dragHandle : TrackTileTrailing.none,
      dragHandleWrapper: (handle) => ReorderableDragStartListener(index: i, child: handle),
      onTap: () => ref.read(playlistActionsProvider).play(_id, summary.name, ids: _ids(shown), startIndex: i),
    );
    if (summary.isAuto || item.itemId == null) {
      return KeyedSubtree(key: ValueKey('track-$i-${track.id}'), child: tile);
    }
    tile = Semantics(
      customSemanticsActions: {CustomSemanticsAction(label: l10n.commonDelete): () => _remove(item)},
      child: tile,
    );
    return Dismissible(
      key: ValueKey('item-${item.itemId}'),
      direction: DismissDirection.endToStart,
      onDismissed: (_) => _remove(item),
      background: Container(
        color: context.tokens.swipeDelete,
        alignment: Alignment.centerRight,
        padding: const EdgeInsets.only(right: AppSpacing.s18),
        child: Text(l10n.commonDelete, style: AppTypography.metaStrong.copyWith(color: Colors.white)),
      ),
      child: ColoredBox(color: context.tokens.bg, child: tile),
    );
  }
}

class _TopBar extends StatelessWidget {
  const _TopBar({required this.sort, required this.onSort, required this.onMore, required this.manual});

  final PlaylistSort sort;
  final ValueChanged<PlaylistSort> onSort;
  final ValueChanged<_MoreAction>? onMore;
  final bool manual;

  String _sortLabel(AppLocalizations l10n, PlaylistSort s) => switch (s) {
    PlaylistSort.manual => l10n.playlistsSortManual,
    PlaylistSort.title => l10n.musicSortByTitle,
    PlaylistSort.artist => l10n.musicSortByArtist,
    PlaylistSort.duration => l10n.musicSortByDuration,
    PlaylistSort.dateAdded => l10n.musicSortByDateAdded,
  };

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final l10n = context.l10n;
    return Padding(
      padding: const EdgeInsets.fromLTRB(AppSpacing.s8, AppSpacing.pushedHeaderTop, AppSpacing.s8, AppSpacing.s4),
      child: Row(
        children: [
          AppIconButton(
            icon: Icons.arrow_back,
            semanticLabel: l10n.commonBack,
            onPressed: () => Navigator.of(context).maybePop(),
          ),
          const Spacer(),
          PopupMenuButton<PlaylistSort>(
            key: const ValueKey('playlistSortMenu'),
            tooltip: l10n.playlistsSort,
            icon: Icon(Icons.sort, color: t.textPrimary),
            color: t.sheetCard,
            onSelected: onSort,
            itemBuilder: (_) => [
              for (final s in PlaylistSort.values)
                CheckedPopupMenuItem<PlaylistSort>(
                  key: ValueKey('sort-${s.name}'),
                  value: s,
                  checked: s == sort,
                  child: Text(_sortLabel(l10n, s)),
                ),
            ],
          ),
          PopupMenuButton<_MoreAction>(
            key: const ValueKey('playlistMoreMenu'),
            tooltip: l10n.commonMore,
            enabled: onMore != null,
            icon: Icon(Icons.more_vert, color: t.textPrimary),
            color: t.sheetCard,
            onSelected: onMore,
            itemBuilder: (_) => [
              if (manual) ...[
                PopupMenuItem(value: _MoreAction.rename, child: Text(l10n.playlistsRename)),
                PopupMenuItem(value: _MoreAction.cover, child: Text(l10n.playlistsChangeCover)),
              ],
              PopupMenuItem(value: _MoreAction.export, child: Text(l10n.playlistsExportM3u)),
              if (manual)
                PopupMenuItem(
                  value: _MoreAction.delete,
                  child: Text(l10n.playlistsDelete, style: TextStyle(color: t.danger)),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

class _Header extends StatelessWidget {
  const _Header({required this.playlist, required this.onPlay, required this.onShuffle});

  final PlaylistSummary playlist;
  final VoidCallback onPlay;
  final VoidCallback onShuffle;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final l10n = context.l10n;
    final name = playlistDisplayName(l10n, playlist);
    return Padding(
      padding: const EdgeInsets.fromLTRB(AppSpacing.gutter, AppSpacing.s8, AppSpacing.gutter, AppSpacing.s12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Semantics(
                label: l10n.playlistsCoverLabel,
                image: true,
                child: PlaylistCoverView(playlist: playlist, size: 120, radius: AppRadii.r14),
              ),
              const SizedBox(width: AppSpacing.s16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Semantics(
                      header: true,
                      child: Text(name, style: AppTypography.screenTitle.copyWith(color: t.textPrimary)),
                    ),
                    const SizedBox(height: AppSpacing.s4),
                    Text(playlistSubtitle(l10n, playlist), style: AppTypography.meta.copyWith(color: t.textSecondary)),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.s16),
          Wrap(
            spacing: AppSpacing.chipGap,
            runSpacing: AppSpacing.chipGap,
            children: [
              _HeaderButton(
                key: const ValueKey('playlistPlay'),
                icon: Icons.play_arrow_rounded,
                label: l10n.commonPlay,
                filled: true,
                onTap: onPlay,
              ),
              _HeaderButton(
                key: const ValueKey('playlistShuffle'),
                icon: Icons.shuffle,
                label: l10n.commonShuffle,
                filled: false,
                onTap: onShuffle,
              ),
            ],
          ),
          if (playlist.trackCount == 0) ...[
            const SizedBox(height: AppSpacing.s20),
            Text(l10n.playlistsEmpty, style: AppTypography.meta.copyWith(color: t.textSecondary)),
          ],
        ],
      ),
    );
  }
}

class _HeaderButton extends StatelessWidget {
  const _HeaderButton({super.key, required this.icon, required this.label, required this.filled, required this.onTap});

  final IconData icon;
  final String label;
  final bool filled;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final fg = filled ? t.textOnLight : t.textPrimary;
    return Semantics(
      button: true,
      excludeSemantics: true,
      label: label,
      onTap: onTap,
      child: Material(
        color: filled ? t.textPrimary : t.surface2,
        borderRadius: AppRadii.all(AppRadii.r12),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 40),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: AppSpacing.s16, vertical: AppSpacing.s8),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(icon, size: AppSizes.iconXS, color: fg),
                  const SizedBox(width: AppSpacing.s6),
                  Flexible(
                    child: Text(label, style: AppTypography.button.copyWith(color: fg)),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
