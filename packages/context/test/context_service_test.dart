import 'dart:async';

import 'package:oxwald_context/oxwald_context.dart';
import 'package:oxwald_core/oxwald_core.dart';
import 'package:test/test.dart';

const moscow = GeoPoint(55.7512, 37.6184);
const okBody = '{"current":{"temperature_2m":12.5,"weather_code":61,"is_day":0,"cloud_cover":90}}';

class FakeHttp implements HttpGetPort {
  Future<String> Function(Uri) handler = (u) async => okBody;
  int calls = 0;
  @override
  Future<String> get(Uri uri) {
    calls++;
    return handler(uri);
  }
}

class FakeLocation implements LocationPort {
  FakeLocation(this.next);
  Future<LocationSample?> Function() next;
  int calls = 0;
  @override
  Future<LocationSample?> lastKnown() {
    calls++;
    return next();
  }
}

class FakeCountry implements CountryPort {
  FakeCountry(this.iso);
  final String? iso;
  @override
  Future<String?> countryIso() async => iso;
}

class FakeAudio implements AudioRoutePort {
  FakeAudio(this.route, {this.fail = false});
  AudioRoute? route;
  bool fail;
  @override
  AudioRoute? current() => fail ? throw StateError('plugin') : route;
}

class FakeActivity implements ActivityPort {
  FakeActivity(this.kind, {this.fail = false});
  ActivityKind kind;
  bool fail;
  @override
  ActivityKind current() => fail ? throw StateError('plugin') : kind;
}

void main() {
  late FakeClock clock;
  setUp(() => clock = FakeClock(DateTime(2025, 5, 8, 21, 15)));

  test('time-only snapshot (no optional parts)', () {
    final s = ContextService(clock: clock, calendar: CalendarProvider()).snapshot();
    expect(
      s,
      const ListeningContext(
        dayPart: DayPart.evening,
        hour: 21,
        dayType: DayType.holiday,
        season: Season.spring,
        dayOfYear: 128,
      ),
    );
  });

  test('custom day parts and output mapping; failing ports degrade', () {
    final audio = FakeAudio(const AudioRoute(AudioDeviceKind.wiredHeadset));
    final svc = ContextService(
      clock: clock,
      calendar: CalendarProvider(),
      dayParts: const DayPartBoundaries(nightStart: 21),
      audio: audio,
      places: PlaceTracker(),
      activity: FakeActivity(ActivityKind.inVehicle, fail: true),
    );
    var s = svc.snapshot();
    expect(s.dayPart, DayPart.night);
    expect(s.output, AudioOutput.headphones);
    expect(s.place, Place.unknown);
    audio.fail = true;
    s = svc.snapshot();
    expect(s.output, AudioOutput.unknown);
  });

  test('BT headphones option is passed through', () {
    final svc = ContextService(
      clock: clock,
      calendar: CalendarProvider(),
      audio: FakeAudio(const AudioRoute(AudioDeviceKind.bluetoothA2dp, bluetoothDeviceClass: 0x0418)),
      bluetoothHeadphonesAsHeadphones: true,
    );
    expect(svc.currentOutput(), AudioOutput.headphones);
  });

  test('car audio → onTheRoad via the place tracker; activity still overrides', () {
    final activity = FakeActivity(ActivityKind.unknown);
    final svc = ContextService(
      clock: clock,
      calendar: CalendarProvider(),
      places: PlaceTracker(),
      activity: activity,
      audio: FakeAudio(const AudioRoute(AudioDeviceKind.bluetoothA2dp, bluetoothDeviceClass: 0x0420)),
    );
    expect(svc.snapshot().output, AudioOutput.car);
    expect(svc.snapshot().place, Place.onTheRoad);
    activity.kind = ActivityKind.still;
    expect(svc.snapshot().place, Place.unknown);
  });

  test('weather comes from the cache only; stale cache triggers one background refresh', () async {
    final http = FakeHttp();
    final location = FakeLocation(() async => LocationSample(moscow, clock.now(), accuracyMeters: 10));
    final places = PlaceTracker();
    final svc = ContextService(
      clock: clock,
      calendar: CalendarProvider(),
      weather: OpenMeteoWeatherService(http: http, clock: clock),
      places: places,
      location: location,
      country: FakeCountry('RU'),
    );
    final first = svc.snapshot();
    expect(first.weather, Weather.unknown);
    expect(first.temperatureBucket, isNull);
    await svc.refresh(); // joins the refresh started by snapshot()
    expect(location.calls, 1);
    expect(http.calls, 1);
    final s = svc.snapshot();
    expect(s.weather, Weather.rain);
    expect(s.temperatureBucket, 3);
    expect(s.isDark, isTrue);
    expect(s.place, Place.other);
    expect(svc.lastPoint, moscow);
    expect(places.clusters.single.countries, {'RU': 1});
    await svc.refresh(); // same sample time → not learned twice
    expect(places.clusters.single.samples, 1);
    expect(http.calls, 1);
    clock.advance(const Duration(hours: 1));
    svc.snapshot();
    await svc.refresh();
    expect(http.calls, 2);
  });

  test('snapshotWithin waits at most the budget', () async {
    final never = Completer<LocationSample?>();
    final svc = ContextService(
      clock: clock,
      calendar: CalendarProvider(),
      weather: OpenMeteoWeatherService(http: FakeHttp(), clock: clock),
      location: FakeLocation(() => never.future),
    );
    final sw = Stopwatch()..start();
    final s = await svc.snapshotWithin(const Duration(milliseconds: 20));
    expect(sw.elapsed, lessThan(const Duration(seconds: 2)));
    expect(s.weather, Weather.unknown);
  });

  test('snapshotWithin returns fresh data when the refresh is fast', () async {
    final svc = ContextService(
      clock: clock,
      calendar: CalendarProvider(),
      weather: OpenMeteoWeatherService(http: FakeHttp(), clock: clock),
      location: FakeLocation(() async => LocationSample(moscow, clock.now(), countryIso: 'RU')),
    );
    expect((await svc.snapshotWithin(const Duration(seconds: 2))).weather, Weather.rain);
  });

  test('port errors and timeouts never throw; disabled weather makes no requests', () async {
    final http = FakeHttp();
    final weather = OpenMeteoWeatherService(http: http, clock: clock, enabled: false);
    final svc = ContextService(
      clock: clock,
      calendar: CalendarProvider(),
      weather: weather,
      location: FakeLocation(() async => throw StateError('no permission')),
      portTimeout: const Duration(milliseconds: 10),
    );
    expect(svc.snapshot().weather, Weather.unknown);
    await svc.refresh();
    expect(http.calls, 0);
    final slow = ContextService(
      clock: clock,
      calendar: CalendarProvider(),
      location: FakeLocation(() => Completer<LocationSample?>().future),
      portTimeout: const Duration(milliseconds: 10),
    );
    await slow.refresh();
    expect(slow.lastPoint, isNull);
    // Weather enabled but no location source: nothing to do.
    final noLoc = ContextService(
      clock: clock,
      calendar: CalendarProvider(),
      weather: OpenMeteoWeatherService(http: http, clock: clock),
    );
    expect(noLoc.snapshot().weather, Weather.unknown);
    await noLoc.refresh();
    expect(http.calls, 0);
  });
}
