import 'dart:async';
import 'dart:convert';

import 'package:oxwald_core/oxwald_core.dart';

import '../ports.dart';

/// Weather features of the listening context.
class WeatherReading {
  const WeatherReading({required this.weather, this.temperatureBucket, this.isDark, this.temperatureC});

  static const unknown = WeatherReading(weather: Weather.unknown);

  final Weather weather;

  /// 0..4, see [temperatureBucketOf].
  final int? temperatureBucket;
  final bool? isDark;
  final double? temperatureC;

  bool get isUnknown => weather == Weather.unknown && temperatureBucket == null && isDark == null;

  @override
  bool operator ==(Object other) =>
      other is WeatherReading &&
      other.weather == weather &&
      other.temperatureBucket == temperatureBucket &&
      other.isDark == isDark &&
      other.temperatureC == temperatureC;

  @override
  int get hashCode => Object.hash(weather, temperatureBucket, isDark, temperatureC);

  @override
  String toString() => 'WeatherReading($weather, t=$temperatureC°C/b$temperatureBucket, dark=$isDark)';
}

/// Maps a WMO weather interpretation code (as used by Open-Meteo) to [Weather].
///
/// 0–1 clear · 2 cloudy · 3 overcast · 45/48 fog · drizzle 51–57, rain 61–67, showers 80–82, thunderstorm 95–99 rain
/// · snow 71–77, snow showers 85–86 snow · anything else unknown.
Weather weatherFromWmo(int code) => switch (code) {
  0 || 1 => Weather.clear,
  2 => Weather.cloudy,
  3 => Weather.overcast,
  45 || 48 => Weather.fog,
  >= 51 && <= 57 || >= 61 && <= 67 || >= 80 && <= 82 || >= 95 && <= 99 => Weather.rain,
  >= 71 && <= 77 || 85 || 86 => Weather.snow,
  _ => Weather.unknown,
};

/// Fallback when no weather code is present: cloud cover % → clear (< 20) / cloudy (< 70) / overcast.
Weather weatherFromCloudCover(num cover) => cover < 20
    ? Weather.clear
    : cover < 70
    ? Weather.cloudy
    : Weather.overcast;

/// Temperature buckets: 0: < −10 °C, 1: −10..0, 2: 0..10, 3: 10..20, 4: ≥ 20 (lower bound inclusive).
int temperatureBucketOf(double celsius) => celsius < -10
    ? 0
    : celsius < 0
    ? 1
    : celsius < 10
    ? 2
    : celsius < 20
    ? 3
    : 4;

/// Rounds a coordinate to 0.1° (≈ 11 km) — the only precision that ever leaves the device.
double roundCoord(double v) => (v * 10).round() / 10;

/// Open-Meteo "current weather" client (https://open-meteo.com, no API key) with a per-location cache.
///
/// Coordinates are rounded to 0.1° before the request and used as the cache key. Fresh entries live [ttl] (1 h);
/// failures are remembered for [errorTtl] so a dead network is not hammered. Every public method degrades to
/// [WeatherReading.unknown] instead of throwing. With [enabled] false no request is ever made.
class OpenMeteoWeatherService {
  OpenMeteoWeatherService({
    required this.http,
    required this.clock,
    this.enabled = true,
    this.ttl = const Duration(hours: 1),
    this.errorTtl = const Duration(minutes: 15),
    this.timeout = const Duration(seconds: 10),
  });

  final HttpGetPort http;
  final Clock clock;
  bool enabled;
  final Duration ttl;
  final Duration errorTtl;
  final Duration timeout;

  final Map<String, ({WeatherReading reading, DateTime at, bool ok})> _cache = {};
  final Map<String, Future<WeatherReading>> _inFlight = {};

  static String cacheKey(double lat, double lon) =>
      '${roundCoord(lat).toStringAsFixed(1)},${roundCoord(lon).toStringAsFixed(1)}';

  /// Request URL for current weather at the rounded location.
  static Uri buildUri(double lat, double lon) => Uri.parse(
    'https://api.open-meteo.com/v1/forecast?latitude=${roundCoord(lat).toStringAsFixed(1)}'
    '&longitude=${roundCoord(lon).toStringAsFixed(1)}&current=temperature_2m,weather_code,is_day,cloud_cover',
  );

  /// Parses an Open-Meteo forecast response. Throws [FormatException] when it has no usable `current` block.
  static WeatherReading parse(String body) {
    final Object? root;
    try {
      root = jsonDecode(body);
    } on FormatException catch (e) {
      throw FormatException('open-meteo: invalid JSON: ${e.message}');
    }
    if (root is! Map<String, Object?>) throw const FormatException('open-meteo: root is not an object');
    if (root['error'] == true) throw FormatException('open-meteo: ${root['reason']}');
    final current = root['current'];
    if (current is! Map<String, Object?>) throw const FormatException('open-meteo: no "current" block');
    final code = current['weather_code'];
    final cover = current['cloud_cover'];
    final temp = current['temperature_2m'];
    final isDay = current['is_day'];
    final weather = code is num
        ? weatherFromWmo(code.toInt())
        : cover is num
        ? weatherFromCloudCover(cover)
        : Weather.unknown;
    final t = temp is num ? temp.toDouble() : null;
    final reading = WeatherReading(
      weather: weather,
      temperatureC: t,
      temperatureBucket: t == null ? null : temperatureBucketOf(t),
      isDark: isDay is num ? isDay == 0 : (isDay is bool ? !isDay : null),
    );
    if (reading.isUnknown) throw const FormatException('open-meteo: no usable fields');
    return reading;
  }

  /// Cached reading for the location if still fresh (never triggers a request); null when absent/stale/disabled.
  WeatherReading? cached(double lat, double lon) {
    if (!enabled) return null;
    final e = _cache[cacheKey(lat, lon)];
    if (e == null || !e.ok || clock.now().difference(e.at) >= ttl) return null;
    return e.reading;
  }

  /// Whether [fetch] would hit the network for this location.
  bool needsRefresh(double lat, double lon) {
    if (!enabled) return false;
    final e = _cache[cacheKey(lat, lon)];
    if (e == null) return true;
    return clock.now().difference(e.at) >= (e.ok ? ttl : errorTtl);
  }

  /// Returns the cached reading or fetches a new one. Never throws; errors yield [WeatherReading.unknown].
  Future<WeatherReading> fetch(double lat, double lon) {
    if (!enabled) return Future.value(WeatherReading.unknown);
    final key = cacheKey(lat, lon);
    if (!needsRefresh(lat, lon)) {
      final e = _cache[key]!;
      return Future.value(e.ok ? e.reading : WeatherReading.unknown);
    }
    return _inFlight[key] ??= _load(key, lat, lon).whenComplete(() {
      _inFlight.remove(key); // Block body: returning the removed future would make whenComplete await itself.
    });
  }

  Future<WeatherReading> _load(String key, double lat, double lon) async {
    try {
      final body = await http.get(buildUri(lat, lon)).timeout(timeout);
      final reading = parse(body);
      _cache[key] = (reading: reading, at: clock.now(), ok: true);
      return reading;
    } catch (_) {
      _cache[key] = (reading: WeatherReading.unknown, at: clock.now(), ok: false);
      return WeatherReading.unknown;
    }
  }

  void clearCache() => _cache.clear();
}
