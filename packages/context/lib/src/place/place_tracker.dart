import 'dart:math' as math;

import 'package:oxwald_core/oxwald_core.dart';

/// WGS-84 point in degrees.
class GeoPoint {
  const GeoPoint(this.lat, this.lon);
  final double lat;
  final double lon;

  @override
  bool operator ==(Object other) => other is GeoPoint && other.lat == lat && other.lon == lon;

  @override
  int get hashCode => Object.hash(lat, lon);

  @override
  String toString() => 'GeoPoint($lat, $lon)';
}

const double _earthRadiusM = 6371008.8;

/// Great-circle distance in metres (haversine formula, mean Earth radius).
double haversineMeters(GeoPoint a, GeoPoint b) {
  double rad(double d) => d * math.pi / 180;
  final dLat = rad(b.lat - a.lat);
  final dLon = rad(b.lon - a.lon);
  final h = math.pow(math.sin(dLat / 2), 2) + math.cos(rad(a.lat)) * math.cos(rad(b.lat)) * math.pow(math.sin(dLon / 2), 2);
  return 2 * _earthRadiusM * math.asin(math.min(1, math.sqrt(h)));
}

/// One location fix from the platform. Lives in memory only — never persisted.
class LocationSample {
  const LocationSample(this.point, this.time, {this.accuracyMeters});
  final GeoPoint point;

  /// Local time of the fix.
  final DateTime time;
  final double? accuracyMeters;
}

/// A place cluster: centroid plus aggregate presence counters.
class PlaceCluster {
  PlaceCluster({required this.id, required this.centroid, this.samples = 0, this.nightSamples = 0, this.workSamples = 0});

  final int id;
  GeoPoint centroid;
  int samples;

  /// Samples at night (00:00–05:59).
  int nightSamples;

  /// Samples on working days 10:00–16:59.
  int workSamples;
}

/// What is persisted per place — and nothing else.
///
/// Privacy: raw coordinates, timestamps and sample history are never stored. A record holds the cluster centroid
/// rounded to [PlaceTracker.persistPrecisionDeg] (default 0.001° ≈ 110 m — the same order as the 200 m clustering
/// radius; 0.01° ≈ 1.1 km would merge/miss places after reload), the derived label and three aggregate counters
/// needed to recompute labels. The store can be wiped with [PlaceTracker.forgetAll].
class StoredPlace {
  const StoredPlace({
    required this.id,
    required this.lat,
    required this.lon,
    required this.label,
    this.samples = 0,
    this.nightSamples = 0,
    this.workSamples = 0,
  });

  factory StoredPlace.fromJson(Map<String, Object?> j) => StoredPlace(
    id: (j['id']! as num).toInt(),
    lat: (j['lat']! as num).toDouble(),
    lon: (j['lon']! as num).toDouble(),
    label: Place.values.asNameMap()[j['label']] ?? Place.other,
    samples: (j['n'] as num? ?? 0).toInt(),
    nightSamples: (j['night'] as num? ?? 0).toInt(),
    workSamples: (j['work'] as num? ?? 0).toInt(),
  );

  final int id;
  final double lat;
  final double lon;
  final Place label;
  final int samples;
  final int nightSamples;
  final int workSamples;

  Map<String, Object?> toJson() => {
    'id': id,
    'lat': lat,
    'lon': lon,
    'label': label.name,
    'n': samples,
    'night': nightSamples,
    'work': workSamples,
  };
}

/// Persistence for [StoredPlace] records (e.g. a small JSON file or a drift table in the app).
abstract interface class PlaceStorePort {
  Future<List<StoredPlace>> load();

  /// Replaces all stored places.
  Future<void> save(List<StoredPlace> places);
}

/// On-device incremental clustering of location samples into places (§8.4).
///
/// * A sample within [radiusMeters] (200 m) of a cluster's centroid joins the nearest one (running mean, weight
///   capped so the centroid can drift); otherwise it starts a new cluster.
/// * **home** — the cluster with the most night samples (00–06), at least [minLabelSamples];
/// * **work** — among the rest, the cluster with the most samples on working days 10–17, at least [minLabelSamples];
/// * **travel** — more than [travelMeters] (50 km) from home, or (no home yet) a point more than 50 km from all known
///   clusters ("new city");
/// * **other** otherwise. Disabled tracker → [Place.unknown].
class PlaceTracker {
  PlaceTracker({
    this.store,
    this.enabled = true,
    this.radiusMeters = 200,
    this.travelMeters = 50000,
    this.maxClusters = 64,
    this.minLabelSamples = 3,
    this.persistPrecisionDeg = 0.001,
    this.maxAccuracyMeters = 1000,
    this.freshness = const Duration(minutes: 30),
    bool Function(DateTime date)? isWorkingDay,
  }) : isWorkingDay = isWorkingDay ?? _monToFri;

  static bool _monToFri(DateTime d) => d.weekday <= DateTime.friday;

  final PlaceStorePort? store;
  bool enabled;
  final double radiusMeters;
  final double travelMeters;
  final int maxClusters;
  final int minLabelSamples;
  final double persistPrecisionDeg;

  /// Fixes less accurate than this are classified but not clustered.
  final double maxAccuracyMeters;

  /// How long the last classification stays valid for [current].
  final Duration freshness;
  final bool Function(DateTime date) isWorkingDay;

  final List<PlaceCluster> _clusters = [];
  int _nextId = 1;
  bool _dirty = false;
  Place _lastPlace = Place.unknown;
  DateTime? _lastTime;
  GeoPoint? _lastPoint;

  List<PlaceCluster> get clusters => List.unmodifiable(_clusters);

  /// True when clusters changed since the last [load]/[persist].
  bool get dirty => _dirty;

  /// Last known position, in memory only (used e.g. for the weather lookup).
  GeoPoint? get lastPoint => enabled ? _lastPoint : null;

  PlaceCluster? get home {
    PlaceCluster? best;
    for (final c in _clusters) {
      if (c.nightSamples < minLabelSamples) continue;
      if (best == null ||
          c.nightSamples > best.nightSamples ||
          (c.nightSamples == best.nightSamples && c.samples > best.samples)) {
        best = c;
      }
    }
    return best;
  }

  PlaceCluster? get work {
    final h = home;
    PlaceCluster? best;
    for (final c in _clusters) {
      if (identical(c, h) || c.workSamples < minLabelSamples) continue;
      if (best == null ||
          c.workSamples > best.workSamples ||
          (c.workSamples == best.workSamples && c.samples > best.samples)) {
        best = c;
      }
    }
    return best;
  }

  /// Label of a cluster under the current statistics.
  Place labelOf(PlaceCluster c) {
    if (identical(c, home)) return Place.home;
    if (identical(c, work)) return Place.work;
    return Place.other;
  }

  /// Loads persisted clusters (replacing in-memory ones). Never throws.
  Future<void> load() async {
    final s = store;
    if (s == null) return;
    try {
      final stored = await s.load();
      _clusters
        ..clear()
        ..addAll([
          for (final p in stored)
            PlaceCluster(
              id: p.id,
              centroid: GeoPoint(p.lat, p.lon),
              samples: p.samples,
              nightSamples: p.nightSamples,
              workSamples: p.workSamples,
            ),
        ]);
      _nextId = _clusters.fold(0, (m, c) => math.max(m, c.id)) + 1;
      _dirty = false;
    } catch (_) {
      // Keep whatever is in memory.
    }
  }

  /// Records with rounded centroids — exactly what [persist] writes.
  List<StoredPlace> toStored() => [
    for (final c in _clusters)
      StoredPlace(
        id: c.id,
        lat: _round(c.centroid.lat),
        lon: _round(c.centroid.lon),
        label: labelOf(c),
        samples: c.samples,
        nightSamples: c.nightSamples,
        workSamples: c.workSamples,
      ),
  ];

  double _round(double v) {
    final steps = (v / persistPrecisionDeg).round();
    // Re-derive through the decimal count to avoid binary noise such as 55.75500000000001.
    final decimals = math.max(0, -(math.log(persistPrecisionDeg) / math.ln10).floor());
    return double.parse((steps * persistPrecisionDeg).toStringAsFixed(decimals));
  }

  /// Saves rounded clusters to [store]. Never throws; returns false on failure or without a store.
  Future<bool> persist() async {
    final s = store;
    if (s == null) return false;
    try {
      await s.save(toStored());
      _dirty = false;
      return true;
    } catch (_) {
      return false;
    }
  }

  /// Deletes every learned place (memory and store).
  Future<void> forgetAll() async {
    _clusters.clear();
    _nextId = 1;
    _lastPlace = Place.unknown;
    _lastTime = null;
    _lastPoint = null;
    _dirty = true;
    await persist();
  }

  ({PlaceCluster cluster, double distance})? _nearest(GeoPoint p) {
    ({PlaceCluster cluster, double distance})? best;
    for (final c in _clusters) {
      final d = haversineMeters(p, c.centroid);
      if (best == null || d < best.distance) best = (cluster: c, distance: d);
    }
    return best;
  }

  /// Classifies a point against the learned clusters without learning from it.
  Place classify(GeoPoint p) {
    if (!enabled) return Place.unknown;
    final n = _nearest(p);
    return _classify(p, n != null && n.distance <= radiusMeters ? n.cluster : null, n?.distance);
  }

  Place _classify(GeoPoint p, PlaceCluster? matched, double? nearestOther) {
    if (matched != null) {
      final label = labelOf(matched);
      if (label != Place.other) return label;
    }
    final h = home;
    if (h != null) return haversineMeters(p, h.centroid) > travelMeters ? Place.travel : Place.other;
    if (matched == null && nearestOther != null && nearestOther > travelMeters) return Place.travel;
    return Place.other;
  }

  /// Learns from a sample and returns its place. Disabled tracker → [Place.unknown] (nothing is learned).
  Place addSample(LocationSample s) {
    if (!enabled) return Place.unknown;
    final p = s.point;
    final nearest = _nearest(p);
    var matched = nearest != null && nearest.distance <= radiusMeters ? nearest.cluster : null;
    if ((s.accuracyMeters ?? 0) <= maxAccuracyMeters) {
      if (matched == null) {
        matched = PlaceCluster(id: _nextId++, centroid: p);
        _clusters.add(matched);
        _evict(keep: matched);
      } else {
        final w = math.min(matched.samples, 50);
        final c = matched.centroid;
        matched.centroid = GeoPoint(c.lat + (p.lat - c.lat) / (w + 1), c.lon + (p.lon - c.lon) / (w + 1));
      }
      matched.samples++;
      final h = s.time.hour;
      if (h < 6) matched.nightSamples++;
      if (h >= 10 && h < 17 && isWorkingDay(s.time)) matched.workSamples++;
      _dirty = true;
    }
    final place = _classify(p, matched, nearest?.distance);
    _lastPlace = place;
    _lastTime = s.time;
    _lastPoint = p;
    return place;
  }

  void _evict({required PlaceCluster keep}) {
    if (_clusters.length <= maxClusters) return;
    final h = home;
    final w = work;
    PlaceCluster? victim;
    for (final c in _clusters) {
      if (identical(c, keep) || identical(c, h) || identical(c, w)) continue;
      if (victim == null || c.samples < victim.samples) victim = c;
    }
    if (victim != null) _clusters.remove(victim);
  }

  /// Place of the last sample if it is at most [freshness] old at [now]; otherwise [Place.unknown].
  Place current(DateTime now) {
    final t = _lastTime;
    if (!enabled || t == null || now.difference(t) > freshness) return Place.unknown;
    return _lastPlace;
  }
}
