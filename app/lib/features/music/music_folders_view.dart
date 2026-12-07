import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:oxwald_core/oxwald_core.dart';

import '../../domain/library_repository.dart';
import '../../l10n/l10n.dart';
import '../../ui/theme/app_theme.dart';
import '../../ui/widgets/widgets.dart';
import 'music_format.dart';
import 'music_grouping_providers.dart';
import 'music_grouping_widgets.dart';
import 'music_header.dart';
import 'music_providers.dart' show MusicTrackList, musicActionsProvider;
import 'music_sheets.dart';

/// «Папки» (design 01). By default a flat list of the folders that directly contain music (name, parent path, track
/// count); «Деревом» in the sort menu switches to the tree: breadcrumbs, subfolders (with total track counters) and
/// then the folder's own tracks. Opening a folder shows its tracks with «Играть папку» / «Вперемешку».
class MusicFoldersView extends ConsumerWidget {
  const MusicFoldersView({super.key, this.callbacks = const MusicCallbacks()});

  final MusicCallbacks callbacks;

  static String sortLabel(AppLocalizations l10n, FolderSort sort) => switch (sort) {
    FolderSort.name => l10n.musicSortOptionName,
    FolderSort.count => l10n.musicSortOptionCount,
  };

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final tree = ref.watch(musicFolderTreeProvider);
    final path = ref.watch(musicFolderPathProvider);
    final current = path.isEmpty ? null : path.last;
    // Tree: children of the current folder; flat: the list of music folders at the top level, nothing inside a folder.
    final folders = tree
        ? ref.watch(musicFoldersProvider(current?.id))
        : (current == null ? ref.watch(musicFlatFoldersProvider) : null);
    final tracks = current == null ? null : ref.watch(musicFolderTracksProvider(current.id));
    final sort = ref.watch(musicFolderSortProvider);
    final actions = ref.read(musicGroupingActionsProvider);

    final folderList = folders == null ? const <FolderNode>[] : folders.value;
    final trackList = tracks?.value;
    final error = (folders?.hasError ?? false) || (tracks?.hasError ?? false);
    final showBar = folders != null && (current == null || (folderList?.length ?? 0) > 1);

    final slivers = <Widget>[
      const MusicHeaderSliver(),
      if (tree || current != null)
        SliverToBoxAdapter(
          child: _Breadcrumbs(
            root: l10n.foldersStorageRoot,
            path: path,
            onTap: ref.read(musicFolderPathProvider.notifier).popTo,
          ),
        ),
      if (current != null)
        SliverToBoxAdapter(
          child: MusicPlayButtons(
            playLabel: l10n.foldersPlayFolder,
            shuffleLabel: l10n.foldersShuffle,
            // A flat folder plays exactly the tracks listed under it; a tree folder plays its subfolders too.
            onPlay: () => tree ? actions.playFolder(current) : _playListed(actions, trackList, current),
            onShuffle: () => tree
                ? actions.shuffleFolder(current)
                : ref.read(musicActionsProvider).shuffleAll(trackList?.ids ?? const []),
          ),
        ),
      if (error)
        SliverToBoxAdapter(child: MusicMessage(l10n.musicLoadError))
      else if (folderList != null && (current == null || trackList != null)) ...[
        if (folderList.isEmpty && (trackList?.items.isEmpty ?? true))
          SliverToBoxAdapter(child: MusicMessage(l10n.musicFoldersEmpty))
        else ...[
          if (showBar)
            SliverToBoxAdapter(
              child: MusicCountSortBar<FolderSort>(
                count: l10n.commonFolders(folderList.length),
                value: sort,
                options: FolderSort.values,
                labelOf: (s) => sortLabel(l10n, s),
                onChanged: ref.read(musicFolderSortProvider.notifier).set,
                toggle: MusicMenuToggle(label: l10n.musicFoldersTree, value: tree, onChanged: actions.setFolderTree),
              ),
            ),
          SliverList.builder(
            itemCount: folderList.length,
            itemBuilder: (context, i) => _FolderTile(
              key: ValueKey(('folder', folderList[i].id)),
              folder: folderList[i],
              showParent: !tree,
              onTap: () => ref.read(musicFolderPathProvider.notifier).open(folderList[i]),
            ),
          ),
          if (trackList != null && trackList.items.isNotEmpty) ...[
            SliverToBoxAdapter(
              child: SectionHeader(
                title: l10n.foldersTracksInFolder(trackList.items.length),
                padding: const EdgeInsets.fromLTRB(AppSpacing.gutter, AppSpacing.s14, AppSpacing.gutter, AppSpacing.s6),
              ),
            ),
            SliverList.builder(
              itemCount: trackList.items.length,
              itemBuilder: (context, i) => MusicTrackRow(
                key: ValueKey(trackList.items[i].track.id),
                item: trackList.items[i],
                index: i,
                compact: true,
                callbacks: callbacks,
                onPlay: (index) => actions.play(trackList.ids, index, PlaySource.folder, label: current!.name),
              ),
            ),
          ],
        ],
      ],
      SliverToBoxAdapter(child: SizedBox(height: context.contentBottomOf(AppSpacing.s16))),
    ];

    return CustomScrollView(key: PageStorageKey(('music-folders', tree, current?.id)), slivers: slivers);
  }

  static Future<void> _playListed(MusicGroupingActions actions, MusicTrackList? tracks, FolderNode folder) =>
      actions.play(tracks?.ids ?? const [], 0, PlaySource.folder, label: folder.name);
}

/// «Память › Music › Rock»: every segment but the last jumps up.
class _Breadcrumbs extends StatelessWidget {
  const _Breadcrumbs({required this.root, required this.path, required this.onTap});

  final String root;
  final List<FolderNode> path;
  final ValueChanged<int> onTap;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final names = [root, for (final f in path) f.name];
    final segments = <Widget>[];
    for (var i = 0; i < names.length; i++) {
      final last = i == names.length - 1;
      if (i > 0) {
        segments.add(ExcludeSemantics(child: Icon(Icons.chevron_right, size: 14, color: t.textSecondary)));
      }
      final text = Text(
        names[i],
        style: (last ? AppTypography.metaStrong : AppTypography.meta).copyWith(
          color: last ? t.textPrimary : t.textSecondary,
        ),
      );
      segments.add(
        last
            ? Semantics(selected: true, child: text)
            : Semantics(
                button: true,
                child: InkWell(
                  onTap: () => onTap(i),
                  borderRadius: AppRadii.all(AppRadii.r6),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: AppSpacing.s4),
                    child: text,
                  ),
                ),
              ),
      );
    }
    return Semantics(
      container: true,
      label: context.l10n.musicFolderPath,
      explicitChildNodes: true,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(AppSpacing.gutter, AppSpacing.s12, AppSpacing.gutter, 0),
        child: Wrap(
          spacing: AppSpacing.s6,
          runSpacing: AppSpacing.s2,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: segments,
        ),
      ),
    );
  }
}

/// FolderTile: 44×44 r10 tile with the amber folder icon, name, counter, ›.
class _FolderTile extends StatelessWidget {
  const _FolderTile({super.key, required this.folder, required this.onTap, this.showParent = false});

  final FolderNode folder;
  final VoidCallback onTap;

  /// Flat list: the parent path («Music/Rock») precedes the track count.
  final bool showParent;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final l10n = context.l10n;
    final parent = showParent ? musicFolderParentPath(folder.path) : '';
    final count = l10n.commonTracks(folder.trackCount);
    return MusicNavRow(
      title: folder.name,
      subtitle: parent.isEmpty ? count : l10n.commonMetaJoin(parent, count),
      onTap: onTap,
      leading: DecoratedBox(
        decoration: BoxDecoration(color: t.surface2, borderRadius: AppRadii.all(AppRadii.r10)),
        child: SizedBox.square(
          dimension: AppSizes.cover,
          child: Icon(Icons.folder_outlined, size: AppSizes.iconM, color: t.folder),
        ),
      ),
    );
  }
}
