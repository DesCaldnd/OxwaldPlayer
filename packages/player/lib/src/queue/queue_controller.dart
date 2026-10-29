import 'dart:async';
import 'dart:math';

import 'package:oxwald_core/oxwald_core.dart';

import 'honest_shuffle.dart';
import 'queue_item.dart';
import 'queue_state.dart';
import 'queue_view.dart';

/// Result of an advance request.
enum AdvanceOutcome {
  /// Moved to the next item of the current pass.
  advanced,

  /// Repeat-one: the same item plays again.
  repeatedOne,

  /// Repeat-all: a new pass started (in shuffle mode, with a new permutation).
  restarted,

  /// Repeat off, end of queue: stop playback.
  ended,

  /// Recommendations source at end of queue: `onNeedMore` was signalled.
  awaitingMore,

  /// Nothing to play.
  empty,
}

/// Position of one removed item, for undo.
class RemovedEntry {
  const RemovedEntry(this.item, this.originalIndex, this.shuffledIndex);
  final QueueItem item;
  final int originalIndex;

  /// Index in the shuffle copy, or null if there was no copy.
  final int? shuffledIndex;
}

/// Undo token returned by removals (§6.4). Restores exact positions in both
/// the original list and the shuffle copy.
class QueueUndo {
  QueueUndo._(List<RemovedEntry> entries) : entries = List.unmodifiable(entries);
  final List<RemovedEntry> entries;
  int get count => entries.length;
}

/// Pure queue logic (§6.1–6.4). All mutations produce a new immutable
/// [QueueState], published to [listen]ers and the [changes] stream.
class QueueController {
  QueueController({Random? random, QueueState? initial, this.recommendationThreshold = 5, this.onNeedMore})
    : _random = random ?? Random() {
    _load(initial ?? QueueState());
  }

  final Random _random;

  /// `needMore` is signalled when fewer than this many upcoming
  /// recommendation items remain (recommendations source only).
  final int recommendationThreshold;

  /// Hook for the external recommendation generator. Receives the number of
  /// upcoming recommendation items. Called at most once until
  /// [appendRecommendations] is called.
  final void Function(int remaining)? onNeedMore;

  final _listeners = <void Function(QueueState)>[];
  final _controller = StreamController<QueueState>.broadcast(sync: true);

  late List<QueueItem> _items;
  List<QueueItem>? _shuffled;
  int? _currentUid;
  late RepeatMode _repeat;
  late QueueSourceMode _source;
  String? _sourceLabel;
  late List<int> _seeds;
  late int _seenUntil;
  late bool _hidden;
  late int _nextUid;
  late QueueStatus _status;
  late QueueState _state;
  bool _needMorePending = false;
  int _revision = 0;
  int? _revealedAt;

  // ---------------------------------------------------------------- reading

  QueueState get state => _state;
  Stream<QueueState> get changes => _controller.stream;

  void listen(void Function(QueueState) listener) => _listeners.add(listener);
  void unlisten(void Function(QueueState) listener) => _listeners.remove(listener);

  /// Structural revision: bumped on every change to the content or order of
  /// the queue (not on plain advancing).
  int get revision => _revision;

  QueueSections get sections => QueueSections.of(_state);

  /// Hidden-queue aware view (§6.3).
  QueueView get view => QueueView.of(_state, revealed: isRevealed);

  /// Shortcut for the mini-player / notification.
  QueueItem? get visibleNext => view.visibleNext;

  /// "Show once" is in effect.
  bool get isRevealed => _revealedAt == _revision;

  /// Track ids in playback order, for "save as playlist".
  List<int> snapshotTrackIds({bool includeRecommendations = false}) => [
    for (final i in _active)
      if (includeRecommendations || !i.isRecommendation) i.trackId,
  ];

  Future<void> dispose() => _controller.close();

  // ------------------------------------------------------------- setting up

  /// Replaces the queue with [tracks] from a source context, starting at
  /// [startIndex]. Keeps the current modes; in shuffle mode the start item
  /// is first and the rest is shuffled.
  void setQueue(List<QueueTrack> tracks, {int startIndex = 0, String? sourceLabel}) {
    _items = [for (final t in tracks) _make(t, QueueOrigin.source)];
    _sourceLabel = sourceLabel;
    _status = QueueStatus.active;
    _needMorePending = false;
    if (_items.isEmpty) {
      _currentUid = null;
      _shuffled = _shuffled == null ? null : [];
    } else {
      _currentUid = _items[startIndex.clamp(0, _items.length - 1)].uid;
      if (_shuffled != null) _shuffled = _shuffleAroundCurrent(_items);
    }
    _seenUntil = _currentIndex;
    _structural();
  }

  /// Restores a persisted snapshot.
  void restore(QueueState state) {
    _load(state);
    _structural();
  }

  void setRepeat(RepeatMode mode) {
    _repeat = mode;
    _emit();
  }

  void setSeeds(List<int> seeds) {
    _seeds = List.of(seeds);
    _emit();
  }

  /// Order axis (§6.2). Turning shuffle on creates the shuffle copy (current
  /// item first, rest shuffled, original untouched); turning it off returns
  /// to the original order positioned at the current item.
  void setOrder(QueueOrder order) {
    if (order == _state.order) return;
    _shuffled = order == QueueOrder.shuffle ? _shuffleAroundCurrent(_items) : null;
    _seenUntil = _currentIndex;
    _structural();
  }

  void toggleShuffle() => setOrder(_shuffled == null ? QueueOrder.shuffle : QueueOrder.sequential);

  /// "Reshuffle": a new shuffle copy with the current item first. Turns
  /// shuffle on if it was off.
  void reshuffle() {
    _shuffled = _shuffleAroundCurrent(_items);
    _seenUntil = _currentIndex;
    _structural();
  }

  /// Source axis (§6.1). Turning recommendations off drops upcoming
  /// recommendation items.
  void setSourceMode(QueueSourceMode mode) {
    if (mode == _source) return;
    _source = mode;
    _needMorePending = false;
    if (mode == QueueSourceMode.normal) {
      final cur = _currentIndex;
      final drop = {
        for (var i = cur + 1; i < _active.length; i++)
          if (_active[i].isRecommendation) _active[i].uid,
      };
      _removeUids(drop);
      if (_status == QueueStatus.awaitingMore) _status = QueueStatus.ended;
      _structural();
    } else {
      _structural();
      _checkNeedMore();
    }
  }

  /// Appends generated recommendation items at the end of both lists.
  List<QueueItem> appendRecommendations(List<QueueTrack> tracks) => replaceRecommendations(const [], tracks);

  /// Atomically replaces part of the generated tail (§8.1 dynamic queue):
  /// removes those of [uids] that are *upcoming* recommendation items (the
  /// current item, history and non-generated items are never touched) from
  /// both lists, then appends [tracks] like [appendRecommendations]. One
  /// structural change.
  List<QueueItem> replaceRecommendations(Iterable<int> uids, List<QueueTrack> tracks) {
    final cur = _currentIndex;
    final requested = uids.toSet();
    _removeUids({
      for (var i = cur + 1; i < _active.length; i++)
        if (_active[i].isRecommendation && requested.contains(_active[i].uid)) _active[i].uid,
    });
    final added = [for (final t in tracks) _make(t, QueueOrigin.recommendation)];
    _items.addAll(added);
    _shuffled?.addAll(added);
    _needMorePending = false;
    _currentUid ??= added.isEmpty ? null : added.first.uid;
    _structural();
    _checkNeedMore();
    return added;
  }

  // -------------------------------------------------------------- advancing

  /// The current track finished playing by itself.
  AdvanceOutcome onTrackCompleted() {
    if (_currentUid == null) return AdvanceOutcome.empty;
    if (_repeat == RepeatMode.one) {
      _status = QueueStatus.active;
      _emit();
      return AdvanceOutcome.repeatedOne;
    }
    return _advance(wrap: _repeat == RepeatMode.all);
  }

  /// Explicit "next" from the user: always advances, even in repeat-one
  /// (which then wraps around like repeat-all at the end of the queue).
  AdvanceOutcome next() {
    if (_currentUid == null) return AdvanceOutcome.empty;
    return _advance(wrap: _repeat != RepeatMode.off);
  }

  /// Steps back within the current pass. Returns false at the first item.
  bool previous() {
    final i = _currentIndex;
    if (i <= 0) return false;
    _currentUid = _active[i - 1].uid;
    _status = QueueStatus.active;
    _emit();
    return true;
  }

  /// Makes [uid] the current item. Returns false if it is not in the queue.
  bool jumpTo(int uid) {
    final i = _indexOf(_active, uid);
    if (i < 0) return false;
    _currentUid = uid;
    _status = QueueStatus.active;
    _touchSeen();
    _emit();
    _checkNeedMore();
    return true;
  }

  AdvanceOutcome _advance({required bool wrap}) {
    final list = _active;
    final i = _currentIndex;
    if (i + 1 < list.length) {
      _currentUid = list[i + 1].uid;
      _status = QueueStatus.active;
      _touchSeen();
      _emit();
      _checkNeedMore();
      return AdvanceOutcome.advanced;
    }
    if (_source == QueueSourceMode.recommendations) {
      _status = QueueStatus.awaitingMore;
      _emit();
      _checkNeedMore();
      return AdvanceOutcome.awaitingMore;
    }
    if (!wrap) {
      _status = QueueStatus.ended;
      _emit();
      return AdvanceOutcome.ended;
    }
    if (_shuffled != null) {
      final last = _shuffled!.last;
      _shuffled = honestShuffle(_shuffled!, _random, previousArtist: last.artistKey, avoidFirstUid: last.uid);
      _revision++;
    }
    _currentUid = _active.first.uid;
    _status = QueueStatus.active;
    _seenUntil = 0;
    _emit();
    return AdvanceOutcome.restarted;
  }

  // ------------------------------------------------------------- management

  /// "Play next": inserts [tracks] at the end of the "Added by you" block
  /// right after the current item, in both lists (§6.2, §6.4).
  List<QueueItem> playNext(List<QueueTrack> tracks) {
    final added = [for (final t in tracks) _make(t, QueueOrigin.manual)];
    if (added.isEmpty) return added;
    void insert(List<QueueItem> list) {
      final cur = _indexOf(list, _currentUid);
      list.insertAll(cur + 1 + manualBlockLength(list, cur), added);
    }

    insert(_items);
    if (_shuffled != null) insert(_shuffled!);
    _afterInsert();
    return added;
  }

  /// "Add to end": appends [tracks] after the last non-recommendation item
  /// (recommendations stay last), in both lists.
  List<QueueItem> addToEnd(List<QueueTrack> tracks) {
    final added = [for (final t in tracks) _make(t, QueueOrigin.manual)];
    if (added.isEmpty) return added;
    void insert(List<QueueItem> list) {
      final cur = _indexOf(list, _currentUid);
      var at = list.length;
      while (at > cur + 1 && list[at - 1].isRecommendation) {
        at--;
      }
      list.insertAll(at, added);
    }

    insert(_items);
    if (_shuffled != null) insert(_shuffled!);
    _afterInsert();
    return added;
  }

  /// Drag: moves [uid] to final index [toIndex] of the active list. In
  /// shuffle mode only the copy changes (§6.2).
  bool move(int uid, int toIndex) {
    final list = _active;
    final from = _indexOf(list, uid);
    if (from < 0) return false;
    final item = list.removeAt(from);
    list.insert(toIndex.clamp(0, list.length), item);
    _structural();
    return true;
  }

  /// Moves the selected items right after the current item, keeping their
  /// relative order. The current item itself is ignored.
  bool moveToStart(Iterable<int> uids) => _moveSelection(uids, toStart: true);

  /// Moves the selected items to the end of the active list.
  bool moveToEnd(Iterable<int> uids) => _moveSelection(uids, toStart: false);

  bool _moveSelection(Iterable<int> uids, {required bool toStart}) {
    final sel = uids.toSet()..remove(_currentUid);
    final list = _active;
    final picked = [
      for (final i in list)
        if (sel.contains(i.uid)) i,
    ];
    if (picked.isEmpty) return false;
    list.removeWhere((i) => sel.contains(i.uid));
    list.insertAll(toStart ? _indexOf(list, _currentUid) + 1 : list.length, picked);
    _structural();
    return true;
  }

  /// Removes one item from both lists. The current item cannot be removed.
  QueueUndo? remove(int uid) => removeAll([uid]);

  /// Multi-select removal. Returns null if nothing was removed.
  QueueUndo? removeAll(Iterable<int> uids) {
    final sel = uids.toSet()..remove(_currentUid);
    final token = _removeUids(sel);
    if (token == null) return null;
    _structural();
    _checkNeedMore();
    return token;
  }

  /// "Clear upcoming": removes everything after the current item of the
  /// active list (and those items from the original too).
  QueueUndo? clearUpcoming() => removeAll([for (final i in _state.upcoming) i.uid]);

  /// Restores items removed with [token] at their recorded positions
  /// (clamped if the queue changed since). Items already present are
  /// skipped. Returns the number of restored items.
  int undo(QueueUndo token) {
    final present = {for (final i in _items) i.uid};
    final todo = [
      for (final e in token.entries)
        if (!present.contains(e.item.uid)) e,
    ];
    if (todo.isEmpty) return 0;
    todo.sort((a, b) => a.originalIndex.compareTo(b.originalIndex));
    for (final e in todo) {
      _items.insert(e.originalIndex.clamp(0, _items.length), e.item);
    }
    final copy = _shuffled;
    if (copy != null) {
      final cur = _indexOf(copy, _currentUid);
      final known = [
        for (final e in todo)
          if (e.shuffledIndex != null) e,
      ]..sort((a, b) => a.shuffledIndex!.compareTo(b.shuffledIndex!));
      for (final e in known) {
        copy.insert(e.shuffledIndex!.clamp(0, copy.length), e.item);
      }
      // Removed while sequential: put them right after the current item.
      copy.insertAll(cur + 1, [
        for (final e in todo)
          if (e.shuffledIndex == null) e.item,
      ]);
    }
    if (_currentUid == null) {
      _currentUid = _active.first.uid;
      _status = QueueStatus.active;
    }
    _structural();
    return todo.length;
  }

  // ------------------------------------------------------------ hidden queue

  /// Hidden-queue option (§6.3).
  void setHidden(bool hidden) {
    _hidden = hidden;
    _revealedAt = null;
    _emit();
  }

  /// "Show once": reveals the full queue until the next structural change
  /// or [hideAgain]; the hidden option stays on.
  void revealOnce() {
    _revealedAt = _revision;
    if (_active.isNotEmpty) _seenUntil = _active.length - 1;
    _emit();
  }

  void hideAgain() {
    _revealedAt = null;
    _emit();
  }

  // ---------------------------------------------------------------- helpers

  List<QueueItem> get _active => _shuffled ?? _items;

  int get _currentIndex => _indexOf(_active, _currentUid);

  static int _indexOf(List<QueueItem> list, int? uid) {
    if (uid == null) return -1;
    for (var i = 0; i < list.length; i++) {
      if (list[i].uid == uid) return i;
    }
    return -1;
  }

  QueueItem _make(QueueTrack t, QueueOrigin origin) =>
      QueueItem(uid: _nextUid++, trackId: t.trackId, origin: origin, artistKey: t.artistKey);

  List<QueueItem> _shuffleAroundCurrent(List<QueueItem> source) {
    final cur = _indexOf(source, _currentUid);
    if (cur < 0) return [];
    final current = source[cur];
    final rest = [
      for (final i in source)
        if (i.uid != current.uid && !i.isRecommendation) i,
    ];
    final shuffledRest = honestShuffle(rest, _random, previousArtist: current.artistKey);
    // Recommendations source + shuffle (§8.1): only the already generated
    // items are shuffled, among themselves, and stay after the rest; items
    // generated later are appended in generation order.
    final recs = [
      for (final i in source)
        if (i.uid != current.uid && i.isRecommendation) i,
    ];
    final before = shuffledRest.isEmpty ? current : shuffledRest.last;
    return [current, ...shuffledRest, ...honestShuffle(recs, _random, previousArtist: before.artistKey)];
  }

  QueueUndo? _removeUids(Set<int> uids) {
    if (uids.isEmpty) return null;
    final entries = <RemovedEntry>[];
    for (var i = 0; i < _items.length; i++) {
      final item = _items[i];
      if (uids.contains(item.uid)) {
        entries.add(RemovedEntry(item, i, _shuffled == null ? null : _indexOf(_shuffled!, item.uid)));
      }
    }
    if (entries.isEmpty) return null;
    _items.removeWhere((i) => uids.contains(i.uid));
    _shuffled?.removeWhere((i) => uids.contains(i.uid));
    return QueueUndo._(entries);
  }

  void _afterInsert() {
    if (_currentUid == null) {
      _currentUid = _active.first.uid;
      _status = QueueStatus.active;
    }
    _structural();
  }

  void _touchSeen() {
    final i = _currentIndex;
    if (i > _seenUntil) _seenUntil = i;
  }

  void _checkNeedMore() {
    if (_source != QueueSourceMode.recommendations || _needMorePending) return;
    final remaining = _state.upcoming.where((i) => i.isRecommendation).length;
    if (remaining >= recommendationThreshold && _status != QueueStatus.awaitingMore) {
      return;
    }
    _needMorePending = true;
    onNeedMore?.call(remaining);
  }

  void _load(QueueState s) {
    _items = List.of(s.items);
    _shuffled = s.shuffled == null ? null : List.of(s.shuffled!);
    _currentUid = s.current?.uid;
    _repeat = s.repeat;
    _source = s.source;
    _sourceLabel = s.sourceLabel;
    _seeds = List.of(s.seeds);
    _seenUntil = s.seenUntil;
    _hidden = s.hidden;
    var maxUid = 0;
    for (final i in s.items) {
      if (i.uid > maxUid) maxUid = i.uid;
    }
    _nextUid = max(s.nextUid, maxUid + 1);
    _status = s.status;
    _needMorePending = false;
    _state = _build();
  }

  void _structural() {
    _revision++;
    _emit();
  }

  QueueState _build() => QueueState(
    items: _items,
    shuffled: _shuffled,
    currentIndex: _currentIndex,
    repeat: _repeat,
    source: _source,
    sourceLabel: _sourceLabel,
    seeds: _seeds,
    seenUntil: _seenUntil,
    hidden: _hidden,
    nextUid: _nextUid,
    status: _status,
  );

  void _emit() {
    _state = _build();
    for (final l in List.of(_listeners)) {
      l(_state);
    }
    if (!_controller.isClosed) _controller.add(_state);
  }
}
