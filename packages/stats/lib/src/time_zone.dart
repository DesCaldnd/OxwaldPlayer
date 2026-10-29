/// Local-time handling for stats (§9.3).
///
/// All timestamps in the app are UTC milliseconds since epoch. Stats group them
/// by *local* calendar days/months/hours. Instead of relying on `DateTime`'s
/// process-wide local zone (which cannot be changed inside a test), every
/// computation takes a [LocalTimeZone] that maps a UTC instant to its UTC
/// offset. Production code uses [SystemTimeZone] (device zone, DST-aware);
/// tests use [FixedOffsetTimeZone] or their own rule-based zones.
///
/// Wall-clock values are represented as `DateTime.utc(...)` objects whose
/// fields are the local fields (a "wall" DateTime); [LocalCalendar] converts
/// between the two representations.
library;

const int msPerHour = 3600000;
const int msPerDay = 86400000;

/// Maps a UTC instant to the local UTC offset in effect at that instant.
abstract class LocalTimeZone {
  const LocalTimeZone();

  /// Offset (local − UTC) in milliseconds at the UTC instant [utcMs].
  int offsetMs(int utcMs);
}

/// The device's zone, as used by `DateTime.toLocal()`.
class SystemTimeZone extends LocalTimeZone {
  const SystemTimeZone();

  @override
  int offsetMs(int utcMs) => DateTime.fromMillisecondsSinceEpoch(utcMs).timeZoneOffset.inMilliseconds;
}

/// A zone with a constant offset (no DST).
class FixedOffsetTimeZone extends LocalTimeZone {
  const FixedOffsetTimeZone(this.offset);

  static const utc = FixedOffsetTimeZone(Duration.zero);

  final Duration offset;

  @override
  int offsetMs(int utcMs) => offset.inMilliseconds;
}

/// Calendar arithmetic in a [LocalTimeZone].
class LocalCalendar {
  const LocalCalendar(this.zone);

  final LocalTimeZone zone;

  /// Local wall-clock fields of [utcMs] as a UTC-flagged DateTime.
  DateTime wall(int utcMs) => DateTime.fromMillisecondsSinceEpoch(utcMs + zone.offsetMs(utcMs), isUtc: true);

  /// UTC instant of the local wall time [wall] (fields read as local time).
  ///
  /// Ambiguous times (DST fall-back overlap) resolve to the earlier instant;
  /// non-existent times (spring-forward gap) are shifted forward by the gap
  /// length (local midnight inside a gap → the transition instant). Assumes at most one transition within ±12 h.
  int toUtc(DateTime wall) {
    final w = DateTime.utc(
      wall.year,
      wall.month,
      wall.day,
      wall.hour,
      wall.minute,
      wall.second,
      wall.millisecond,
    ).millisecondsSinceEpoch;
    final before = zone.offsetMs(w - 12 * msPerHour);
    final after = zone.offsetMs(w + 12 * msPerHour);
    final a = w - before, b = w - after;
    final aOk = zone.offsetMs(a) == before, bOk = zone.offsetMs(b) == after;
    if (aOk && bOk) return a < b ? a : b;
    if (aOk) return a;
    if (bOk) return b;
    // Gap: the wall time does not exist; interpret it with the pre-transition
    // offset (shifts forward by the gap length, like java.time). For a wall
    // time at the very start of the gap this is exactly the transition instant.
    return a;
  }

  /// Start (UTC ms) of the local day containing [utcMs].
  int startOfDay(int utcMs) {
    final w = wall(utcMs);
    return toUtc(DateTime.utc(w.year, w.month, w.day));
  }

  /// Day of week (0 = Monday … 6 = Sunday) and hour (0..23) of [utcMs], local.
  ///
  /// Allocation-free hot path used for heatmaps.
  (int, int) weekdayHour(int utcMs) {
    final local = utcMs + zone.offsetMs(utcMs);
    final day = _floorDiv(local, msPerDay);
    final inDay = local - day * msPerDay;
    // 1970-01-01 was a Thursday (index 3).
    return ((day + 3) % 7, inDay ~/ msPerHour);
  }
}

int _floorDiv(int a, int b) {
  final q = a ~/ b;
  return (a % b != 0 && (a < 0) != (b < 0)) ? q - 1 : q;
}

/// Memoizes [inner] per UTC day: when the offset at both ends of a day is the
/// same, the whole day uses it (no real zone has two transitions within 24 h
/// that cancel out); days containing a transition defer to [inner] exactly.
/// Create one per computation, not globally, so a device zone change is
/// picked up by the next computation.
class CachingTimeZone extends LocalTimeZone {
  CachingTimeZone(this.inner);

  final LocalTimeZone inner;
  final Map<int, int?> _days = {};

  /// Wraps [zone] unless caching would not help.
  static LocalTimeZone wrap(LocalTimeZone zone) =>
      zone is FixedOffsetTimeZone || zone is CachingTimeZone ? zone : CachingTimeZone(zone);

  @override
  int offsetMs(int utcMs) {
    final d = _floorDiv(utcMs, msPerDay);
    final cached = _days.putIfAbsent(d, () {
      final a = inner.offsetMs(d * msPerDay), b = inner.offsetMs((d + 1) * msPerDay - 1);
      return a == b ? a : null;
    });
    return cached ?? inner.offsetMs(utcMs);
  }
}
