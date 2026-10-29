import 'dart:async';
import 'dart:convert';

import 'package:oxwald_data/oxwald_data.dart';
import 'package:oxwald_player/oxwald_player.dart';

/// A restored queue and the position inside its current item.
class RestoredQueue {
  const RestoredQueue(this.state, this.positionMs);

  final QueueState state;
  final int positionMs;
}

/// Maps [QueueState] ↔ the single `queue_state` row ([QueueStateDao]).
///
/// Column mapping: `items_json` = original order, `shuffle_items_json` = the
/// shuffle copy, `seeds_json`, `seen_until`, `current_idx`; everything else
/// (repeat, source, label, hidden, next uid, status, version) goes to
/// `modes_json`.
class QueuePersistence {
  QueuePersistence(this.db);

  final OxwaldDatabase db;

  static SavedQueue encode(QueueState s, {int positionMs = 0}) {
    final j = s.toJson();
    return SavedQueue(
      itemsJson: jsonEncode(j['items']),
      shuffleItemsJson: s.shuffled == null ? null : jsonEncode(j['shuffled']),
      currentIdx: s.currentIndex,
      seedsJson: jsonEncode(s.seeds),
      seenUntil: s.seenUntil,
      modesJson: jsonEncode({
        'version': j['version'],
        'repeat': j['repeat'],
        'source': j['source'],
        'source_label': j['source_label'],
        'hidden': j['hidden'],
        'next_uid': j['next_uid'],
        'status': j['status'],
      }),
      positionMs: positionMs,
    );
  }

  /// Throws [FormatException] on malformed data.
  static RestoredQueue decode(SavedQueue q) {
    try {
      final modes = (jsonDecode(q.modesJson) as Map).cast<String, Object?>();
      final state = QueueState.fromJson({
        ...modes,
        'items': jsonDecode(q.itemsJson),
        'shuffled': q.shuffleItemsJson == null ? null : jsonDecode(q.shuffleItemsJson!),
        'current_index': q.currentIdx,
        'seeds': q.seedsJson == null ? const <int>[] : jsonDecode(q.seedsJson!),
        'seen_until': q.seenUntil ?? -1,
      });
      return RestoredQueue(state, q.positionMs < 0 ? 0 : q.positionMs);
    } on FormatException {
      rethrow;
    } catch (e) {
      throw FormatException('Invalid saved queue: $e');
    }
  }

  Future<void> save(QueueState state, {int positionMs = 0}) =>
      db.queueStateDao.save(encode(state, positionMs: positionMs));

  /// Cheap periodic update. No-op when nothing was saved yet.
  Future<void> savePosition(int currentIdx, int positionMs) => db.queueStateDao.savePosition(currentIdx, positionMs);

  /// Null when nothing is saved or the row is corrupt (it is then cleared).
  Future<RestoredQueue?> load() async {
    final q = await db.queueStateDao.load();
    if (q == null) return null;
    try {
      return decode(q);
    } on FormatException {
      await db.queueStateDao.clear();
      return null;
    }
  }

  Future<void> clear() => db.queueStateDao.clear();
}

/// Creates one-shot / periodic timers; injectable for tests.
typedef TimerFactory = Timer Function(Duration duration, void Function() callback);
typedef PeriodicTimerFactory = Timer Function(Duration period, void Function(Timer timer) callback);

/// Autosave policy for the queue: structural changes ([stateChanged]) are
/// written after a short [debounce] (bursts coalesce into one write), the
/// playback position every [positionInterval] while it changes. Writes are
/// serialized.
class QueueAutosaver {
  QueueAutosaver(
    this.persistence, {
    this.debounce = const Duration(milliseconds: 300),
    this.positionInterval = const Duration(seconds: 5),
    TimerFactory? timer,
    PeriodicTimerFactory? periodic,
  }) : _timer = timer ?? Timer.new,
       _periodic = periodic ?? Timer.periodic;

  final QueuePersistence persistence;
  final Duration debounce;
  final Duration positionInterval;
  final TimerFactory _timer;
  final PeriodicTimerFactory _periodic;

  QueueState? _state;
  int _positionMs = 0;
  bool _dirty = false;
  ({int idx, int pos})? _lastPosition;
  Timer? _debounceTimer;
  Timer? _positionTimer;
  StreamSubscription<QueueState>? _sub;
  Future<void> _chain = Future.value();
  bool _disposed = false;

  /// Saves every state emitted by [changes] (e.g. `QueueController.changes`).
  void attach(Stream<QueueState> changes) {
    unawaited(_sub?.cancel());
    _sub = changes.listen(stateChanged);
  }

  /// The queue structure changed (items, order, current index, modes…).
  void stateChanged(QueueState state) {
    if (_disposed) return;
    _state = state;
    _dirty = true;
    _debounceTimer?.cancel();
    _debounceTimer = _timer(debounce, () => flush().ignore());
    _ensurePositionTimer();
  }

  /// Playback position tick inside the current item.
  void position(int positionMs) {
    if (_disposed) return;
    _positionMs = positionMs < 0 ? 0 : positionMs;
    _ensurePositionTimer();
  }

  void _ensurePositionTimer() =>
      _positionTimer ??= _periodic(positionInterval, (_) => (_dirty ? flush() : _savePositionIfChanged()).ignore());

  Future<void> _savePositionIfChanged() {
    final s = _state;
    if (s == null || _dirty) return _chain;
    final snap = (idx: s.currentIndex, pos: _positionMs);
    if (snap == _lastPosition) return _chain;
    _lastPosition = snap;
    return _enqueue(() => persistence.savePosition(snap.idx, snap.pos));
  }

  /// Writes pending changes now (pause, app going to background, exit).
  Future<void> flush() {
    _debounceTimer?.cancel();
    _debounceTimer = null;
    final s = _state;
    if (s == null) return _chain;
    if (!_dirty) return _savePositionIfChanged();
    _dirty = false;
    final pos = _positionMs;
    _lastPosition = (idx: s.currentIndex, pos: pos);
    return _enqueue(() => persistence.save(s, positionMs: pos), structural: true);
  }

  Future<void> _enqueue(Future<void> Function() write, {bool structural = false}) {
    final next = _chain.then((_) => write());
    _chain = next.catchError((Object _) {
      // Failed write: retry on the next flush / tick.
      _lastPosition = null;
      if (structural) _dirty = true;
    });
    return next;
  }

  /// Flushes and stops timers and the subscription.
  Future<void> dispose() async {
    if (_disposed) return;
    await _sub?.cancel();
    _sub = null;
    _positionTimer?.cancel();
    _positionTimer = null;
    await flush();
    _disposed = true;
  }
}
