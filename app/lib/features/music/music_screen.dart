import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart' show RenderSliver, ScrollDirection;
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
import 'music_grouping_body.dart';
import 'music_grouping_providers.dart';
import 'music_grouping_widgets.dart';
import 'music_header.dart';
import 'music_providers.dart';
import 'music_recommended_providers.dart';
import 'music_root_header.dart';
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
      null when ref.read(musicGroupingProvider) == MusicGrouping.recommended =>
        ref.read(recommendedFeedProvider).value?.quickPickIds,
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

    final status = ref.watch(musicHeaderStatusProvider);
    final selectionBar = selecting
        ? MusicSelectionAppBar(
            count: selection.length,
            onCancel: ref.read(musicSelectionProvider.notifier).clear,
            onSelectAll: () => ref.read(musicSelectionProvider.notifier).selectAll(_visibleIds()),
          )
        : null;

    // Pages (artist / album) keep a static header above their own scroll view; every other header is the first sliver
    // of the scroll view of the grouping: floating + snapping (root), pinned (search, multiselect).
    Widget? pageHeader;
    Widget? sliverHeader;
    var extent = 0.0;
    var pinned = true;
    if (page != null) {
      pageHeader = selectionBar ?? _PageHeader(route: page, onBack: ref.read(musicPageStackProvider.notifier).pop);
    } else if (selectionBar != null) {
      sliverHeader = selectionBar;
      extent = MusicHeaderMetrics.top(context) + MusicHeaderMetrics.selectionContent(context);
    } else if (_searching) {
      sliverHeader = _SearchHeader(controller: _searchController, onClose: _closeSearch);
      extent = MusicHeaderMetrics.top(context) + MusicHeaderMetrics.searchContent(context);
    } else {
      final heights = MusicHeaderMetrics.rootHeights(context);
      sliverHeader = MusicRootHeader(
        grouping: grouping,
        heights: heights,
        onSearch: _openSearch,
        callbacks: widget.callbacks,
      );
      extent = heights.total(
        summary: MusicRootHeader.hasSummary(grouping, status),
        analysis: status == MusicHeaderStatus.analyzing,
      );
      pinned = false;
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
      null when showAll => MusicAllTracksView(callbacks: callbacks),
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
        body: MusicHeaderScope(
          header: sliverHeader,
          extent: extent,
          pinned: pinned,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              ?pageHeader,
              Expanded(child: content),
              if (selecting) MusicSelectionActions(actions: _selectionActions(l10n)),
            ],
          ),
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

class _SearchHeader extends ConsumerWidget {
  const _SearchHeader({required this.controller, required this.onClose});

  final TextEditingController controller;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final t = context.tokens;
    return Padding(
      padding: EdgeInsets.fromLTRB(AppSpacing.gutter, MusicHeaderMetrics.top(context), AppSpacing.s8, AppSpacing.s4),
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

/// «Все» content: the track list with the alphabet index. The header (chips, summary, analysis line) is the first
/// sliver of its scroll view; its counts update rebuilds only the header, never the rows.
class MusicAllTracksView extends StatelessWidget {
  const MusicAllTracksView({super.key, this.callbacks = const MusicCallbacks()});

  final MusicCallbacks callbacks;

  @override
  Widget build(BuildContext context) => _AllTracksList(callbacks: callbacks);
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

  /// Height of the header sliver and whether it stays on screen; the rows start below it.
  double _headerExtent = 0;
  bool _headerPinned = false;

  static const _listPadTop = AppSpacing.s4;

  /// Finds the header sliver's render object: how much of the header is on screen decides where a jump must land.
  final _headerKey = GlobalKey();

  /// Height of the header that is currently painted over the top of the viewport.
  double _visibleHeader() {
    if (_headerPinned) return _headerExtent;
    final sliver = _headerKey.currentContext?.findRenderObject();
    return sliver is RenderSliver ? (sliver.geometry?.paintExtent ?? 0) : 0;
  }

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
    _currentLetter.value = list.letterAt(math.max(0, ((offset - _headerExtent - _listPadTop) / _extent).floor()));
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
    final rowTop = _headerExtent + _listPadTop + index * _extent;
    // The row must land right below the header. A jump down hides a floating header; a jump up keeps whatever part
    // of it is on screen (it is only opened by a finger scrolling up), and that part covers the top of the viewport.
    final up = rowTop < position.pixels;
    final covered = !up
        ? 0.0
        : position.userScrollDirection == ScrollDirection.forward
        ? _headerExtent
        : _visibleHeader();
    final target = rowTop - (_headerPinned ? _headerExtent : covered);
    _scroll.jumpTo(target.clamp(0.0, position.maxScrollExtent));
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

    _headerExtent = MusicHeaderScope.extentOf(context);
    _headerPinned = MusicHeaderScope.pinnedOf(context);

    final List<Widget> slivers;
    var showIndex = false;
    if (list == null) {
      slivers = [
        MusicHeaderSliver(key: _headerKey),
        SliverFillRemaining(
          hasScrollBody: false,
          child: tracks.hasError ? _Message(l10n.musicLoadError) : const SizedBox(),
        ),
      ];
    } else if (list.items.isEmpty) {
      final searching = ref.watch(musicQueryProvider.select((q) => q.search.isNotEmpty));
      slivers = [
        MusicHeaderSliver(key: _headerKey),
        SliverFillRemaining(hasScrollBody: false, child: _Message(searching ? l10n.musicSearchEmpty : l10n.musicEmpty)),
      ];
    } else {
      showIndex = list.letters.length > 1 && !selecting;
      final tilePadding = EdgeInsets.only(
        left: AppSpacing.gutter,
        right: showIndex ? AppSpacing.s28 : AppSpacing.gutter,
      );
      slivers = [
        MusicHeaderSliver(key: _headerKey),
        SliverPadding(
          padding: EdgeInsets.only(top: _listPadTop, bottom: context.contentBottomOf(AppSpacing.s16)),
          sliver: SliverFixedExtentList.builder(
            itemExtent: _extent,
            itemCount: list.items.length,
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
      ];
    }

    final scroll = CustomScrollView(
      key: const PageStorageKey('music-all-tracks'),
      controller: _scroll,
      slivers: slivers,
    );
    return ColoredBox(
      color: t.bg,
      child: Stack(
        children: [
          Positioned.fill(child: scroll),
          if (showIndex)
            Positioned(
              top: _headerExtent,
              bottom: 0,
              right: AppSpacing.s4,
              child: RepaintBoundary(
                child: ValueListenableBuilder<String?>(
                  valueListenable: _currentLetter,
                  builder: (context, current, _) =>
                      AlphabetIndex(letters: list!.letters, current: current, onLetter: _jumpToLetter),
                ),
              ),
            ),
        ],
      ),
    );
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
