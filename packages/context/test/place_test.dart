import 'dart:convert';
import 'dart:math' as math;

import 'package:oxwald_context/oxwald_context.dart';
import 'package:oxwald_core/oxwald_core.dart';
import 'package:test/test.dart';

const homeP = GeoPoint(55.7512, 37.6184); // Moscow
const workP = GeoPoint(55.7000, 37.5300); // ~7.6 km away
const tver = GeoPoint(56.8587, 35.9176); // ~160 km
const antalya = GeoPoint(36.8969, 30.7133);

/// Point [north]/[east] metres away from [p].
GeoPoint offset(GeoPoint p, {double north = 0, double east = 0}) =>
    GeoPoint(p.lat + north / 111320, p.lon + east / (111320 * math.cos(p.lat * math.pi / 180)));

class MemPlaceStore implements PlaceStorePort {
  StoredPlaces? data;
  String? json;
  bool fail = false;
  @override
  Future<StoredPlaces> load() async {
    if (fail) throw StateError('io');
    return data ?? const StoredPlaces();
  }

  @override
  Future<void> save(StoredPlaces state) async {
    if (fail) throw StateError('io');
    json = jsonEncode(state.toJson());
    data = StoredPlaces.fromJson(jsonDecode(json!) as Map<String, Object?>);
  }
}

/// Learns home (3 nights) and work (3 weekday middays) in Russia. 2026-10-26 is a Monday.
PlaceTracker trained({PlaceStorePort? store}) {
  final t = PlaceTracker(store: store);
  for (var d = 26; d <= 28; d++) {
    t.addSample(LocationSample(homeP, DateTime(2026, 10, d, 2), countryIso: 'ru'));
    t.addSample(LocationSample(offset(workP, north: 30), DateTime(2026, 10, d, 12), countryIso: 'RU'));
  }
  return t;
}

void main() {
  test('haversine', () {
    expect(haversineMeters(homeP, homeP), 0);
    final spb = const GeoPoint(59.9343, 30.3351);
    expect(haversineMeters(homeP, spb) / 1000, closeTo(634, 5));
    expect(haversineMeters(homeP, offset(homeP, east: 1000)), closeTo(1000, 5));
    expect(const GeoPoint(1, 2), const GeoPoint(1, 2));
    expect(const GeoPoint(1, 2).hashCode, const GeoPoint(1, 2).hashCode);
    expect(const GeoPoint(1, 2).toString(), 'GeoPoint(1.0, 2.0)');
  });

  group('clustering and labels', () {
    test('home from nights, work from weekday 10–17', () {
      final t = trained();
      expect(t.clusters, hasLength(2));
      expect(t.home!.nightSamples, 3);
      expect(t.work!.workSamples, 3);
      expect(t.homeCountry, 'RU');
      expect(t.classify(offset(homeP, north: 150)), Place.home);
      expect(t.classify(offset(workP, east: -100)), Place.work);
      expect(t.classify(offset(homeP, north: 3000)), Place.other);
      expect(t.classify(tver), Place.otherCity);
      expect(t.classify(antalya, countryIso: 'TR'), Place.abroad);
      expect(t.classify(offset(homeP, north: 3000), countryIso: 'RU'), Place.other);
    });

    test('samples within 200 m join one cluster; centroid moves towards them', () {
      final t = PlaceTracker();
      t.addSample(LocationSample(homeP, DateTime(2026, 10, 26, 1)));
      t.addSample(LocationSample(offset(homeP, north: 150), DateTime(2026, 10, 26, 3)));
      expect(t.clusters, hasLength(1));
      expect(t.clusters.single.samples, 2);
      expect(haversineMeters(t.clusters.single.centroid, offset(homeP, north: 75)), lessThan(1));
      t.addSample(LocationSample(offset(homeP, north: 600), DateTime(2026, 10, 26, 4)));
      expect(t.clusters, hasLength(2));
    });

    test('weekend middays are not work; minLabelSamples respected', () {
      final t = PlaceTracker();
      for (var d = 24; d <= 25; d++) {
        t.addSample(LocationSample(workP, DateTime(2026, 10, d, 12))); // Sat, Sun
      }
      t.addSample(LocationSample(homeP, DateTime(2026, 10, 26, 2)));
      expect(t.work, isNull);
      expect(t.home, isNull);
      expect(t.classify(workP), Place.other);
    });

    test('custom working-day predicate (production calendar)', () {
      final cal = CalendarProvider();
      final t = PlaceTracker(isWorkingDay: cal.isWorkingDay);
      t.addSample(LocationSample(workP, DateTime(2025, 11, 1, 12))); // working Saturday
      t.addSample(LocationSample(workP, DateTime(2025, 11, 4, 12))); // holiday Tuesday
      expect(t.clusters.single.workSamples, 1);
    });

    test('no home yet: > 50 km from every cluster is otherCity', () {
      final t = PlaceTracker();
      expect(t.addSample(LocationSample(homeP, DateTime(2026, 10, 26, 12))), Place.other);
      expect(t.addSample(LocationSample(tver, DateTime(2026, 10, 27, 12))), Place.otherCity);
      expect(t.classify(offset(homeP, east: 500)), Place.other);
    });

    test('eviction keeps home and work and drops the smallest cluster', () {
      final t = PlaceTracker(maxClusters: 3);
      for (var d = 26; d <= 28; d++) {
        t.addSample(LocationSample(homeP, DateTime(2026, 10, d, 2)));
        t.addSample(LocationSample(workP, DateTime(2026, 10, d, 12)));
      }
      t.addSample(LocationSample(offset(homeP, east: 2000), DateTime(2026, 10, 29, 20)));
      t.addSample(LocationSample(offset(homeP, east: 2000), DateTime(2026, 10, 29, 21)));
      t.addSample(LocationSample(offset(homeP, east: 4000), DateTime(2026, 10, 29, 22)));
      expect(t.clusters, hasLength(3));
      expect(t.home, isNotNull);
      expect(t.work, isNotNull);
      expect(t.clusters.any((c) => c.samples == 1), isTrue, reason: 'newest kept');
    });

    test('inaccurate fixes are classified but not learned', () {
      final t = trained();
      final n = t.clusters.length;
      expect(
        t.addSample(LocationSample(offset(homeP, east: 5000), DateTime(2026, 10, 29, 9), accuracyMeters: 2000)),
        Place.other,
      );
      expect(t.clusters, hasLength(n));
    });
  });

  group('motion', () {
    test('commute home → work: onTheRoad, then work; road samples are not clustered', () {
      final t = trained();
      final day = DateTime(2026, 10, 29);
      expect(t.addSample(LocationSample(homeP, day.add(const Duration(hours: 8)))), Place.home);
      final n = t.clusters.length;
      // ~7.6 km in 20 min ≈ 23 km/h, a fix every 2 minutes.
      Place? last;
      for (var i = 1; i <= 10; i++) {
        final f = i / 10;
        final p = GeoPoint(homeP.lat + (workP.lat - homeP.lat) * f, homeP.lon + (workP.lon - homeP.lon) * f);
        last = t.addSample(LocationSample(p, day.add(Duration(hours: 8, minutes: 2 * i)), accuracyMeters: 15));
        expect(last, Place.onTheRoad, reason: 'fix $i');
        expect(t.current(day.add(Duration(hours: 8, minutes: 2 * i))), Place.onTheRoad);
      }
      expect(t.clusters, hasLength(n));
      // Parked: next fix at the same spot → stationary → work.
      final arrived = day.add(const Duration(hours: 8, minutes: 22));
      expect(t.addSample(LocationSample(workP, arrived, accuracyMeters: 15)), Place.work);
      expect(t.current(arrived), Place.work);
    });

    test('trip to another city: road, then otherCity', () {
      final t = trained();
      final start = DateTime(2026, 10, 31, 9);
      t.addSample(LocationSample(homeP, start, countryIso: 'RU'));
      for (var i = 1; i <= 24; i++) {
        final f = i / 24;
        final p = GeoPoint(homeP.lat + (tver.lat - homeP.lat) * f, homeP.lon + (tver.lon - homeP.lon) * f);
        expect(t.addSample(LocationSample(p, start.add(Duration(minutes: 5 * i)), countryIso: 'RU')), Place.onTheRoad);
      }
      final stay = start.add(const Duration(minutes: 125));
      expect(t.addSample(LocationSample(offset(tver, north: 20), stay, countryIso: 'RU')), Place.otherCity);
      expect(t.current(stay), Place.otherCity);
    });

    test('flight abroad: a fix after a long gap is not motion → abroad; road abroad → onTheRoad', () {
      final t = trained();
      t.addSample(LocationSample(homeP, DateTime(2026, 10, 30, 5), countryIso: 'RU'));
      final landed = DateTime(2026, 10, 30, 11);
      expect(t.addSample(LocationSample(antalya, landed, countryIso: 'tr')), Place.abroad);
      expect(t.current(landed), Place.abroad);
      // Taxi from the airport.
      var p = antalya;
      Place? r;
      for (var i = 1; i <= 3; i++) {
        p = offset(p, east: 1000);
        r = t.addSample(LocationSample(p, landed.add(Duration(minutes: 2 * i)), countryIso: 'TR'));
      }
      expect(r, Place.onTheRoad);
      expect(t.current(landed.add(const Duration(minutes: 6)), activity: ActivityKind.still), Place.abroad);
    });

    test('GPS jitter is not motion', () {
      final t = trained();
      final t0 = DateTime(2026, 10, 29, 20);
      t.addSample(LocationSample(homeP, t0, accuracyMeters: 40));
      // 70 m jumps every 10 s (25 km/h) but within the accuracy of the fixes.
      expect(
        t.addSample(LocationSample(offset(homeP, north: 70), t0.add(const Duration(seconds: 10)), accuracyMeters: 40)),
        Place.home,
      );
      expect(t.addSample(LocationSample(homeP, t0.add(const Duration(seconds: 20)), accuracyMeters: 40)), Place.home);
      // A single short fast segment (< 2 min) is not sustained.
      final u = PlaceTracker();
      u.addSample(LocationSample(homeP, t0));
      expect(u.addSample(LocationSample(offset(homeP, north: 500), t0.add(const Duration(seconds: 30)))), Place.other);
    });

    test('hints: car audio without speed, activity recognition', () {
      final t = trained();
      final now = DateTime(2026, 10, 29, 19);
      t.addSample(LocationSample(homeP, now));
      expect(t.current(now), Place.home);
      expect(t.current(now, output: AudioOutput.car), Place.onTheRoad);
      expect(t.current(now, output: AudioOutput.car, activity: ActivityKind.still), Place.home);
      expect(t.current(now, activity: ActivityKind.inVehicle), Place.onTheRoad);
      expect(t.current(now, activity: ActivityKind.onBicycle), Place.onTheRoad);
      expect(t.current(now, activity: ActivityKind.onFoot), Place.home);
      // Hints work even without a fresh fix.
      final later = now.add(const Duration(hours: 2));
      expect(t.current(later), Place.unknown);
      expect(t.current(later, output: AudioOutput.car), Place.onTheRoad);
    });

    test('freshness and disabled tracker', () {
      final t = trained();
      final now = DateTime(2026, 10, 29, 19);
      t.addSample(LocationSample(homeP, now));
      expect(t.current(now.add(const Duration(minutes: 30))), Place.home);
      expect(t.current(now.add(const Duration(minutes: 31))), Place.unknown);
      expect(t.lastPoint, homeP);
      t.enabled = false;
      expect(t.current(now), Place.unknown);
      expect(t.current(now, output: AudioOutput.car), Place.unknown);
      expect(t.classify(homeP), Place.unknown);
      expect(t.addSample(LocationSample(homeP, now)), Place.unknown);
      expect(t.lastPoint, isNull);
    });
  });

  group('persistence & privacy', () {
    test('only rounded centroids, labels, counters and home country are stored', () async {
      final store = MemPlaceStore();
      final t = trained(store: store);
      expect(t.dirty, isTrue);
      expect(await t.persist(), isTrue);
      expect(t.dirty, isFalse);
      final saved = store.data!;
      expect(saved.homeCountry, 'RU');
      expect(saved.places, hasLength(2));
      for (final p in saved.places) {
        expect((p.lat * 1000).roundToDouble() / 1000, p.lat);
        expect((p.lon * 1000).roundToDouble() / 1000, p.lon);
      }
      final home = saved.places.firstWhere((p) => p.label == Place.home);
      expect(home.lat, 55.751);
      expect(home.lon, 37.618);
      expect(saved.places.firstWhere((p) => p.label == Place.work).workSamples, 3);
      // No raw coordinate digits, timestamps or speeds in the serialised form.
      expect(store.json, isNot(contains('55.7512')));
      expect(store.json, isNot(contains('2026')));
      expect(jsonDecode(store.json!), {
        'places': [
          {'id': 1, 'lat': 55.751, 'lon': 37.618, 'label': 'home', 'n': 3, 'night': 3, 'work': 0},
          {'id': 2, 'lat': 55.7, 'lon': 37.53, 'label': 'work', 'n': 3, 'night': 0, 'work': 3},
        ],
        'homeCountry': 'RU',
      });
    });

    test('load restores labels and home country; new ids continue', () async {
      final store = MemPlaceStore();
      await trained(store: store).persist();
      final t = PlaceTracker(store: store);
      await t.load();
      expect(t.clusters, hasLength(2));
      expect(t.dirty, isFalse);
      expect(t.classify(homeP), Place.home);
      expect(t.classify(workP), Place.work);
      expect(t.homeCountry, 'RU');
      expect(t.classify(antalya, countryIso: 'TR'), Place.abroad);
      t.addSample(LocationSample(tver, DateTime(2026, 11, 1, 12)));
      expect(t.clusters.map((c) => c.id), [1, 2, 3]);
    });

    test('custom precision', () {
      final t = PlaceTracker(persistPrecisionDeg: 0.01)..addSample(LocationSample(homeP, DateTime(2026, 10, 26, 1)));
      expect(t.toStored().places.single.lat, 55.75);
      expect(t.toStored().places.single.lon, 37.62);
    });

    test('forgetAll wipes memory and store', () async {
      final store = MemPlaceStore();
      final t = trained(store: store);
      await t.persist();
      await t.forgetAll();
      expect(t.clusters, isEmpty);
      expect(t.homeCountry, isNull);
      expect(store.data!.places, isEmpty);
      expect(store.data!.homeCountry, isNull);
      expect(t.current(DateTime(2026, 10, 28, 12)), Place.unknown);
    });

    test('store failures never throw; no store → persist false', () async {
      final store = MemPlaceStore()..fail = true;
      final t = trained(store: store);
      await t.load();
      expect(t.clusters, hasLength(2), reason: 'memory kept on load failure');
      expect(await t.persist(), isFalse);
      expect(await PlaceTracker().persist(), isFalse);
      await PlaceTracker().load();
    });

    test('StoredPlaces JSON defaults', () {
      final s = StoredPlaces.fromJson({
        'places': [
          {'id': 4, 'lat': 1, 'lon': 2, 'label': 'bogus'},
        ],
      });
      expect(s.homeCountry, isNull);
      expect(s.places.single.label, Place.other);
      expect(s.places.single.samples, 0);
      expect(StoredPlaces.fromJson(const {}).places, isEmpty);
    });
  });
}
