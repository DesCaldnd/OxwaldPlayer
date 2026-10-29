import 'dart:async';

import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:oxwald_app/bootstrap/context_wiring.dart';
import 'package:oxwald_app/features/onboarding/onboarding_ports.dart';
import 'package:oxwald_context/oxwald_context.dart';
import 'package:oxwald_core/oxwald_core.dart';
import 'package:oxwald_data/oxwald_data.dart';
import 'package:oxwald_infra/oxwald_infra.dart';
import 'package:oxwald_platform/oxwald_platform.dart';

class _Output implements OutputDevicePlatform {
  final ctl = StreamController<OutputDevice>.broadcast();

  @override
  Stream<OutputDevice> get devices => ctl.stream;
}

class _Http implements HttpGetPort {
  final urls = <Uri>[];

  @override
  Future<String> get(Uri uri) async {
    urls.add(uri);
    return '{"current":{"temperature_2m":5.0,"weather_code":61,"is_day":1,"cloud_cover":90}}';
  }
}

class _Loc implements LocationPlatform {
  PermissionState state = PermissionState.granted;
  PermissionState onRequest = PermissionState.granted;
  int requests = 0;
  int listeners = 0;
  LocationFix? cached;
  String? country = 'RU';
  bool failCalls = false;
  final playing = <bool>[];
  final cars = <bool>[];
  final ctl = StreamController<LocationFix>.broadcast();
  late final Stream<LocationFix> _stream = ctl.stream
      .transform(
        StreamTransformer.fromBind((s) {
          listeners++;
          return s;
        }),
      )
      .asBroadcastStream(onCancel: (_) => listeners--);

  @override
  Future<PermissionState> permission() async => state;

  @override
  Future<PermissionState> requestPermission() async {
    requests++;
    return state = onRequest;
  }

  @override
  Future<LocationFix?> lastKnown() async => cached;

  @override
  Stream<LocationFix> get fixes => _stream;

  @override
  Future<void> setPlaying(bool p, {bool car = false}) async {
    if (failCalls) throw StateError('x');
    playing.add(p);
    cars.add(car);
  }

  @override
  Future<String?> countryIso() async {
    if (failCalls) throw StateError('x');
    return country;
  }
}

const _lat = 55.75581;
const _lon = 37.61764;

int _ms(int day, int hour, [int minute = 0]) => DateTime(2026, 3, day, hour, minute).millisecondsSinceEpoch;

LocationFix _fix(int ms, {double lat = _lat, double lon = _lon}) =>
    LocationFix(lat: lat, lon: lon, timeMs: ms, accuracyMeters: 500);

void main() {
  late OxwaldDatabase db;
  late AppSettings settings;
  late FakeClock clock;
  late _Loc loc;
  late _Http http;
  late ContextWiring w;

  setUp(() {
    clock = FakeClock(DateTime(2026, 3, 2, 12, 5));
    db = OxwaldDatabase(NativeDatabase.memory(), clock: clock);
    settings = AppSettings(db);
    loc = _Loc();
    http = _Http();
  });
  tearDown(() async {
    await w.dispose();
    await settings.dispose();
    await db.close();
  });

  late _Output output;

  ContextWiring make() => w = ContextWiring(
    settings: settings,
    output: output = _Output(),
    http: http,
    clock: clock,
    locationPlatform: loc,
  );

  Future<void> settle() async {
    await pumpEventQueue();
    await w.settled();
    await pumpEventQueue();
  }

  Future<void> feed(LocationFix f) async {
    loc.ctl.add(f);
    await settle();
  }

  Future<void> learnHome() async {
    for (var i = 0; i < 4; i++) {
      await feed(_fix(_ms(2, 1, i * 10)));
    }
  }

  test('fixes become place changes: home at night spots, then recognized by day', () async {
    make();
    await settle();
    expect(w.locationActive, isTrue);
    expect(w.places!.enabled, isTrue);
    expect(loc.listeners, 1);
    await learnHome();
    clock.set(DateTime(2026, 3, 2, 12, 0));
    await feed(_fix(_ms(2, 12)));
    expect((await w.snapshot())!.place, Place.home);
    // Hours later with no new fix, the place is stale.
    clock.set(DateTime(2026, 3, 2, 20, 0));
    expect((await w.snapshot())!.place, Place.unknown);
    // A fix far away, same country: another city.
    clock.set(DateTime(2026, 3, 3, 12, 0));
    await feed(_fix(_ms(3, 12), lat: 59.93, lon: 30.31));
    expect((await w.snapshot())!.place, Place.otherCity);
    // Another country: abroad.
    loc.country = 'DE';
    await feed(_fix(_ms(3, 12, 20), lat: 52.52, lon: 13.4));
    clock.set(DateTime(2026, 3, 3, 12, 21));
    expect((await w.snapshot())!.place, Place.abroad);
  });

  test('speeding fixes while playing give onTheRoad; playing state reaches the platform', () async {
    make();
    final playing = StreamController<bool>();
    w.bindPlaying(playing.stream);
    playing.add(true);
    await settle();
    expect(loc.playing, [true]);
    loc.failCalls = true;
    playing.add(false); // The failing platform call is swallowed.
    await settle();
    loc.failCalls = false;
    for (var i = 0; i < 4; i++) {
      await feed(_fix(_ms(2, 12, i), lat: _lat + i * 0.02));
    }
    clock.set(DateTime(2026, 3, 2, 12, 4));
    expect((await w.snapshot())!.place, Place.onTheRoad);
    await playing.close();
  });

  test('car audio is passed to the platform as a road hint, only while location is active', () async {
    const car = OutputDevice(kind: AudioOutput.car, id: 'c', name: 'Car');
    const speaker = OutputDevice(kind: AudioOutput.speaker, id: 's', name: 'Speaker');
    await settings.set(AppSettings.locationEnabled, false);
    make();
    await settle();
    output.ctl.add(car); // Location not active: nothing is sent.
    await settle();
    expect(loc.cars, isEmpty);
    expect(w.route.isCar, isTrue);
    final playing = StreamController<bool>();
    w.bindPlaying(playing.stream);
    await settings.set(AppSettings.locationEnabled, true);
    await settle();
    expect((loc.playing.last, loc.cars.last), (false, true));
    playing.add(true);
    await settle();
    expect((loc.playing.last, loc.cars.last), (true, true));
    output.ctl.add(car); // Same kind again: no extra call.
    await settle();
    final n = loc.cars.length;
    output.ctl.add(speaker);
    await settle();
    expect(loc.cars.length, n + 1);
    expect((loc.playing.last, loc.cars.last), (true, false));
    await playing.close();
  });

  test('weather is fetched only with location and weather on, with rounded coordinates', () async {
    make();
    await settle();
    expect(w.weather.enabled, isTrue);
    await feed(_fix(_ms(2, 12)));
    expect(http.urls, isNotEmpty);
    final q = http.urls.last.queryParameters;
    expect((q['latitude'], q['longitude']), ('55.8', '37.6'));
    expect(http.urls.last.toString(), isNot(contains('55.755')));
    expect((await w.snapshot())!.weather, Weather.rain);

    final before = http.urls.length;
    await settings.set(AppSettings.weatherEnabled, false);
    await settle();
    expect(w.weather.enabled, isFalse);
    await feed(_fix(_ms(2, 13), lat: 59.9, lon: 30.3));
    expect(http.urls.length, before);
    expect((await w.snapshot())!.weather, Weather.unknown);

    await settings.set(AppSettings.weatherEnabled, true);
    await settings.set(AppSettings.locationEnabled, false);
    await settle();
    expect(w.weather.enabled, isFalse);
  });

  test('no raw coordinates or timestamps are stored: only rounded centroids', () async {
    make();
    await settle();
    await learnHome();
    final all = await db.settingsDao.all();
    final stored = all[SettingsPlaceStore.setting.key]!;
    expect(stored, contains('55.756'));
    expect(stored, contains('37.618'));
    for (final v in all.values) {
      expect(v, isNot(contains('55.7558')));
      expect(v, isNot(contains('37.6176')));
      expect(v, isNot(contains('${_ms(2, 1)}')));
    }
    // And it comes back after a restart.
    final restored = ContextWiring(
      settings: settings,
      output: _Output(),
      http: http,
      clock: clock,
      locationPlatform: _Loc(),
    );
    await restored.settled();
    await pumpEventQueue();
    expect(restored.places!.clusters.single.nightSamples, 4);
    await restored.dispose();
  });

  test(
    'turning the setting off stops location, tracker and weather; turning it on again asks nothing when granted',
    () async {
      make();
      await settle();
      await learnHome();
      await settings.set(AppSettings.locationEnabled, false);
      await settle();
      expect((w.locationActive, w.places!.enabled, loc.listeners), (false, false, 0));
      clock.set(DateTime(2026, 3, 2, 12, 0));
      expect((await w.snapshot())!.place, Place.unknown);
      loc.cached = _fix(_ms(2, 12));
      await w.service.refresh();
      expect(w.places!.lastPoint, isNull);

      await settings.set(AppSettings.locationEnabled, true);
      await settle();
      expect(w.locationActive, isTrue);
      expect(loc.requests, 0);
    },
  );

  test('permission is not asked at start; toggled on by the user it is; a denial leaves everything off', () async {
    loc.state = PermissionState.denied;
    loc.onRequest = PermissionState.denied;
    make();
    await settle();
    expect((w.locationActive, loc.requests, loc.listeners), (false, 0, 0));
    await settings.set(AppSettings.locationEnabled, false);
    await settle();
    await settings.set(AppSettings.locationEnabled, true);
    await settle();
    expect((w.locationActive, loc.requests, loc.listeners), (false, 1, 0));
    expect(w.weather.enabled, isFalse);

    loc.onRequest = PermissionState.granted;
    await settings.set(AppSettings.locationEnabled, false);
    await settle();
    await settings.set(AppSettings.locationEnabled, true);
    await settle();
    expect((w.locationActive, loc.requests, loc.listeners), (true, 2, 1));
  });

  test('a permanently denied permission is not asked again', () async {
    loc.state = PermissionState.permanentlyDenied;
    loc.onRequest = PermissionState.permanentlyDenied;
    make();
    await settle();
    await settings.set(AppSettings.locationEnabled, false);
    await settle();
    await settings.set(AppSettings.locationEnabled, true);
    await settle();
    expect(loc.requests, 1); // The channel decides; nothing breaks when it stays denied.
    expect(w.locationActive, isFalse);
  });

  test('finishing onboarding asks once with the toggle on; not at plain start', () async {
    loc.state = PermissionState.denied;
    make();
    await settle();
    expect(loc.requests, 0);
    await settings.set(onboardingDoneSetting, true);
    await settle();
    expect((loc.requests, w.locationActive), (1, true));
    // Already active: finishing again asks nothing.
    await settings.set(onboardingDoneSetting, false);
    await settle();
    await settings.set(onboardingDoneSetting, true);
    await settle();
    expect(loc.requests, 1);
  });

  test('onboarding finished with the toggle off, or at start, asks nothing', () async {
    await settings.set(onboardingDoneSetting, true);
    await settings.set(AppSettings.locationEnabled, false);
    loc.state = PermissionState.denied;
    make();
    await settle();
    await settings.set(onboardingDoneSetting, false);
    await settle();
    await settings.set(onboardingDoneSetting, true);
    await settle();
    expect(loc.requests, 0);
  });

  test('a permission granted in the system settings is noticed at a later snapshot (at most once a minute)', () async {
    loc.state = PermissionState.denied;
    make();
    await settle();
    loc.state = PermissionState.granted;
    await w.snapshot(); // First check happens here and already sees the grant.
    await settle();
    expect(w.locationActive, isTrue);

    await w.dispose();
    loc = _Loc()..state = PermissionState.denied;
    make();
    await settle();
    await w.snapshot(); // Check at 12:05: still denied.
    await settle();
    loc.state = PermissionState.granted;
    await w.snapshot(); // Same minute: no check.
    await settle();
    expect(w.locationActive, isFalse);
    clock.advance(const Duration(minutes: 2));
    await w.snapshot();
    await settle();
    expect(w.locationActive, isTrue);
    await w.snapshot(); // Active: nothing to recheck.
  });

  test('platform cached fix is used until the stream delivers a newer one; errors are swallowed', () async {
    loc.cached = _fix(_ms(2, 12));
    make();
    await settle();
    expect(w.places!.lastPoint, isNotNull);
    await w.service.refresh();
    loc.ctl.addError(StateError('boom'));
    await settle();
    expect(w.locationActive, isTrue);
  });

  test('country comes from the platform, errors mean unknown', () async {
    final port = PlatformCountryPort(loc);
    expect(await port.countryIso(), 'RU');
    loc.failCalls = true;
    expect(await port.countryIso(), isNull);
    loc.country = null;
    loc.failCalls = false;
    expect(await port.countryIso(), isNull);
  });

  test('without a location platform nothing changes: weather follows the setting', () async {
    w = ContextWiring(settings: settings, output: _Output(), http: http, clock: clock);
    await pumpEventQueue();
    expect((w.places, w.locationActive), (null, false));
    expect(w.weather.enabled, isTrue);
    await w.snapshot();
    expect(http.urls, isEmpty);
  });

  test('SettingsPlaceStore: empty by default, round-trips', () async {
    final store = SettingsPlaceStore(settings);
    expect((await store.load()).places, isEmpty);
    await store.save(
      const StoredPlaces(
        places: [StoredPlace(id: 1, lat: 55.756, lon: 37.618, label: Place.home, samples: 4, nightSamples: 4)],
        homeCountry: 'RU',
      ),
    );
    final back = await store.load();
    expect((back.homeCountry, back.places.single.label), ('RU', Place.home));
    w = ContextWiring(settings: settings, output: _Output(), http: http, clock: clock);
  });
}
