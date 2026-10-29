import 'time_zone.dart';

/// Period chips of the stats screen (§9.3, screen 17).
enum StatsPeriod {
  week,
  month,
  year,
  allTime;

  /// Chart granularity used when none is requested explicitly.
  ChartGranularity get defaultGranularity =>
      this == week || this == month ? ChartGranularity.day : ChartGranularity.month;
}

/// Size of one chart bar.
enum ChartGranularity { day, month }

/// Half-open UTC interval `[startMs, endMs)`; a `null` bound is unbounded.
class PeriodRange {
  const PeriodRange(this.startMs, this.endMs);

  static const unbounded = PeriodRange(null, null);

  final int? startMs;
  final int? endMs;

  bool contains(int ms) => (startMs == null || ms >= startMs!) && (endMs == null || ms < endMs!);

  @override
  bool operator ==(Object other) => other is PeriodRange && other.startMs == startMs && other.endMs == endMs;

  @override
  int get hashCode => Object.hash(startMs, endMs);

  @override
  String toString() => 'PeriodRange($startMs, $endMs)';
}

/// Calendar range of [period] containing [nowMs] in [zone].
///
/// * week — Monday 00:00 local to next Monday 00:00;
/// * month / year — first day 00:00 local to the next one;
/// * allTime — [PeriodRange.unbounded].
///
/// [shift] moves by whole periods (−1 = previous week/month/year); it is
/// ignored for [StatsPeriod.allTime].
PeriodRange periodRange(
  StatsPeriod period, {
  required int nowMs,
  LocalTimeZone zone = const SystemTimeZone(),
  int shift = 0,
}) {
  final cal = LocalCalendar(zone);
  final w = cal.wall(nowMs);
  switch (period) {
    case StatsPeriod.week:
      final monday = w.day - (w.weekday - DateTime.monday) + 7 * shift;
      return PeriodRange(
        cal.toUtc(DateTime.utc(w.year, w.month, monday)),
        cal.toUtc(DateTime.utc(w.year, w.month, monday + 7)),
      );
    case StatsPeriod.month:
      return PeriodRange(
        cal.toUtc(DateTime.utc(w.year, w.month + shift)),
        cal.toUtc(DateTime.utc(w.year, w.month + shift + 1)),
      );
    case StatsPeriod.year:
      return PeriodRange(cal.toUtc(DateTime.utc(w.year + shift)), cal.toUtc(DateTime.utc(w.year + shift + 1)));
    case StatsPeriod.allTime:
      return PeriodRange.unbounded;
  }
}

/// Bucket boundaries (UTC ms, ascending, length = buckets + 1) covering the
/// local days/months from the one containing [firstMs] through the one
/// containing [lastMs]. Empty when `lastMs < firstMs`.
List<int> bucketBoundaries({
  required int firstMs,
  required int lastMs,
  required ChartGranularity granularity,
  LocalTimeZone zone = const SystemTimeZone(),
}) {
  if (lastMs < firstMs) return const [];
  final cal = LocalCalendar(zone);
  final w = cal.wall(firstMs);
  var y = w.year, m = w.month, d = granularity == ChartGranularity.day ? w.day : 1;
  final out = <int>[cal.toUtc(DateTime.utc(y, m, d))];
  while (out.last <= lastMs) {
    if (granularity == ChartGranularity.day) {
      d++;
    } else {
      m++;
    }
    final next = DateTime.utc(y, m, d);
    y = next.year;
    m = next.month;
    d = next.day;
    out.add(cal.toUtc(next));
  }
  return out;
}

/// Index of the bucket containing [ms] in [bounds] (see [bucketBoundaries]),
/// or −1 when outside.
int bucketIndex(List<int> bounds, int ms) {
  if (bounds.length < 2 || ms < bounds.first || ms >= bounds.last) return -1;
  var lo = 0, hi = bounds.length - 1; // invariant: bounds[lo] <= ms < bounds[hi]
  while (hi - lo > 1) {
    final mid = (lo + hi) >> 1;
    if (bounds[mid] <= ms) {
      lo = mid;
    } else {
      hi = mid;
    }
  }
  return lo;
}
