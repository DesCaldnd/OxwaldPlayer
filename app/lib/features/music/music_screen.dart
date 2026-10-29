import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:oxwald_core/oxwald_core.dart';

import '../../domain/cover_image_cache.dart';
import '../../domain/library_repository.dart';
import '../../l10n/l10n.dart';
import '../../ui/theme/app_theme.dart';
import '../../ui/widgets/widgets.dart';
import 'alphabet.dart';
import 'music_albums_view.dart';
import 'music_artists_view.dart';
import 'music_format.dart';
import 'music_grouping_body.dart';
import 'music_grouping_providers.dart';
import 'music_grouping_widgets.dart';
import 'music_providers.dart';
import 'music_selection.dart';
import 'music_sheets.dart';

export 'music_sheets.dart' show MusicCallbacks;

/// Music tab root «Музыка» (§3.3, design 00/03): grouping chips, the
/// all-tracks list with summary, analysis progress, fast scroll, search,
/// sort/filter and multiselect.
class MusicScreen extends ConsumerStatefulWidget {
  const MusicScreen({super.key, this.callbacks = const MusicCallbacks()});

  final MusicCallbacks callbacks;

  @override
  ConsumerState<MusicScreen> createState() => _MusicScreenState();
}

class _MusicScreenState extends ConsumerState<MusicScreen> {
  final _searchController = TextEditingController();
  bool _searching = false;

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  void _openSearch() {
    ref.read(musicGroupingProvider.notifier).select(MusicGrouping.all);
    setState(() => _searching = true);
  }

  void _closeSearch() {
    _searchController.clear();
    ref.read(musicQueryProvider.notifier).setSearch('');
    setState(() => _searching = false);
  }

  /// Track menu hooks: «Перейти к исполнителю / альбому» navigate inside
  /// the tab, then notify the outer [MusicScreen.callbacks].
  MusicCallbacks get _callbacks {
    final outer = widget.callbacks;
    return MusicCallbacks(
      onAddToPlaylist: outer.onAddToPlaylist,
      onEditTags: outer.onEditTags,
      onOpenArtist: (artist) {
        ref.read(musicPageStackProvider.notifier).openArtist(artist);
        outer.onOpenArtist?.call(artist);
      },
      onOpenAlbum: (album, artist) {
        ref.read(musicPageStackProvider.notifier).openAlbum(album, artist);
        outer.onOpenAlbum?.call(album, artist);
      },
    );
  }

  /// Whether the all-tracks list is the visible content.
  bool get _showsAll =>
      ref.read(musicPageStackProvider).isEmpty && (_searching || ref.read(musicGroupingProvider) == MusicGrouping.all);

  /// Ids of the track list currently on screen, in display order.
  List<int> _visibleIds() {
    final page = ref.read(musicPageStackProvider).lastOrNull;
    final List<int>? ids = switch (page) {
      MusicArtistRoute(:final artist) => ref.read(musicArtistTracksProvider(artist)).value?.ids,
      MusicAlbumRoute(:final album, :final artist) => ref.read(musicAlbumTracksProvider((album, artist))).value?.ids,
      null when _showsAll => ref.read(musicTracksProvider).value?.ids,
      null => switch (ref.read(musicFolderPathProvider).lastOrNull) {
        final folder? when ref.read(musicGroupingProvider) == MusicGrouping.folders =>
          ref.read(musicFolderTracksProvider(folder.id)).value?.ids,
        _ => null,
      },
    };
    return ids ?? const <int>[];
  }

  /// Selected ids in list order (plus any not currently visible).
  List<int> _selectedIds() {
    final selection = ref.read(musicSelectionProvider);
    final listIds = _visibleIds();
    final ordered = [
      for (final id in listIds)
        if (selection.contains(id)) id,
    ];
    final seen = ordered.toSet();
    return [
      ...ordered,
      for (final id in selection)
        if (!seen.contains(id)) id,
    ];
  }

  Future<void> _onSelectionAction(Future<void> Function(MusicActions actions, List<int> ids) action) async {
    final ids = _selectedIds();
    ref.read(musicSelectionProvider.notifier).clear();
    await action(ref.read(musicActionsProvider), ids);
  }

  Future<void> _deleteSelected() async {
    final ids = _selectedIds();
    if (!await confirmDeleteFiles(context, ids.length)) return;
    ref.read(musicSelectionProvider.notifier).clear();
    await ref.read(musicActionsProvider).deleteFiles(ids);
  }

  List<MusicSelectionAction> _selectionActions(AppLocalizations l10n) {
    final showingHidden = _showsAll && ref.watch(musicQueryProvider.select((q) => q.filter == TrackFilterKind.hidden));
    final callbacks = widget.callbacks;
    return [
      MusicSelectionAction(
        icon: Icons.play_arrow_rounded,
        label: l10n.selectionPlay,
        onTap: () => _onSelectionAction((a, ids) => a.playFrom(ids, 0)),
      ),
      MusicSelectionAction(
        icon: Icons.playlist_play,
        label: l10n.selectionPlayNext,
        onTap: () => _onSelectionAction((a, ids) => a.playNext(ids)),
      ),
      MusicSelectionAction(
        icon: Icons.playlist_add,
        label: l10n.selectionPlayLast,
        onTap: () => _onSelectionAction((a, ids) => a.addToEnd(ids)),
      ),
      MusicSelectionAction(
        icon: Icons.edit_outlined,
        label: l10n.selectionTags,
        onTap: () => _onSelectionAction((a, ids) async => callbacks.onEditTags?.call(ids)),
      ),
      MusicSelectionAction(
        icon: Icons.library_add_outlined,
        label: l10n.musicMenuAddToPlaylist,
        onTap: () => _onSelectionAction((a, ids) async => callbacks.onAddToPlaylist?.call(ids)),
      ),
      MusicSelectionAction(
        icon: Icons.favorite_border,
        label: l10n.musicMenuLike,
        onTap: () => _onSelectionAction((a, ids) => a.setRating(ids, Rating.like)),
      ),
      MusicSelectionAction(
        icon: showingHidden ? Icons.visibility_outlined : Icons.visibility_off_outlined,
        label: showingHidden ? l10n.musicMenuUnhide : l10n.musicMenuHide,
        onTap: () => _onSelectionAction((a, ids) => a.setHidden(ids, !showingHidden)),
      ),
      MusicSelectionAction(
        icon: Icons.delete_outline,
        label: l10n.commonDelete,
        destructive: true,
        onTap: _deleteSelected,
      ),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final selection = ref.watch(musicSelectionProvider);
    final grouping = ref.watch(musicGroupingProvider);
    final pages = ref.watch(musicPageStackProvider);
    final page = pages.lastOrNull;
    final folderDepth = grouping == MusicGrouping.folders && !_searching
        ? ref.watch(musicFolderPathProvider.select((p) => p.length))
        : 0;
    final selecting = selection.isNotEmpty;
    final callbacks = _callbacks;

    final Widget header;
    if (selecting) {
      header = MusicSelectionAppBar(
        count: selection.length,
        onCancel: ref.read(musicSelectionProvider.notifier).clear,
        onSelectAll: () => ref.read(musicSelectionProvider.notifier).selectAll(_visibleIds()),
      );
    } else if (page != null) {
      header = _PageHeader(route: page, onBack: ref.read(musicPageStackProvider.notifier).pop);
    } else if (_searching) {
      header = _SearchHeader(controller: _searchController, onClose: _closeSearch);
    } else {
      header = Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          TabRootHeader(
            title: l10n.musicTitle,
            actions: [
              AppIconButton(icon: Icons.search, semanticLabel: l10n.commonSearch, onPressed: _openSearch),
              if (grouping == MusicGrouping.all)
                AppIconButton(
                  icon: Icons.filter_list,
                  semanticLabel: l10n.musicSort,
                  onPressed: () => showSortFilterSheet(context),
                ),
              if (grouping == MusicGrouping.artists || grouping == MusicGrouping.albums)
                _LayoutToggle(grouping: grouping),
            ],
          ),
          SegmentChips(
            semanticLabel: l10n.musicGrouping,
            labels: [l10n.musicGroupAll, l10n.musicGroupFolders, l10n.musicGroupArtists, l10n.musicGroupAlbums],
            selectedIndex: grouping.index,
            onSelected: (i) => ref.read(musicGroupingProvider.notifier).select(MusicGrouping.values[i]),
          ),
        ],
      );
    }

    final showAll = grouping == MusicGrouping.all || _searching;
    final Widget content = switch (page) {
      MusicArtistRoute(:final artist) => MusicArtistPage(key: ValueKey(page), artist: artist, callbacks: callbacks),
      MusicAlbumRoute(:final album, :final artist) => MusicAlbumPage(
        key: ValueKey(page),
        album: album,
        artist: artist,
        callbacks: callbacks,
      ),
      null when showAll => MusicAllTracksView(callbacks: callbacks, showSummary: !_searching),
      null => MusicGroupingBody(grouping: grouping, callbacks: callbacks),
    };
    return PopScope(
      canPop: !selecting && !_searching && pages.isEmpty && folderDepth == 0,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) return;
        if (ref.read(musicSelectionProvider).isNotEmpty) {
          ref.read(musicSelectionProvider.notifier).clear();
        } else if (_searching) {
          _closeSearch();
        } else if (!ref.read(musicPageStackProvider.notifier).pop()) {
          ref.read(musicFolderPathProvider.notifier).pop();
        }
      },
      child: Scaffold(
        body: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            header,
            Expanded(child: content),
            if (selecting) MusicSelectionActions(actions: _selectionActions(l10n)),
          ],
        ),
      ),
    );
  }
}

/// Header of a pushed artist / album page.
class _PageHeader extends ConsumerWidget {
  const _PageHeader({required this.route, required this.onBack});

  final MusicRoute route;
  final VoidCallback onBack;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    switch (route) {
      case MusicArtistRoute(:final artist):
        final tracks = ref.watch(musicArtistTracksProvider(artist)).value;
        final albums = ref.watch(musicArtistAlbumsProvider(artist)).value;
        return MusicPageHeader(
          title: musicArtistName(l10n, artist),
          subtitle: tracks == null || albums == null
              ? null
              : l10n.commonMetaJoin(l10n.commonAlbums(albums.length), l10n.commonTracks(tracks.items.length)),
          onBack: onBack,
        );
      case MusicAlbumRoute(:final album, :final artist):
        return MusicPageHeader(
          title: musicAlbumName(l10n, album),
          subtitle: musicArtistName(l10n, artist),
          onBack: onBack,
        );
    }
  }
}

/// «Вид: сетка или список» for artists / albums.
class _LayoutToggle extends ConsumerWidget {
  const _LayoutToggle({required this.grouping});

  final MusicGrouping grouping;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final provider = grouping == MusicGrouping.artists ? musicArtistLayoutProvider : musicAlbumLayoutProvider;
    final layout = ref.watch(provider);
    return AppIconButton(
      icon: layout == MusicLayout.grid ? Icons.view_list_outlined : Icons.grid_view,
      semanticLabel: context.l10n.albumsViewToggle,
      onPressed: () =>
          ref.read(provider.notifier).set(layout == MusicLayout.grid ? MusicLayout.list : MusicLayout.grid),
    );
  }
}

class _SearchHeader extends ConsumerWidget {
  const _SearchHeader({required this.controller, required this.onClose});

  final TextEditingController controller;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final t = context.tokens;
    final top = math.max(AppSpacing.pushedHeaderTop, MediaQuery.paddingOf(context).top + AppSpacing.s8);
    return Padding(
      padding: EdgeInsets.fromLTRB(AppSpacing.gutter, top, AppSpacing.s8, AppSpacing.s4),
      child: Row(
        children: [
          Expanded(
            child: TextField(
              controller: controller,
              autofocus: true,
              textInputAction: TextInputAction.search,
              style: AppTypography.body.copyWith(color: t.textPrimary),
              decoration: InputDecoration(
                hintText: l10n.musicSearchHint,
                isDense: true,
                prefixIcon: Icon(Icons.search, size: AppSizes.iconS, color: t.textSecondary),
              ),
              onChanged: ref.read(musicQueryProvider.notifier).setSearchDebounced,
              onSubmitted: ref.read(musicQueryProvider.notifier).setSearch,
            ),
          ),
          const SizedBox(width: AppSpacing.s4),
          AppIconButton(icon: Icons.close, semanticLabel: l10n.musicSearchClose, onPressed: onClose),
        ],
      ),
    );
  }
}

/// «Все» content: summary row, analysis progress, the track list with the
/// alphabet index.
///
/// The summary (library counts, which change with every analysed file) and the list are separate widgets: a counts
/// update rebuilds only the header, never the rows.
class MusicAllTracksView extends StatelessWidget {
  const MusicAllTracksView({super.key, this.callbacks = const MusicCallbacks(), this.showSummary = true});

  final MusicCallbacks callbacks;

  /// Summary row and analysis card (hidden while searching).
  final bool showSummary;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      if (showSummary) const _SummaryHeader(),
      SizedBox(height: showSummary ? AppSpacing.s8 : 0),
      Expanded(child: _AllTracksList(callbacks: callbacks)),
    ],
  );
}

/// Summary row + analysis card; hidden until the counts are known.
class _SummaryHeader extends ConsumerWidget {
  const _SummaryHeader();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final counts = ref.watch(musicCountsProvider).value;
    if (counts == null) return const SizedBox.shrink();
    List<int> ids() => ref.read(musicTracksProvider).value?.ids ?? const [];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _SummaryRow(
          counts: counts,
          onShuffle: () => ref.read(musicActionsProvider).shuffleAll(ids()),
          onWave: () => ref.read(musicActionsProvider).wave(ids()),
        ),
        if (counts.tracks > 0 && counts.analyzed < counts.tracks) _AnalysisCard(counts: counts),
      ],
    );
  }
}

class _AllTracksList extends ConsumerStatefulWidget {
  const _AllTracksList({required this.callbacks});

  final MusicCallbacks callbacks;

  @override
  ConsumerState<_AllTracksList> createState() => _AllTracksListState();
}

class _AllTracksListState extends ConsumerState<_AllTracksList> {
  final _scroll = ScrollController();
  final _currentLetter = ValueNotifier<String?>(null);
  MusicTrackList? _list;
  double _extent = AppSizes.trackRow;

  @override
  void initState() {
    super.initState();
    _scroll.addListener(_updateLetter);
  }

  @override
  void dispose() {
    _scroll.dispose();
    _currentLetter.dispose();
    super.dispose();
  }

  void _updateLetter() {
    final list = _list;
    if (list == null) return;
    final offset = _scroll.hasClients ? _scroll.offset : 0.0;
    _currentLetter.value = list.letterAt((offset / _extent).floor());
  }

  /// Low-priority thumbnails of the first rows, so the top of the list is ready before the user scrolls.
  void _prefetchCovers(MusicTrackList? list) {
    if (list == null) return;
    ref.read(coverImageCacheProvider).prefetch([
      for (final item in list.items.take(_prefetchRows))
        if (item.track.coverRef == 'embedded') item.track.path,
    ], CoverSize.thumb);
  }

  static const _prefetchRows = 100;

  void _jumpToLetter(String letter) {
    final index = _list?.firstIndexOf(letter);
    if (index == null || !_scroll.hasClients) return;
    final position = _scroll.position;
    _scroll.jumpTo(math.min(index * _extent, position.maxScrollExtent));
    _currentLetter.value = letter;
  }

  TextScaler? _extentScaler;
  TextStyle? _extentStyle;

  /// [rowExtent], measured again only when the text scale or base style changed (it lays out two TextPainters).
  double _rowExtentFor(TextScaler scaler, TextStyle base) {
    if (_extentScaler != scaler || _extentStyle != base) {
      _extentScaler = scaler;
      _extentStyle = base;
      _extent = rowExtent(scaler, base);
    }
    return _extent;
  }

  /// Row height: 60, or taller when the text scale needs it (fixed extent
  /// keeps scrolling and jumping O(1) for 20 000+ rows).
  static double rowExtent(TextScaler scaler, TextStyle base) {
    double lineHeight(TextStyle style) {
      final painter = TextPainter(
        text: TextSpan(text: 'Ag', style: base.merge(style)),
        textDirection: TextDirection.ltr,
        textScaler: scaler,
        maxLines: 1,
      )..layout();
      final h = painter.height;
      painter.dispose();
      return h;
    }

    final content =
        AppSpacing.s6 * 2 + lineHeight(AppTypography.listTitle) + AppSpacing.s2 + lineHeight(AppTypography.meta);
    return math.max(AppSizes.trackRow, content.ceilToDouble() + 2);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final t = context.tokens;
    ref.listen(musicQueryProvider, (_, _) {
      if (_scroll.hasClients) _scroll.jumpTo(0);
    });
    final tracks = ref.watch(musicTracksProvider);
    final list = tracks.value;
    final selecting = ref.watch(musicSelectionProvider.select((s) => s.isNotEmpty));
    _extent = _rowExtentFor(MediaQuery.textScalerOf(context), DefaultTextStyle.of(context).style);
    if (!identical(list, _list)) {
      _list = list;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        _updateLetter();
        _prefetchCovers(list);
      });
    }

    final Widget body;
    if (list == null) {
      body = tracks.hasError ? _Message(l10n.musicLoadError) : const SizedBox.expand();
    } else if (list.items.isEmpty) {
      final searching = ref.watch(musicQueryProvider.select((q) => q.search.isNotEmpty));
      body = _Message(searching ? l10n.musicSearchEmpty : l10n.musicEmpty);
    } else {
      final showIndex = list.letters.length > 1 && !selecting;
      final tilePadding = EdgeInsets.only(
        left: AppSpacing.gutter,
        right: showIndex ? AppSpacing.s28 : AppSpacing.gutter,
      );
      body = Stack(
        children: [
          Positioned.fill(
            child: ListView.builder(
              key: const PageStorageKey('music-all-tracks'),
              controller: _scroll,
              itemExtent: _extent,
              itemCount: list.items.length,
              padding: const EdgeInsets.only(top: AppSpacing.s4, bottom: AppSpacing.s16),
              itemBuilder: (context, i) => MusicTrackRow(
                key: ValueKey(list.items[i].track.id),
                item: list.items[i],
                index: i,
                padding: tilePadding,
                callbacks: widget.callbacks,
                onPlay: (index) => ref.read(musicActionsProvider).playFrom(list.ids, index),
              ),
            ),
          ),
          if (showIndex)
            Positioned(
              top: 0,
              bottom: 0,
              right: AppSpacing.s4,
              child: RepaintBoundary(
                child: ValueListenableBuilder<String?>(
                  valueListenable: _currentLetter,
                  builder: (context, current, _) =>
                      AlphabetIndex(letters: list.letters, current: current, onLetter: _jumpToLetter),
                ),
              ),
            ),
        ],
      );
    }

    return ColoredBox(color: t.bg, child: body);
  }
}

class _Message extends StatelessWidget {
  const _Message(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.all(AppSpacing.s32),
    child: Align(
      alignment: Alignment.topCenter,
      child: Text(
        text,
        textAlign: TextAlign.center,
        style: AppTypography.body.copyWith(color: context.tokens.textSecondary),
      ),
    ),
  );
}

/// ListSummaryBar: «4 830 треков · 312 ч» + «Перемешать» + «Волна».
class _SummaryRow extends StatelessWidget {
  const _SummaryRow({required this.counts, required this.onShuffle, required this.onWave});

  final LibraryCounts counts;
  final VoidCallback onShuffle;
  final VoidCallback onWave;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final t = context.tokens;
    return Padding(
      padding: const EdgeInsets.fromLTRB(AppSpacing.gutter, AppSpacing.s14, AppSpacing.gutter, 0),
      child: Wrap(
        alignment: WrapAlignment.spaceBetween,
        crossAxisAlignment: WrapCrossAlignment.center,
        runSpacing: AppSpacing.s8,
        spacing: AppSpacing.s8,
        children: [
          Text(musicSummaryText(l10n, counts), style: AppTypography.meta.copyWith(color: t.textSecondary)),
          Wrap(
            spacing: AppSpacing.s8,
            runSpacing: AppSpacing.s8,
            children: [
              _SmallButton(
                icon: Icons.shuffle,
                label: l10n.musicShuffle,
                background: t.surface2,
                foreground: t.textPrimary,
                onTap: onShuffle,
              ),
              _SmallButton(
                icon: Icons.auto_awesome,
                label: l10n.musicWave,
                background: t.accentTint,
                foreground: t.accentOnTint,
                strong: true,
                onTap: onWave,
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// 36h r10 button with an 18px leading icon.
class _SmallButton extends StatelessWidget {
  const _SmallButton({
    required this.icon,
    required this.label,
    required this.background,
    required this.foreground,
    required this.onTap,
    this.strong = false,
  });

  final IconData icon;
  final String label;
  final Color background;
  final Color foreground;
  final VoidCallback onTap;
  final bool strong;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      child: Material(
        color: background,
        borderRadius: AppRadii.all(AppRadii.r10),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 36),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: AppSpacing.s12, vertical: AppSpacing.s6),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(icon, size: AppSizes.iconXS, color: foreground),
                  const SizedBox(width: AppSpacing.s6),
                  Text(
                    label,
                    style: (strong ? AppTypography.metaStrong : AppTypography.meta).copyWith(color: foreground),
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

/// InlineProgressCard «Анализ настроения · на зарядке  3 120 / 4 830».
class _AnalysisCard extends StatelessWidget {
  const _AnalysisCard({required this.counts});

  final LibraryCounts counts;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final t = context.tokens;
    final style = AppTypography.small;
    return Padding(
      padding: const EdgeInsets.fromLTRB(AppSpacing.gutter, AppSpacing.s12, AppSpacing.gutter, 0),
      child: Semantics(
        container: true,
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: t.surfaceInset,
            borderRadius: AppRadii.all(AppRadii.r12),
            border: Border.all(color: t.surfaceInsetBorder),
          ),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: AppSpacing.s12, vertical: AppSpacing.s10),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              mainAxisSize: MainAxisSize.min,
              children: [
                Wrap(
                  alignment: WrapAlignment.spaceBetween,
                  spacing: AppSpacing.s8,
                  children: [
                    Text(l10n.musicMoodAnalysisCharging, style: style.copyWith(color: t.textSecondaryStrong)),
                    Text(
                      l10n.commonProgressOf(counts.analyzed, counts.tracks),
                      style: style.copyWith(color: t.textSecondary),
                    ),
                  ],
                ),
                const SizedBox(height: AppSpacing.s8),
                ClipRRect(
                  borderRadius: AppRadii.all(AppRadii.r2),
                  child: LinearProgressIndicator(
                    value: counts.analyzed / counts.tracks,
                    minHeight: 4,
                    color: t.accent,
                    backgroundColor: t.track,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
