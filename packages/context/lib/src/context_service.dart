import 'dart:async';

import 'package:oxwald_core/oxwald_core.dart';

import 'calendar/calendar_provider.dart';
import 'output.dart';
import 'place/place_tracker.dart';
import 'time_features.dart';
import 'weather/open_meteo.dart';

/// Port: last known device location (Android: FusedLocationProvider `getLastLocation`). Null when unavailable or
/// not permitted.
abstract interface class LocationPort {
  Future<LocationSample?> lastKnown();
}

/// Composes all §8.4 context features into a core [ListeningContext].
///
/// [snapshot] is synchronous and never blocks playback start: time/day/season are computed, the audio route and
/// activity are read from synchronous ports, the place comes from the tracker's last fresh fix and the weather only
/// from the cache. When the weather is stale (or no location is known yet) a background [refresh] is started; its
/// result is used by the next snapshot. Every optional part degrades to `unknown`.
class ContextService {
  ContextService({
    required this.clock,
    required this.calendar,
    this.dayParts = const DayPartBoundaries(),
    this.weather,
    this.places,
    this.location,
    this.country,
    this.activity,
    this.audio,
    this.portTimeout = const Duration(seconds: 5),
    this.bluetoothHeadphonesAsHeadphones = false,
  });

  final Clock clock;
  final CalendarProvider calendar;
  final DayPartBoundaries dayParts;
  final OpenMeteoWeatherService? weather;
  final PlaceTracker? places;
  final LocationPort? location;
  final CountryPort? country;
  final ActivityPort? activity;
  final AudioRoutePort? audio;

  /// Upper bound for each port call inside [refresh].
  final Duration portTimeout;
  final bool bluetoothHeadphonesAsHeadphones;

  GeoPoint? _lastPoint;
  DateTime? _lastSampleTime;
  Future<void>? _refreshing;

  /// Last location seen by [refresh] (memory only).
  GeoPoint? get lastPoint => _lastPoint;

  AudioOutput currentOutput() {
    try {
      return AudioOutputMapper.map(audio?.current(), bluetoothHeadphonesAsHeadphones: bluetoothHeadphonesAsHeadphones);
    } catch (_) {
      return AudioOutput.unknown;
    }
  }

  ActivityKind _activity() {
    try {
      return activity?.current() ?? ActivityKind.unknown;
    } catch (_) {
      return ActivityKind.unknown;
    }
  }

  /// Context at `clock.now()` from cached data only (see class doc).
  ListeningContext snapshot() {
    final now = clock.now();
    final output = currentOutput();
    final place = places?.current(now, activity: _activity(), output: output) ?? Place.unknown;
    final p = _lastPoint ?? places?.lastPoint;
    final w = weather;
    WeatherReading? reading;
    if (w != null && w.enabled) {
      if (p != null) {
        reading = w.cached(p.lat, p.lon);
        if (w.needsRefresh(p.lat, p.lon)) unawaited(refresh());
      } else if (location != null) {
        unawaited(refresh());
      }
    }
    reading ??= WeatherReading.unknown;
    return ListeningContext(
      dayPart: dayParts.of(now.hour),
      hour: now.hour,
      dayType: calendar.dayType(now),
      season: seasonOf(now),
      dayOfYear: dayOfYear(now),
      weather: reading.weather,
      temperatureBucket: reading.temperatureBucket,
      isDark: reading.isDark,
      place: place,
      output: output,
    );
  }

  /// Like [snapshot], but first waits up to [budget] for a [refresh] (location, place, weather).
  Future<ListeningContext> snapshotWithin(Duration budget) async {
    try {
      await refresh().timeout(budget);
    } on TimeoutException {
      // Use what we have; the refresh keeps running in the background.
    }
    return snapshot();
  }

  /// Pulls a location fix and country, feeds the place tracker (persisting when changed) and refreshes the
  /// weather. Concurrent calls share one run. Never throws.
  Future<void> refresh() => _refreshing ??= _refresh().whenComplete(() {
    _refreshing = null;
  });

  Future<T?> _bounded<T>(Future<T?> Function()? call) async {
    if (call == null) return null;
    try {
      return await call().timeout(portTimeout);
    } catch (_) {
      return null;
    }
  }

  Future<void> _refresh() async {
    final sample = await _bounded(location?.lastKnown);
    if (sample != null && sample.time != _lastSampleTime) {
      _lastSampleTime = sample.time;
      final iso = sample.countryIso ?? await _bounded(country?.countryIso);
      _lastPoint = sample.point;
      final tracker = places;
      if (tracker != null) {
        tracker.addSample(
          LocationSample(sample.point, sample.time, accuracyMeters: sample.accuracyMeters, countryIso: iso),
        );
        if (tracker.dirty) await tracker.persist();
      }
    }
    final p = _lastPoint;
    final w = weather;
    if (p != null && w != null) await w.fetch(p.lat, p.lon);
  }
}
