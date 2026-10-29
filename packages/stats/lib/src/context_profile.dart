import 'dart:math' as math;

import 'package:oxwald_core/oxwald_core.dart';

/// A categorical listening-context feature of a track profile (§7.5).
///
/// Each feature has a fixed set of bins; unknown/absent values
/// ([Weather.unknown], [Place.unknown], [AudioOutput.unknown], null
/// temperature or light) are *missing* and not counted for that feature.
enum ContextFeature {
  dayPart,
  dayType,
  season,
  weather,
  temperature,
  light,
  place,
  output;

  /// Number of bins.
  int get bins => switch (this) {
    dayPart => DayPart.values.length,
    dayType => DayType.values.length,
    season => Season.values.length,
    weather => Weather.values.length - 1,
    temperature => 5,
    light => 2,
    place => Place.values.length - 1,
    output => AudioOutput.values.length - 1,
  };

  /// Bin of [c] for this feature, or null when the value is missing.
  int? binOf(ListeningContext c) => switch (this) {
    dayPart => c.dayPart.index,
    dayType => c.dayType.index,
    season => c.season.index,
    weather => c.weather == Weather.unknown ? null : c.weather.index,
    temperature => c.temperatureBucket?.clamp(0, 4),
    light => c.isDark == null ? null : (c.isDark! ? 1 : 0),
    place => c.place == Place.unknown ? null : c.place.index,
    output => c.output == AudioOutput.unknown ? null : c.output.index,
  };

  /// Typed value of [bin]: the enum value, the temperature bucket (int), or
  /// `isDark` (bool: false = light, true = dark).
  Object valueOf(int bin) => switch (this) {
    dayPart => DayPart.values[bin],
    dayType => DayType.values[bin],
    season => Season.values[bin],
    weather => Weather.values[bin],
    temperature => bin,
    light => bin == 1,
    place => Place.values[bin],
    output => AudioOutput.values[bin],
  };
}

/// One line of the «Когда вы его слушаете» card: the smallest set of the most
/// frequent bins of [feature] covering the requested share (e.g. «Вечер, ночь —
/// 78%»). Structured; the UI localizes [values].
class ContextHighlight {
  const ContextHighlight({required this.feature, required this.bins, required this.share, required this.peakedness});

  final ContextFeature feature;

  /// Most frequent first.
  final List<int> bins;

  /// Smoothed share of listens in [bins], 0..1.
  final double share;

  /// [ContextProfile.peakedness] of [feature].
  final double peakedness;

  List<Object> get values => [for (final b in bins) feature.valueOf(b)];

  @override
  String toString() => 'ContextHighlight(${feature.name}: $values ${(share * 100).round()}%)';
}

/// Distribution of a track's counted listens over context features (§7.5).
///
/// Counts are doubles so that profiles can be [blend]ed. Histograms are
/// Laplace-smoothed with [alpha] (pseudo-count per bin) so that a track with a
/// handful of listens does not look extremely peaked.
class ContextProfile {
  const ContextProfile(this.counts, {required this.total});

  static const empty = ContextProfile({}, total: 0);

  /// Raw (possibly blended) counts per feature, `bins` long. Absent = no data.
  final Map<ContextFeature, List<double>> counts;

  /// Counted listens that carried a context (weighted average when blended).
  final double total;

  /// Builds a profile from the counted listens in [events] that carry a
  /// context; when [trackId] is given, other tracks are skipped.
  factory ContextProfile.fromEvents(Iterable<PlayEvent> events, {int? trackId}) {
    final b = ContextProfileBuilder();
    for (final e in events) {
      if (trackId == null || e.trackId == trackId) b.add(e);
    }
    return b.build();
  }

  /// Profile of a track without history from its nearest embedding
  /// [neighbours] (§7.5): weighted average of their raw counts, so neighbours
  /// with more listens shape the result more and the blended [total] stays on
  /// the scale of a real track. Non-positive weights are ignored.
  static ContextProfile blend(List<ContextProfile> neighbours, List<double> weights) {
    if (neighbours.length != weights.length) {
      throw ArgumentError('neighbours (${neighbours.length}) and weights (${weights.length}) differ in length');
    }
    var wSum = 0.0, total = 0.0;
    final out = <ContextFeature, List<double>>{};
    for (var i = 0; i < neighbours.length; i++) {
      final w = weights[i];
      if (!(w > 0)) continue;
      final p = neighbours[i];
      wSum += w;
      total += w * p.total;
      p.counts.forEach((f, c) {
        final o = out.putIfAbsent(f, () => List<double>.filled(f.bins, 0));
        for (var b = 0; b < o.length; b++) {
          o[b] += w * c[b];
        }
      });
    }
    if (wSum == 0) return empty;
    for (final o in out.values) {
      for (var b = 0; b < o.length; b++) {
        o[b] /= wSum;
      }
    }
    return ContextProfile(out, total: total / wSum);
  }

  /// Observations of [f] (listens where [f] was known).
  double observed(ContextFeature f) => counts[f]?.fold<double>(0, (a, b) => a + b) ?? 0;

  /// Normalized histogram of [f], smoothed: `(c + α) / (n + kα)`.
  /// Uniform when there is no data (or `α = 0` and no data).
  List<double> distribution(ContextFeature f, {double alpha = 1}) {
    final k = f.bins;
    final c = counts[f];
    final n = observed(f);
    final denom = n + k * alpha;
    if (c == null || denom <= 0) return List<double>.filled(k, 1 / k);
    return [for (final x in c) (x + alpha) / denom];
  }

  /// Smoothed share of [bin] relative to uniform (1 = neutral, > 1 = listened
  /// more often in this context than chance). For ranking.
  double lift(ContextFeature f, int bin, {double alpha = 1}) => distribution(f, alpha: alpha)[bin] * f.bins;

  /// `1 − H(p) / ln k` of the smoothed histogram: 0 = spread evenly over all
  /// bins (or no data), 1 = only one bin.
  double peakedness(ContextFeature f, {double alpha = 1}) {
    final p = distribution(f, alpha: alpha);
    var h = 0.0;
    for (final x in p) {
      if (x > 0) h -= x * math.log(x);
    }
    final v = 1 - h / math.log(p.length);
    return v.clamp(0.0, 1.0);
  }

  /// Mean [peakedness] over the features that have data; 0 without data.
  double overallPeakedness({double alpha = 1}) {
    var sum = 0.0, n = 0;
    for (final f in ContextFeature.values) {
      if (observed(f) <= 0) continue;
      sum += peakedness(f, alpha: alpha);
      n++;
    }
    return n == 0 ? 0 : sum / n;
  }

  /// Most characteristic contexts, most peaked feature first. For each feature
  /// with data and peakedness ≥ [minPeakedness], takes its most frequent bins
  /// until their smoothed share reaches [coverage] (at most [maxBins]).
  /// Ties prefer the lower bin index.
  List<ContextHighlight> topContexts({
    int maxItems = 4,
    int maxBins = 2,
    double coverage = 0.5,
    double minPeakedness = 0,
    double alpha = 1,
  }) {
    final out = <ContextHighlight>[];
    for (final f in ContextFeature.values) {
      if (observed(f) <= 0) continue;
      final pk = peakedness(f, alpha: alpha);
      if (pk < minPeakedness) continue;
      final p = distribution(f, alpha: alpha);
      final order = List<int>.generate(p.length, (i) => i)
        ..sort((a, b) {
          final c = p[b].compareTo(p[a]);
          return c != 0 ? c : a.compareTo(b);
        });
      final bins = <int>[];
      var share = 0.0;
      for (final b in order) {
        if (bins.length >= maxBins || (bins.isNotEmpty && share >= coverage)) break;
        bins.add(b);
        share += p[b];
      }
      out.add(ContextHighlight(feature: f, bins: bins, share: share, peakedness: pk));
    }
    out.sort((a, b) {
      final c = b.peakedness.compareTo(a.peakedness);
      return c != 0 ? c : a.feature.index.compareTo(b.feature.index);
    });
    return out.length > maxItems ? out.sublist(0, maxItems) : out;
  }
}

/// Incremental single-pass builder (see [buildContextProfiles]).
class ContextProfileBuilder {
  final Map<ContextFeature, List<double>> _counts = {};
  int _total = 0;

  /// Adds [e] when it is a counted listen with a context.
  void add(PlayEvent e) {
    final c = e.context;
    if (c == null || !e.counted) return;
    _total++;
    for (final f in ContextFeature.values) {
      final b = f.binOf(c);
      if (b != null) _counts.putIfAbsent(f, () => List<double>.filled(f.bins, 0))[b]++;
    }
  }

  ContextProfile build() => ContextProfile({
    for (final e in _counts.entries) e.key: List<double>.unmodifiable(e.value),
  }, total: _total.toDouble());
}

/// Context profiles of every track with at least one counted, contextual
/// listen, in one pass.
Map<int, ContextProfile> buildContextProfiles(Iterable<PlayEvent> events) {
  final b = <int, ContextProfileBuilder>{};
  for (final e in events) {
    if (e.context != null && e.counted) b.putIfAbsent(e.trackId, ContextProfileBuilder.new).add(e);
  }
  return b.map((k, v) => MapEntry(k, v.build()));
}
