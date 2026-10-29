import 'dart:async';

import 'package:oxwald_context/oxwald_context.dart';
import 'package:oxwald_core/oxwald_core.dart';
import 'package:test/test.dart';

const okBody = '''
{"latitude":55.75,"longitude":37.625,"generationtime_ms":0.05,"utc_offset_seconds":0,"timezone":"GMT",
 "current_units":{"time":"iso8601","interval":"seconds","temperature_2m":"°C","weather_code":"wmo code","is_day":"","cloud_cover":"%"},
 "current":{"time":"2026-10-29T10:00","interval":900,"temperature_2m":-3.4,"weather_code":71,"is_day":1,"cloud_cover":100}}
''';

class FakeHttp implements HttpGetPort {
  FakeHttp(this.handler);
  Future<String> Function(Uri) handler;
  final List<Uri> calls = [];
  @override
  Future<String> get(Uri uri) {
    calls.add(uri);
    return handler(uri);
  }
}

void main() {
  test('WMO mapping', () {
    final expected = <int, Weather>{
      0: Weather.clear,
      1: Weather.clear,
      2: Weather.cloudy,
      3: Weather.overcast,
      45: Weather.fog,
      48: Weather.fog,
      51: Weather.rain,
      57: Weather.rain,
      61: Weather.rain,
      67: Weather.rain,
      71: Weather.snow,
      77: Weather.snow,
      80: Weather.rain,
      82: Weather.rain,
      85: Weather.snow,
      86: Weather.snow,
      95: Weather.rain,
      99: Weather.rain,
      4: Weather.unknown,
      58: Weather.unknown,
      100: Weather.unknown,
    };
    expected.forEach((code, w) => expect(weatherFromWmo(code), w, reason: '$code'));
    expect(weatherFromCloudCover(10), Weather.clear);
    expect(weatherFromCloudCover(50), Weather.cloudy);
    expect(weatherFromCloudCover(70), Weather.overcast);
  });

  test('temperature buckets (lower bound inclusive)', () {
    expect(temperatureBucketOf(-25), 0);
    expect(temperatureBucketOf(-10.01), 0);
    expect(temperatureBucketOf(-10), 1);
    expect(temperatureBucketOf(-0.1), 1);
    expect(temperatureBucketOf(0), 2);
    expect(temperatureBucketOf(9.9), 2);
    expect(temperatureBucketOf(10), 3);
    expect(temperatureBucketOf(19.99), 3);
    expect(temperatureBucketOf(20), 4);
    expect(temperatureBucketOf(35), 4);
  });

  test('URL with coordinates rounded to 0.1°', () {
    expect(
      OpenMeteoWeatherService.buildUri(55.7558, 37.6173).toString(),
      'https://api.open-meteo.com/v1/forecast?latitude=55.8&longitude=37.6'
      '&current=temperature_2m,weather_code,is_day,cloud_cover',
    );
    expect(OpenMeteoWeatherService.buildUri(-33.86, -151.21).queryParameters['longitude'], '-151.2');
    expect(OpenMeteoWeatherService.cacheKey(55.76, 37.64), '55.8,37.6');
    expect(roundCoord(0.04), 0);
  });

  group('parse', () {
    test('full response', () {
      final r = OpenMeteoWeatherService.parse(okBody);
      expect(r, const WeatherReading(weather: Weather.snow, temperatureBucket: 1, isDark: false, temperatureC: -3.4));
      expect(r.hashCode, isNot(WeatherReading.unknown.hashCode));
      expect(r.toString(), contains('snow'));
      expect(r.isUnknown, isFalse);
    });
    test('night, missing code → cloud cover, bool is_day', () {
      final r = OpenMeteoWeatherService.parse('{"current":{"temperature_2m":21,"is_day":0,"cloud_cover":5}}');
      expect(r.weather, Weather.clear);
      expect(r.isDark, isTrue);
      expect(r.temperatureBucket, 4);
      final b = OpenMeteoWeatherService.parse('{"current":{"is_day":true}}');
      expect(b.weather, Weather.unknown);
      expect(b.isDark, isFalse);
      expect(b.temperatureBucket, isNull);
    });
    test('errors', () {
      expect(() => OpenMeteoWeatherService.parse('<html>'), throwsFormatException);
      expect(() => OpenMeteoWeatherService.parse('[1]'), throwsFormatException);
      expect(
        () => OpenMeteoWeatherService.parse('{"error":true,"reason":"Latitude must be in range"}'),
        throwsFormatException,
      );
      expect(() => OpenMeteoWeatherService.parse('{"hourly":{}}'), throwsFormatException);
      expect(() => OpenMeteoWeatherService.parse('{"current":{"time":"x"}}'), throwsFormatException);
    });
  });

  group('service', () {
    late FakeClock clock;
    late FakeHttp http;
    late OpenMeteoWeatherService s;
    setUp(() {
      clock = FakeClock(DateTime(2026, 10, 29, 10));
      http = FakeHttp((u) async => okBody);
      s = OpenMeteoWeatherService(http: http, clock: clock);
    });

    test('caches 1 h per rounded location', () async {
      expect(s.cached(55.75, 37.62), isNull);
      expect(s.needsRefresh(55.75, 37.62), isTrue);
      expect((await s.fetch(55.75, 37.62)).weather, Weather.snow);
      expect((await s.fetch(55.76, 37.63)).weather, Weather.snow); // same 0.1° cell
      expect(http.calls, hasLength(1));
      expect(s.cached(55.76, 37.6)?.weather, Weather.snow);
      clock.advance(const Duration(minutes: 59));
      expect(s.needsRefresh(55.75, 37.62), isFalse);
      clock.advance(const Duration(minutes: 1));
      expect(s.cached(55.75, 37.62), isNull);
      await s.fetch(55.75, 37.62);
      expect(http.calls, hasLength(2));
      await s.fetch(59.93, 30.33); // another cell
      expect(http.calls, hasLength(3));
      s.clearCache();
      expect(s.cached(55.75, 37.62), isNull);
    });

    test('concurrent fetches share one request', () async {
      final c = Completer<String>();
      http.handler = (u) => c.future;
      final a = s.fetch(55.7, 37.6);
      final b = s.fetch(55.7, 37.6);
      c.complete(okBody);
      expect((await a).weather, Weather.snow);
      expect((await b).weather, Weather.snow);
      expect(http.calls, hasLength(1));
    });

    test('errors → unknown, remembered for errorTtl, never throws', () async {
      http.handler = (u) async => throw StateError('offline');
      expect(await s.fetch(55.7, 37.6), WeatherReading.unknown);
      expect(await s.fetch(55.7, 37.6), WeatherReading.unknown);
      expect(http.calls, hasLength(1));
      expect(s.cached(55.7, 37.6), isNull);
      clock.advance(const Duration(minutes: 15));
      http.handler = (u) async => '{"error":true,"reason":"x"}';
      expect(await s.fetch(55.7, 37.6), WeatherReading.unknown);
      expect(http.calls, hasLength(2));
    });

    test('timeout → unknown', () async {
      s = OpenMeteoWeatherService(http: http, clock: clock, timeout: const Duration(milliseconds: 10));
      http.handler = (u) => Completer<String>().future;
      expect(await s.fetch(55.7, 37.6), WeatherReading.unknown);
    });

    test('disabled: no requests', () async {
      s.enabled = false;
      expect(await s.fetch(55.7, 37.6), WeatherReading.unknown);
      expect(s.cached(55.7, 37.6), isNull);
      expect(s.needsRefresh(55.7, 37.6), isFalse);
      expect(http.calls, isEmpty);
    });
  });
}
