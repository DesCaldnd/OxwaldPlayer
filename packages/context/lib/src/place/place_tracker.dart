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
  final h =
      math.pow(math.sin(dLat / 2), 2) + math.cos(rad(a.lat)) * math.cos(rad(b.lat)) * math.pow(math.sin(dLon / 2), 2);
  return 2 * _earthRadiusM * math.asin(math.min(1, math.sqrt(h)));
}

/// One location fix from the platform. Lives in memory only — never persisted.
class LocationSample {
  const LocationSample(this.point, this.time, {this.accuracyMeters, this.countryIso});
  final GeoPoint point;

  /// Local time of the fix.
  final DateTime time;

  /// Horizontal accuracy radius (68 %), if the platform reports one.
  final double? accuracyMeters;

  /// ISO 3166-1 alpha-2 country at the time of the fix (e.g. from `CountryPort`), lower/upper case accepted.
  final String? countryIso;
}

/// Motion hint from the platform's activity recognition.
enum ActivityKind { still, onFoot, onBicycle, inVehicle, unknown }

/// Optional activity-recognition port (Android: ActivityRecognition / Transition API). Synchronous: the platform
/// pushes updates and the adapter keeps the latest value.
abstract interface class ActivityPort {
  ActivityKind current();
}

/// Optional country port. On Android `TelephonyManager.getNetworkCountryIso()` works offline; a Geocoder lookup is an
/// alternative. Returns an ISO 3166-1 alpha-2 code or null when unknown.
abstract interface class CountryPort {
  Future<String?> countryIso();
}

/// A place cluster: centroid plus aggregate presence counters.
class PlaceCluster {
  PlaceCluster({
    required this.id,
    required this.centroid,
    this.samples = 0,
    this.nightSamples = 0,
    this.workSamples = 0,
  });

  final int id;
  GeoPoint centroid;
  int samples;

  /// Samples at night (00:00–05:59).
  int nightSamples;

  /// Samples on working days 10:00–16:59.
  int workSamples;

  /// Country codes observed here (memory only; only the derived home country is persisted).
  final Map<String, int> countries = {};
}

/// What is persisted per place — and nothing else.
///
/// Privacy: raw coordinates, timestamps, speeds and sample history are never stored. A record holds the cluster
/// centroid rounded to [PlaceTracker.persistPrecisionDeg] (default 0.001° ≈ 110 m — the same order as the 200 m
/// clustering radius; 0.01° ≈ 1.1 km would merge/miss places after reload), the derived label and three aggregate
/// counters needed to recompute labels.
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

/// The whole persisted place state: rounded clusters plus the home country code.
class StoredPlaces {
  const StoredPlaces({this.places = const [], this.homeCountry});

  factory StoredPlaces.fromJson(Map<String, Object?> j) => StoredPlaces(
    places: [
      for (final p in (j['places'] as List<Object?>? ?? const [])) StoredPlace.fromJson(p! as Map<String, Object?>),
    ],
    homeCountry: j['homeCountry'] as String?,
  );

  final List<StoredPlace> places;
  final String? homeCountry;

  Map<String, Object?> toJson() => {
    'places': [for (final p in places) p.toJson()],
    'homeCountry': homeCountry,
  };
}

/// Persistence for [StoredPlaces] (e.g. a small JSON file or a drift table in the app).
abstract interface class PlaceStorePort {
  Future<StoredPlaces> load();

  /// Replaces the stored state.
  Future<void> save(StoredPlaces state);
}

/// On-device place detection (§8.4): incremental clustering of stationary samples plus motion detection.
///
/// Clustering: a stationary sample within [radiusMeters] (200 m) of a centroid joins the nearest cluster (running
/// mean, weight capped so the centroid can drift); otherwise it starts a new one. Samples taken while moving are not
/// clustered.
///
/// Labels, evaluated in this order:
/// 1. **onTheRoad** — while moving: the trailing run of "fast" segments (speed > [movingSpeedKmh] = 15 km/h, distance
///    above the GPS jitter = max(50 m, accuracy₁ + accuracy₂), gap ≤ [maxSegmentGap]) has ≥ 2 segments or spans
///    ≥ [minMovingDuration] (2 min); or activity recognition says in vehicle / on bicycle; or the audio output is the
///    car (unless activity says still). The road wins everywhere, also abroad — "abroad" describes a stay, the road a
///    state; once a slow segment arrives the place is re-evaluated.
/// 2. **home** — the cluster with the most night samples (00–06), at least [minLabelSamples];
/// 3. **work** — among the rest, the cluster with the most samples on working days 10–17, at least [minLabelSamples];
/// 4. **abroad** — the sample's country differs from the home country (the country most observed at home);
/// 5. **otherCity** — more than [otherCityMeters] (50 km) from home, or (no home yet) more than 50 km from every known
///    cluster;
/// 6. **other** otherwise. A disabled tracker yields [Place.unknown].
class PlaceTracker {
  PlaceTracker({
    this.store,
    this.enabled = true,
    this.radiusMeters = 200,
    this.otherCityMeters = 50000,
    this.maxClusters = 64,
    this.minLabelSamples = 3,
    this.persistPrecisionDeg = 0.001,
    this.maxAccuracyMeters = 1000,
    this.movingSpeedKmh = 15,
    this.minMovingDuration = const Duration(minutes: 2),
    this.maxSegmentGap = const Duration(minutes: 10),
    this.freshness = const Duration(minutes: 30),
    bool Function(DateTime date)? isWorkingDay,
  }) : isWorkingDay = isWorkingDay ?? _monToFri;

  static bool _monToFri(DateTime d) => d.weekday <= DateTime.friday;

  final PlaceStorePort? store;
  bool enabled;
  final double radiusMeters;
  final double otherCityMeters;
  final int maxClusters;
  final int minLabelSamples;
  final double persistPrecisionDeg;

  /// Fixes less accurate than this are classified but neither clustered nor used for speed.
  final double maxAccuracyMeters;
  final double movingSpeedKmh;
  final Duration minMovingDuration;
  final Duration maxSegmentGap;

  /// How long the last classification stays valid for [current].
  final Duration freshness;
  final bool Function(DateTime date) isWorkingDay;

  final List<PlaceCluster> _clusters = [];
  final List<LocationSample> _recent = [];
  int _nextId = 1;
  bool _dirty = false;
  String? _storedHomeCountry;
  Place _lastStationary = Place.unknown;
  bool _lastMoving = false;
  DateTime? _lastTime;
  GeoPoint? _lastPoint;

  List<PlaceCluster> get clusters => List.unmodifiable(_clusters);

  /// True when the state changed since the last [load]/[persist].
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

  /// Upper-case ISO code most observed at the home cluster (falls back to the persisted value).
  String? get homeCountry {
    final h = home;
    if (h != null && h.countries.isNotEmpty) {
      return h.countries.entries.reduce((a, b) => b.value > a.value ? b : a).key;
    }
    return _storedHomeCountry;
  }

  /// Label of a cluster under the current statistics (home / work / other).
  Place labelOf(PlaceCluster c) {
    if (identical(c, home)) return Place.home;
    if (identical(c, work)) return Place.work;
    return Place.other;
  }

  /// Loads persisted state (replacing in-memory clusters). Never throws.
  Future<void> load() async {
    final s = store;
    if (s == null) return;
    try {
      final stored = await s.load();
      _clusters
        ..clear()
        ..addAll([
          for (final p in stored.places)
            PlaceCluster(
              id: p.id,
              centroid: GeoPoint(p.lat, p.lon),
              samples: p.samples,
              nightSamples: p.nightSamples,
              workSamples: p.workSamples,
            ),
        ]);
      _storedHomeCountry = stored.homeCountry?.toUpperCase();
      _nextId = _clusters.fold(0, (m, c) => math.max(m, c.id)) + 1;
      _dirty = false;
    } catch (_) {
      // Keep whatever is in memory.
    }
  }

  /// Exactly what [persist] writes: rounded centroids, labels, counters and the home country.
  StoredPlaces toStored() => StoredPlaces(
    places: [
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
    ],
    homeCountry: homeCountry,
  );

  double _round(double v) {
    final steps = (v / persistPrecisionDeg).round();
    // Through a fixed decimal count to avoid binary noise such as 55.75500000000001.
    final decimals = math.max(0, -(math.log(persistPrecisionDeg) / math.ln10).floor());
    return double.parse((steps * persistPrecisionDeg).toStringAsFixed(decimals));
  }

  /// Saves the state to [store]. Never throws; returns false on failure or without a store.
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

  /// Deletes every learned place and the home country (memory and store).
  Future<void> forgetAll() async {
    _clusters.clear();
    _recent.clear();
    _nextId = 1;
    _storedHomeCountry = null;
    _lastStationary = Place.unknown;
    _lastMoving = false;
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

  /// Stationary classification of a point against the learned clusters, without learning from it.
  Place classify(GeoPoint p, {String? countryIso}) {
    if (!enabled) return Place.unknown;
    final n = _nearest(p);
    return _classify(p, n != null && n.distance <= radiusMeters ? n.cluster : null, n?.distance, countryIso);
  }

  Place _classify(GeoPoint p, PlaceCluster? matched, double? nearestOther, String? country) {
    if (matched != null) {
      final label = labelOf(matched);
      if (label != Place.other) return label;
    }
    final hc = homeCountry;
    if (country != null && hc != null && country.toUpperCase() != hc) return Place.abroad;
    final h = home;
    if (h != null) return haversineMeters(p, h.centroid) > otherCityMeters ? Place.otherCity : Place.other;
    // nearestOther is measured to clusters known before this point, so a matched cluster never qualifies.
    if (nearestOther != null && nearestOther > otherCityMeters) return Place.otherCity;
    return Place.other;
  }

  bool _usable(LocationSample s) => (s.accuracyMeters ?? 0) <= maxAccuracyMeters;

  /// Speed-based motion over the buffered recent samples (see class doc).
  bool _movingBySpeed() {
    var segments = 0;
    var duration = Duration.zero;
    for (var i = _recent.length - 1; i > 0; i--) {
      final a = _recent[i - 1];
      final b = _recent[i];
      final dt = b.time.difference(a.time);
      if (dt <= Duration.zero || dt > maxSegmentGap) break;
      final d = haversineMeters(a.point, b.point);
      final jitter = math.max(50.0, (a.accuracyMeters ?? 0) + (b.accuracyMeters ?? 0));
      final kmh = d / dt.inMilliseconds * 3600;
      if (d <= jitter || kmh <= movingSpeedKmh) break;
      segments++;
      duration += dt;
    }
    return segments >= 2 || (segments >= 1 && duration >= minMovingDuration);
  }

  /// Learns from a sample and returns its place (speed-based motion only; hints are applied by [current]).
  /// Disabled tracker → [Place.unknown], nothing is learned.
  Place addSample(LocationSample s) {
    if (!enabled) return Place.unknown;
    final p = s.point;
    final country = s.countryIso?.toUpperCase();
    if (_usable(s)) {
      _recent.add(s);
      _recent.removeWhere((r) => s.time.difference(r.time) > maxSegmentGap * 2);
      if (_recent.length > 16) _recent.removeAt(0);
    }
    final moving = _usable(s) && _movingBySpeed();
    final nearest = _nearest(p);
    var matched = nearest != null && nearest.distance <= radiusMeters ? nearest.cluster : null;
    if (!moving && _usable(s)) {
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
      if (country != null) matched.countries[country] = (matched.countries[country] ?? 0) + 1;
      _dirty = true;
    }
    _lastStationary = _classify(p, matched, nearest?.distance, country);
    _lastMoving = moving;
    _lastTime = s.time;
    _lastPoint = p;
    return moving ? Place.onTheRoad : _lastStationary;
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

  /// Current place at [now], combining the last sample (valid for [freshness]) with optional motion hints.
  ///
  /// [activity] in vehicle / on bicycle, or [output] == [AudioOutput.car] (unless [activity] is still), means
  /// [Place.onTheRoad] even without a fresh fix; a fresh speed-based "moving" also gives onTheRoad unless [activity]
  /// is still. Otherwise the stationary label of the last fresh sample, or [Place.unknown].
  Place current(DateTime now, {ActivityKind activity = ActivityKind.unknown, AudioOutput? output}) {
    if (!enabled) return Place.unknown;
    final t = _lastTime;
    final fresh = t != null && now.difference(t) <= freshness;
    final still = activity == ActivityKind.still;
    if (activity == ActivityKind.inVehicle || activity == ActivityKind.onBicycle) return Place.onTheRoad;
    if (output == AudioOutput.car && !still) return Place.onTheRoad;
    if (!fresh) return Place.unknown;
    if (_lastMoving && !still) return Place.onTheRoad;
    return _lastStationary;
  }
}
