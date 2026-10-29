import 'dart:async';

/// Spaces calls at least [interval] apart (MusicBrainz: 1 request per second).
///
/// Calls are served in order; [now] / [sleep] are injectable for fake-clock tests.
class RateLimiter {
  RateLimiter(
    this.interval, {
    DateTime Function()? now,
    Future<void> Function(Duration)? sleep,
  }) : _now = now ?? DateTime.now,
       _sleep = sleep ?? ((d) => Future<void>.delayed(d));

  final Duration interval;
  final DateTime Function() _now;
  final Future<void> Function(Duration) _sleep;

  DateTime? _next;
  Future<void> _tail = Future<void>.value();

  /// Completes when the caller may send one request.
  Future<void> acquire() {
    final turn = _tail.then((_) async {
      final due = _next;
      final now = _now();
      if (due != null && due.isAfter(now)) await _sleep(due.difference(now));
      _next = _now().add(interval);
    });
    _tail = turn.catchError((Object _) {});
    return turn;
  }
}
