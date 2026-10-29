import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/scheduler.dart';
import 'package:flutter/widgets.dart';

/// "Seen" tracking for recommendation rows (§8.1.3).
///
/// Rows wrap themselves in [SeenProbe]. After each frame that follows a
/// scroll or a rebuild ([scheduleCheck]) the tracker measures every probe
/// against its scroll viewport; a row counts as on screen when at least
/// [minVisibleFraction] of its height is inside the viewport. A row that
/// stays on screen for [dwell] is confirmed, and [onSeen] receives the
/// largest active-list index among confirmed rows whenever it grows.
class RecommendationSeenTracker {
  RecommendationSeenTracker({
    required this.indexOf,
    required this.onSeen,
    this.dwell = const Duration(seconds: 1),
    this.minVisibleFraction = 0.5,
  });

  /// Current index of a queue uid in the active list; null when gone.
  final int? Function(int uid) indexOf;

  /// Reports the last seen active-list index.
  final ValueChanged<int> onSeen;

  final Duration dwell;
  final double minVisibleFraction;

  final _probes = <int, BuildContext>{};

  /// Rows on screen but not yet confirmed → the dwell batch they belong to.
  final _pending = <int, _Batch>{};
  final _confirmed = <int>{};
  int _reported = -1;
  bool _scheduled = false;
  bool _disposed = false;

  /// Largest index reported so far (-1 = none).
  int get reported => _reported;

  void _register(int uid, BuildContext context) {
    _probes[uid] = context;
    scheduleCheck();
  }

  void _unregister(int uid, BuildContext context) {
    if (identical(_probes[uid], context)) _probes.remove(uid);
    scheduleCheck();
  }

  /// Runs [check] after the next frame (layout must be final to measure).
  void scheduleCheck() {
    if (_scheduled || _disposed) return;
    _scheduled = true;
    SchedulerBinding.instance
      ..addPostFrameCallback((_) {
        _scheduled = false;
        check();
      })
      ..ensureVisualUpdate();
  }

  /// Measures all probes now: rows that came on screen start a dwell timer
  /// (one per batch of rows that appeared together); rows that left the
  /// screen drop out of their batch.
  void check() {
    if (_disposed) return;
    final visible = <int>{
      for (final e in _probes.entries)
        if (_isVisible(e.value)) e.key,
    };
    for (final uid in _pending.keys.toList()) {
      if (!visible.contains(uid)) _pending.remove(uid)!.drop(uid);
    }
    final fresh = <int>{
      for (final uid in visible)
        if (!_confirmed.contains(uid) && !_pending.containsKey(uid)) uid,
    };
    if (fresh.isEmpty) return;
    final batch = _Batch(fresh);
    batch.timer = Timer(dwell, () => _confirm(batch));
    for (final uid in fresh) {
      _pending[uid] = batch;
    }
  }

  void _confirm(_Batch batch) {
    if (_disposed) return;
    for (final uid in batch.uids) {
      _pending.remove(uid);
    }
    _confirmed.addAll(batch.uids);
    var last = -1;
    for (final u in _confirmed) {
      last = math.max(last, indexOf(u) ?? -1);
    }
    if (last > _reported) {
      _reported = last;
      onSeen(last);
    }
  }

  bool _isVisible(BuildContext context) {
    if (!context.mounted) return false;
    final box = context.findRenderObject();
    if (box is! RenderBox || !box.attached || !box.hasSize || box.size.height <= 0) return false;
    final viewport = Scrollable.maybeOf(context)?.context.findRenderObject();
    if (viewport is! RenderBox || !viewport.attached || !viewport.hasSize) return false;
    final view = viewport.localToGlobal(Offset.zero) & viewport.size;
    final rect = box.localToGlobal(Offset.zero) & box.size;
    final overlap = rect.intersect(view);
    if (overlap.width <= 0 || overlap.height <= 0) return false;
    return overlap.height >= box.size.height * minVisibleFraction - 0.5;
  }

  void dispose() {
    _disposed = true;
    for (final b in _pending.values) {
      b.timer?.cancel();
    }
    _pending.clear();
    _probes.clear();
  }
}

class _Batch {
  _Batch(this.uids);

  final Set<int> uids;
  Timer? timer;

  void drop(int uid) {
    uids.remove(uid);
    if (uids.isEmpty) timer?.cancel();
  }
}

/// Registers [child] (a recommendation row with queue [uid]) with [tracker].
class SeenProbe extends StatefulWidget {
  const SeenProbe({super.key, required this.tracker, required this.uid, required this.child});

  final RecommendationSeenTracker tracker;
  final int uid;
  final Widget child;

  @override
  State<SeenProbe> createState() => _SeenProbeState();
}

class _SeenProbeState extends State<SeenProbe> {
  @override
  void initState() {
    super.initState();
    widget.tracker._register(widget.uid, context);
  }

  @override
  void didUpdateWidget(SeenProbe old) {
    super.didUpdateWidget(old);
    if (old.uid != widget.uid || !identical(old.tracker, widget.tracker)) {
      old.tracker._unregister(old.uid, context);
      widget.tracker._register(widget.uid, context);
    }
  }

  @override
  void dispose() {
    widget.tracker._unregister(widget.uid, context);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
