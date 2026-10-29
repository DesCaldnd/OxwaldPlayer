import 'package:flutter/material.dart' hide RepeatMode;
import 'package:flutter/semantics.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:oxwald_core/oxwald_core.dart';
import 'package:oxwald_player/oxwald_player.dart';

import '../../domain/providers.dart';
import '../../l10n/l10n.dart';
import '../../ui/theme/app_theme.dart';
import '../../ui/widgets/pills.dart';
import '../../ui/widgets/section_header.dart';
import '../../ui/widgets/track_tile.dart';
import '../player/player_providers.dart';
import 'queue_providers.dart';
import 'queue_rows.dart';
import 'queue_sheets.dart';
import 'queue_widgets.dart';
import 'seen_tracker.dart';

export 'queue_providers.dart';

/// Queue screen (§6.3–6.4, screens 07/08) at `/queue`.
///
/// Reads the live [QueueController] of the [PlaybackFacade]: structural edits
/// (reorder, remove + undo, play next, multiselect, clear, hidden mode) go
/// straight to the controller; playback-affecting commands (jump, reshuffle,
/// modes) go through the facade.
class QueueScreen extends ConsumerStatefulWidget {
  const QueueScreen({super.key, this.callbacks});

  /// Overrides [queueCallbacksProvider].
  final QueueCallbacks? callbacks;

  @override
  ConsumerState<QueueScreen> createState() => _QueueScreenState();
}

class _QueueScreenState extends ConsumerState<QueueScreen> {
  QueueController? _controller;
  final Set<int> _selected = {};
  late final RecommendationSeenTracker _seen = RecommendationSeenTracker(
    indexOf: _activeIndexOf,
    onSeen: (i) => _callbacks.onRecommendationsSeen?.call(i),
  );

  QueueController get _queue => _controller!;
  PlaybackFacade get _facade => ref.read(playbackProvider);
  QueueCallbacks get _callbacks => widget.callbacks ?? ref.read(queueCallbacksProvider);
  bool get _selecting => _selected.isNotEmpty;

  int? _activeIndexOf(int uid) {
    final list = _controller?.state.active ?? const <QueueItem>[];
    for (var i = 0; i < list.length; i++) {
      if (list[i].uid == uid) return i;
    }
    return null;
  }

  void _bind(QueueController controller) {
    if (identical(controller, _controller)) return;
    _controller?.unlisten(_onQueue);
    _controller = controller..listen(_onQueue);
    _loadTracks(controller.state);
  }

  void _onQueue(QueueState s) {
    if (!mounted) return;
    final present = {for (final i in s.upcoming) i.uid};
    setState(() => _selected.retainWhere(present.contains));
    _loadTracks(s);
  }

  void _loadTracks(QueueState s) => ref.read(queueTrackCacheProvider.notifier).ensure(s.items.map((i) => i.trackId));

  @override
  void dispose() {
    _controller?.unlisten(_onQueue);
    _seen.dispose();
    super.dispose();
  }

  // ------------------------------------------------------------- actions

  void _snack(String text, {VoidCallback? undo}) {
    final messenger = ScaffoldMessenger.maybeOf(context);
    if (messenger == null) return;
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(text),
          persist: false,
          action: undo == null ? null : SnackBarAction(label: context.l10n.queueUndo, onPressed: undo),
        ),
      );
  }

  void _showUndo(QueueUndo? token) {
    if (token == null) return;
    _snack(context.l10n.queueRemoved(token.count), undo: () => _queue.undo(token));
  }

  void _remove(Iterable<int> uids) => _showUndo(_queue.removeAll(uids));

  /// «Играть далее» for an item already in the queue: it becomes the last
  /// «Добавлено вами» item (plays right after the current one and the
  /// user's earlier picks).
  void _playNext(QueueItem item) {
    _queue
      ..remove(item.uid)
      ..playNext([QueueTrack(item.trackId, artistKey: item.artistKey)]);
  }

  void _clearUpcoming() => _showUndo(_queue.clearUpcoming());

  void _saveAsPlaylist() => _callbacks.onSaveAsPlaylist?.call(_queue.snapshotTrackIds());

  List<int> _selectedInOrder() => [
    for (final i in _queue.state.active)
      if (_selected.contains(i.uid)) i.uid,
  ];

  void _toggleSelect(int uid) => setState(() => _selected.contains(uid) ? _selected.remove(uid) : _selected.add(uid));

  void _clearSelection() => setState(_selected.clear);

  void _selectionRemove() {
    final uids = _selectedInOrder();
    _clearSelection();
    _remove(uids);
  }

  void _selectionMove({required bool toStart}) {
    final uids = _selectedInOrder();
    _clearSelection();
    toStart ? _queue.moveToStart(uids) : _queue.moveToEnd(uids);
  }

  void _selectionToPlaylist() {
    final byUid = {for (final i in _queue.state.active) i.uid: i.trackId};
    final ids = [for (final uid in _selectedInOrder()) byUid[uid]!];
    _clearSelection();
    _callbacks.onAddToPlaylist?.call(ids);
  }

  void _moveBy(QueueItemRow row, int delta, int upcomingStart, int upcomingEnd) {
    final to = row.activeIndex + delta;
    if (to < upcomingStart || to > upcomingEnd) return;
    _queue.move(row.item.uid, to);
  }

  Future<void> _openTrackMenu(QueueItem item, Track? track) async {
    final l10n = context.l10n;
    final action = await showQueueTrackMenu(
      context,
      title: track?.title ?? '',
      subtitle: track == null ? null : _subtitle(l10n, track),
      track: track,
    );
    if (!mounted || action == null) return;
    switch (action) {
      case QueueTrackAction.playNext:
        _playNext(item);
      case QueueTrackAction.moveToEnd:
        _queue.moveToEnd([item.uid]);
      case QueueTrackAction.remove:
        _remove([item.uid]);
      case QueueTrackAction.openArtist:
        _callbacks.onOpenArtist?.call(track!.displayArtist);
      case QueueTrackAction.openAlbum:
        _callbacks.onOpenAlbum?.call(track!.album, track.displayArtist);
      case QueueTrackAction.similar:
        _callbacks.onSimilar?.call(item.trackId);
    }
  }

  Future<void> _openMore() async {
    final s = _queue.state;
    final action = await showQueueMoreMenu(
      context,
      canReshuffle: s.order == QueueOrder.shuffle,
      canClear: s.upcoming.isNotEmpty,
      hidden: s.hidden,
    );
    if (!mounted || action == null) return;
    switch (action) {
      case QueueMoreAction.reshuffle:
        await _facade.reshuffle();
      case QueueMoreAction.clearUpcoming:
        _clearUpcoming();
      case QueueMoreAction.saveAsPlaylist:
        _saveAsPlaylist();
      case QueueMoreAction.toggleHidden:
        _queue.setHidden(!_queue.state.hidden);
    }
  }

  void _cycleRepeat(RepeatMode mode) => _facade.setRepeat(switch (mode) {
    RepeatMode.off => RepeatMode.all,
    RepeatMode.all => RepeatMode.one,
    RepeatMode.one => RepeatMode.off,
  });

  // ------------------------------------------------------------- building

  String _subtitle(AppLocalizations l10n, Track track, {String? note}) {
    final second = note ?? formatDuration(track.durationMs);
    return track.displayArtist.isEmpty ? second : l10n.commonMetaJoin(track.displayArtist, second);
  }

  String _cover(Track? track, QueueItem item) =>
      track == null ? '${item.trackId}' : (track.album.isNotEmpty ? track.album : track.title);

  @override
  Widget build(BuildContext context) {
    _bind(ref.watch(playbackProvider).queue);
    final tracks = ref.watch(queueTrackCacheProvider);
    final t = context.tokens;
    final state = _queue.state;
    final view = _queue.view;
    _seen.scheduleCheck();

    final slivers = view.concealed
        ? _concealedSlivers(context, view, state, tracks)
        : _openSlivers(context, view, state, tracks);
    // History sits above the scroll origin (`center` = «Сейчас играет»), so the screen opens with the current track at
    // the top of the viewport and the played items are reachable by scrolling up.
    final history = _historySlivers(context, state, tracks);

    Widget? bottom;
    if (view.concealed) {
      bottom = SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(AppSpacing.gutter, AppSpacing.s8, AppSpacing.gutter, AppSpacing.s28),
          child: QueueHideSwitchCard(value: state.hidden, onChanged: _queue.setHidden),
        ),
      );
    } else if (!_selecting && state.current != null) {
      bottom = QueueBottomBar(onClear: state.upcoming.isEmpty ? null : _clearUpcoming, onSave: _saveAsPlaylist);
    }

    return PopScope(
      canPop: !_selecting,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _clearSelection();
      },
      child: Scaffold(
        backgroundColor: t.bgQueue,
        body: SafeArea(
          bottom: false,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (_selecting)
                QueueSelectionBar(
                  count: _selected.length,
                  onCancel: _clearSelection,
                  onRemove: _selectionRemove,
                  onMoveToStart: () => _selectionMove(toStart: true),
                  onMoveToEnd: () => _selectionMove(toStart: false),
                  onAddToPlaylist: _selectionToPlaylist,
                )
              else ...[
                QueueAppBar(onBack: () => Navigator.of(context).maybePop(), onMore: _openMore),
                _chips(context, state),
              ],
              Expanded(
                child: NotificationListener<ScrollNotification>(
                  onNotification: (_) {
                    _seen.scheduleCheck();
                    return false;
                  },
                  child: CustomScrollView(
                    key: const ValueKey('queueScroll'),
                    physics: const ClampingScrollPhysics(),
                    center: history.isEmpty ? null : _centerKey,
                    slivers: [...history, ..._withCenter(slivers)],
                  ),
                ),
              ),
              ?bottom,
            ],
          ),
        ),
      ),
    );
  }

  final Key _centerKey = const ValueKey('queueCenter');

  /// Marks the first sliver (the «Сейчас играет» block) as the scroll origin.
  List<Widget> _withCenter(List<Widget> slivers) {
    final first = slivers.isEmpty ? null : slivers.first;
    if (first is! SliverToBoxAdapter) return slivers;
    return [SliverToBoxAdapter(key: _centerKey, child: first.child), ...slivers.skip(1)];
  }

  /// Already played items of the current pass, dimmed; tap jumps back to the item. Not a spoiler, so also shown in
  /// hidden-queue mode.
  List<Widget> _historySlivers(BuildContext context, QueueState state, Map<int, Track> tracks) {
    final played = QueueSections.of(state).history;
    if (played.isEmpty) return const [];
    final l10n = context.l10n;
    return [
      SliverToBoxAdapter(child: _header(l10n.queueHistory)),
      SliverList.builder(
        itemCount: played.length,
        itemBuilder: (context, i) {
          final item = played[i];
          final track = tracks[item.trackId];
          return Opacity(
            key: ValueKey('history-${item.uid}'),
            opacity: 0.5,
            child: TrackTile(
              title: track?.title ?? '',
              subtitle: track == null ? null : _subtitle(l10n, track),
              coverSeed: _cover(track, item),
              coverRef: track?.coverRef,
              audioPath: track?.path,
              compact: true,
              trailing: TrackTileTrailing.none,
              onTap: _selecting ? null : () => _facade.jumpTo(item.uid),
            ),
          );
        },
      ),
    ];
  }

  Widget _chips(BuildContext context, QueueState state) {
    final l10n = context.l10n;
    final t = context.tokens;
    final wave = state.source == QueueSourceMode.recommendations;
    final shuffle = state.order == QueueOrder.shuffle;
    return Padding(
      padding: const EdgeInsets.fromLTRB(AppSpacing.gutter, AppSpacing.s8, AppSpacing.gutter, 0),
      child: Wrap(
        spacing: AppSpacing.chipGap,
        runSpacing: AppSpacing.chipGap,
        children: [
          AppPill(
            label: l10n.queueWave,
            icon: wave ? Icons.auto_awesome : null,
            variant: wave ? AppPillVariant.tint : AppPillVariant.neutral,
            neutralColor: t.queueChip,
            onTap: () => _facade.setSourceMode(wave ? QueueSourceMode.normal : QueueSourceMode.recommendations),
          ),
          AppPill(
            label: l10n.queueShuffle,
            icon: shuffle ? Icons.shuffle : null,
            variant: shuffle ? AppPillVariant.inverted : AppPillVariant.neutral,
            neutralColor: t.queueChip,
            onTap: () => _facade.setOrder(shuffle ? QueueOrder.sequential : QueueOrder.shuffle),
          ),
          AppPill(
            label: switch (state.repeat) {
              RepeatMode.off => l10n.queueRepeatOff,
              RepeatMode.all => l10n.queueRepeatAll,
              RepeatMode.one => l10n.queueRepeatOne,
            },
            selected: state.repeat != RepeatMode.off,
            neutralColor: t.queueChip,
            onTap: () => _cycleRepeat(state.repeat),
          ),
        ],
      ),
    );
  }

  Widget _header(String title, {String? note, bool noteAccent = false}) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: AppSpacing.gutter),
    child: SectionHeader(title: title, note: note, noteAccent: noteAccent),
  );

  Widget _nowPlaying(BuildContext context, QueueItem item, Map<int, Track> tracks) {
    final l10n = context.l10n;
    final track = tracks[item.trackId];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        _header(l10n.queueNowPlaying),
        TrackTile(
          title: track?.title ?? '',
          subtitle: track == null ? null : _subtitle(l10n, track),
          coverSeed: _cover(track, item),
          coverRef: track?.coverRef,
          audioPath: track?.path,
          isPlaying: true,
          highlighted: true,
          trailing: TrackTileTrailing.none,
          padding: const EdgeInsets.symmetric(horizontal: AppSpacing.gutter - AppSpacing.s10),
        ),
      ],
    );
  }

  List<Widget> _emptySlivers(BuildContext context) => [
    SliverFillRemaining(
      hasScrollBody: false,
      child: Center(
        child: Text(context.l10n.queueEmpty, style: AppTypography.body.copyWith(color: context.tokens.textSecondary)),
      ),
    ),
  ];

  List<Widget> _openSlivers(BuildContext context, QueueView view, QueueState state, Map<int, Track> tracks) {
    final current = view.current;
    final sections = view.sections;
    if (current == null || sections == null) return _emptySlivers(context);
    final l10n = context.l10n;
    final rows = buildUpcomingRows(sections, state.currentIndex);
    final upcomingStart = state.currentIndex + 1;
    final upcomingEnd = state.active.length - 1;
    final fresh = ref.watch(waveFreshShareProvider);

    String headerTitle(QueueHeaderRow h) => switch (h.section) {
      QueueSectionKind.addedByYou => l10n.queueAddedByYou(h.count),
      QueueSectionKind.nextFrom =>
        state.sourceLabel == null || state.sourceLabel!.isEmpty
            ? l10n.queueNextUp
            : l10n.queueNextFrom(state.sourceLabel!),
      QueueSectionKind.recommendations =>
        state.seeds.isEmpty ? l10n.queueRecommendations : l10n.queueWaveByTracks(state.seeds.length),
    };

    Widget buildRow(BuildContext context, int index) {
      final row = rows[index];
      switch (row) {
        case QueueHeaderRow():
          final added = row.section == QueueSectionKind.addedByYou;
          final rec = row.section == QueueSectionKind.recommendations;
          return KeyedSubtree(
            key: ValueKey('header-${row.section.name}'),
            child: _header(
              headerTitle(row),
              note: added && state.source == QueueSourceMode.recommendations
                  ? l10n.queueCountedInWave
                  : (rec && fresh != null ? l10n.queueNewShare((fresh * 100).round()) : null),
              noteAccent: added,
            ),
          );
        case QueueItemRow():
          final tile = _itemTile(context, row, index, tracks, upcomingStart, upcomingEnd);
          return KeyedSubtree(
            key: ValueKey(row.item.uid),
            child: row.section == QueueSectionKind.recommendations
                ? SeenProbe(tracker: _seen, uid: row.item.uid, child: tile)
                : tile,
          );
      }
    }

    return [
      SliverToBoxAdapter(child: _nowPlaying(context, current, tracks)),
      if (state.hidden)
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(AppSpacing.gutter, AppSpacing.s12, AppSpacing.gutter, 0),
            child: Align(
              alignment: Alignment.centerLeft,
              child: AppPill(
                label: l10n.queueHideAgain,
                icon: Icons.visibility_off_outlined,
                neutralColor: context.tokens.queueChip,
                onTap: _queue.hideAgain,
              ),
            ),
          ),
        ),
      SliverReorderableList(
        itemCount: rows.length,
        itemBuilder: buildRow,
        onReorderItem: (oldIndex, newIndex) {
          final target = reorderTarget(rows, state.currentIndex, oldIndex, newIndex);
          if (target != null) _queue.move(target.uid, target.toIndex);
        },
        proxyDecorator: (child, index, animation) => Material(
          color: context.tokens.surface2,
          elevation: 6,
          borderRadius: AppRadii.all(AppRadii.r12),
          child: child,
        ),
      ),
      if (state.order == QueueOrder.shuffle && !_selecting)
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(AppSpacing.gutter, AppSpacing.s20, AppSpacing.gutter, 0),
            child: QueueHideSwitchCard(value: state.hidden, onChanged: _queue.setHidden),
          ),
        ),
      const SliverToBoxAdapter(child: SizedBox(height: AppSpacing.s16)),
    ];
  }

  Widget _itemTile(
    BuildContext context,
    QueueItemRow row,
    int listIndex,
    Map<int, Track> tracks,
    int upcomingStart,
    int upcomingEnd,
  ) {
    final l10n = context.l10n;
    final t = context.tokens;
    final item = row.item;
    final track = tracks[item.trackId];
    final selected = _selected.contains(item.uid);
    final content = Row(
      children: [
        Expanded(
          child: TrackTile(
            title: track?.title ?? '',
            subtitle: track == null ? null : _subtitle(l10n, track),
            coverSeed: _cover(track, item),
            coverRef: track?.coverRef,
            audioPath: track?.path,
            compact: true,
            selectionMode: _selecting,
            selected: selected,
            trailing: _selecting ? TrackTileTrailing.none : TrackTileTrailing.menu,
            onMenu: () => _openTrackMenu(item, track),
            onTap: _selecting ? () => _toggleSelect(item.uid) : () => _facade.jumpTo(item.uid),
            onLongPress: () => _toggleSelect(item.uid),
            padding: EdgeInsets.only(left: AppSpacing.gutter, right: _selecting ? AppSpacing.gutter : 0),
          ),
        ),
        if (!_selecting)
          Padding(
            padding: const EdgeInsets.only(right: AppSpacing.s8),
            child: ReorderableDragStartListener(
              index: listIndex,
              child: Semantics(
                container: true,
                label: l10n.queueDrag,
                child: SizedBox(
                  width: AppSizes.dragHandleWidth,
                  height: AppSizes.hitTarget,
                  child: Icon(Icons.drag_indicator, size: AppSizes.iconM, color: t.textQuaternary),
                ),
              ),
            ),
          ),
      ],
    );
    if (_selecting) return content;
    return Semantics(
      customSemanticsActions: {
        CustomSemanticsAction(label: l10n.queuePlayNext): () => _playNext(item),
        CustomSemanticsAction(label: l10n.queueRemove): () => _remove([item.uid]),
        if (row.activeIndex > upcomingStart)
          CustomSemanticsAction(label: l10n.queueMoveUp): () => _moveBy(row, -1, upcomingStart, upcomingEnd),
        if (row.activeIndex < upcomingEnd)
          CustomSemanticsAction(label: l10n.queueMoveDown): () => _moveBy(row, 1, upcomingStart, upcomingEnd),
      },
      child: Dismissible(
        key: ValueKey('dismiss-${item.uid}'),
        background: const QueueSwipeBackground(remove: false),
        secondaryBackground: const QueueSwipeBackground(remove: true),
        confirmDismiss: (direction) async {
          if (direction == DismissDirection.startToEnd) {
            _playNext(item);
            return false;
          }
          return true;
        },
        onDismissed: (_) => _remove([item.uid]),
        child: content,
      ),
    );
  }

  List<Widget> _concealedSlivers(BuildContext context, QueueView view, QueueState state, Map<int, Track> tracks) {
    final current = view.current;
    if (current == null) return _emptySlivers(context);
    final l10n = context.l10n;
    final added = view.addedByYou;
    final rest = view.remainingCount - added.length;
    final source = state.sourceLabel == null || state.sourceLabel!.isEmpty
        ? l10n.queueAllTracksSource
        : state.sourceLabel!;
    return [
      SliverToBoxAdapter(child: _nowPlaying(context, current, tracks)),
      if (added.isNotEmpty) ...[
        SliverToBoxAdapter(child: _header(l10n.queueAddedByYou(added.length))),
        SliverList.builder(
          itemCount: added.length,
          itemBuilder: (context, i) {
            final item = added[i];
            final track = tracks[item.trackId];
            final isNext = identical(view.visibleNext, item) || view.visibleNext?.uid == item.uid;
            return TrackTile(
              key: ValueKey(item.uid),
              title: track?.title ?? '',
              subtitle: track == null ? null : _subtitle(l10n, track, note: isNext ? l10n.queueNextLabel : null),
              coverSeed: _cover(track, item),
              coverRef: track?.coverRef,
              audioPath: track?.path,
              compact: true,
              trailing: TrackTileTrailing.remove,
              onRemove: () => _remove([item.uid]),
              onTap: () => _facade.jumpTo(item.uid),
            );
          },
        ),
      ],
      if (rest > 0)
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(AppSpacing.gutter, AppSpacing.s20, AppSpacing.gutter, AppSpacing.s16),
            child: QueueSurpriseCard(
              body: l10n.queueSurpriseBody(l10n.commonTracks(rest), source),
              onShowOnce: _queue.revealOnce,
              onReshuffle: state.order == QueueOrder.shuffle ? _facade.reshuffle : null,
            ),
          ),
        ),
    ];
  }
}
