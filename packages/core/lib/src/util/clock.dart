/// Injectable time source.
abstract class Clock {
  const Clock();
  DateTime now();
  int nowMs() => now().millisecondsSinceEpoch;
}

class SystemClock extends Clock {
  const SystemClock();
  @override
  DateTime now() => DateTime.now();
}

/// Test clock you can move manually.
class FakeClock extends Clock {
  FakeClock(this._now);
  DateTime _now;
  @override
  DateTime now() => _now;
  void advance(Duration d) => _now = _now.add(d);
  void set(DateTime t) => _now = t;
}
