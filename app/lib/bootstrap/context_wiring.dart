import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:oxwald_context/oxwald_context.dart';
import 'package:oxwald_core/oxwald_core.dart';
import 'package:oxwald_infra/oxwald_infra.dart';
import 'package:oxwald_platform/oxwald_platform.dart';

import '../features/onboarding/onboarding_ports.dart' show onboardingDoneSetting;

/// [HttpGetPort] over `dart:io` [HttpClient]: throws on transport errors and non-2xx statuses.
class IoHttpGetPort implements HttpGetPort {
  IoHttpGetPort({HttpClient? client, this.timeout = const Duration(seconds: 10)})
    : _client = client ?? (HttpClient()..connectionTimeout = timeout);

  final HttpClient _client;
  final Duration timeout;

  @override
  Future<String> get(Uri uri) async {
    final req = await _client.getUrl(uri).timeout(timeout);
    final res = await req.close().timeout(timeout);
    final body = await res.transform(utf8.decoder).join().timeout(timeout);
    if (res.statusCode < 200 || res.statusCode >= 300) throw HttpException('HTTP ${res.statusCode}', uri: uri);
    return body;
  }

  void close() => _client.close(force: true);
}

/// No location source: always unknown (used when the app has no [LocationPlatform]).
class DisabledLocationPort implements LocationPort {
  const DisabledLocationPort();

  @override
  Future<LocationSample?> lastKnown() async => null;
}

/// No activity recognition: always unknown.
class UnknownActivityPort implements ActivityPort {
  const UnknownActivityPort();

  @override
  ActivityKind current() => ActivityKind.unknown;
}

/// [AudioRoutePort] fed by [OutputDevicePlatform.devices] (keeps the latest device).
class OutputDeviceRoutePort implements AudioRoutePort {
  OutputDeviceRoutePort(OutputDevicePlatform platform) {
    _sub = platform.devices.listen((d) {
      _route = routeFor(d.kind);
      final car = d.kind == AudioOutput.car;
      if (car == isCar) return;
      isCar = car;
      onCarChanged?.call(car);
    }, onError: (Object _) {});
  }

  /// Whether the current output is car audio (a road hint for location).
  bool isCar = false;

  /// Called when [isCar] changes.
  void Function(bool car)? onCarChanged;

  StreamSubscription<OutputDevice>? _sub;
  AudioRoute? _route;

  /// Route equivalent of an already classified [AudioOutput] (so [AudioOutputMapper.map] gives it back).
  static AudioRoute? routeFor(AudioOutput o) => switch (o) {
    AudioOutput.headphones => const AudioRoute(AudioDeviceKind.wiredHeadphones),
    AudioOutput.bluetoothSpeaker => const AudioRoute(AudioDeviceKind.bleSpeaker),
    AudioOutput.car => const AudioRoute(
      AudioDeviceKind.bluetoothA2dp,
      bluetoothDeviceClass: AudioOutputMapper.btCarAudio,
    ),
    AudioOutput.speaker => const AudioRoute(AudioDeviceKind.builtinSpeaker),
    AudioOutput.unknown => null,
  };

  @override
  AudioRoute? current() => _route;

  Future<void> dispose() async {
    await _sub?.cancel();
    _sub = null;
  }
}

/// [CountryPort] over [LocationPlatform.countryIso] (offline: network, SIM, locale). Errors mean "unknown".
class PlatformCountryPort implements CountryPort {
  const PlatformCountryPort(this._platform);

  final LocationPlatform _platform;

  @override
  Future<String?> countryIso() async {
    try {
      return await _platform.countryIso();
    } catch (_) {
      return null;
    }
  }
}

/// Where learned places live: one settings row with [StoredPlaces] JSON. By construction ([PlaceTracker.toStored]) it
/// holds only rounded cluster centroids, labels, aggregate counters and the home country: no raw fixes, times or speeds.
class SettingsPlaceStore implements PlaceStorePort {
  SettingsPlaceStore(this._settings);

  static final setting = Setting<String>('context.places', '', (raw) => raw, (v) => v);

  final AppSettings _settings;

  @override
  Future<StoredPlaces> load() async {
    final raw = await _settings.get(setting);
    if (raw.isEmpty) return const StoredPlaces();
    return StoredPlaces.fromJson(jsonDecode(raw) as Map<String, Object?>);
  }

  @override
  Future<void> save(StoredPlaces state) => _settings.set(setting, jsonEncode(state.toJson()));
}

/// [ContextService] with its ports; weather follows [AppSettings.weatherEnabled] live.
///
/// With a [LocationPlatform] it also drives place detection, privacy first:
/// * location is used only while [AppSettings.locationEnabled] is on and the coarse permission is granted; otherwise
///   the tracker is disabled, no listener runs and the weather is off (it needs coordinates);
/// * fixes stay in memory: [PlaceTracker] persists rounded centroids only and the weather request rounds to 0.1°;
/// * the permission is asked when the user turns the toggle on, and once when onboarding finishes with the toggle on
///   (never at plain app start); a grant made later in the system settings is picked up at the next [snapshot];
/// * fast "road" updates (GPS too, if the user allowed precise location) are enabled by the platform only while playing
///   and moving or on car audio ([bindPlaying]); an approximate-only choice is respected as is.
class ContextWiring {
  ContextWiring({
    required AppSettings settings,
    required OutputDevicePlatform output,
    required HttpGetPort http,
    required Clock clock,
    CountryPort? country,
    LocationPort location = const DisabledLocationPort(),
    LocationPlatform? locationPlatform,
    PlaceStorePort? placeStore,
  }) : route = OutputDeviceRoutePort(output),
       weather = OpenMeteoWeatherService(http: http, clock: clock, enabled: false),
       _clock = clock,
       _platform = locationPlatform,
       places = locationPlatform == null
           ? null
           : PlaceTracker(store: placeStore ?? SettingsPlaceStore(settings), enabled: false) {
    final platform = _platform;
    route.onCarChanged = (_) => unawaited(_pushPlaying());
    service = ContextService(
      clock: clock,
      calendar: CalendarProvider(),
      weather: weather,
      places: places,
      location: platform == null ? location : _PlatformLocationPort(this),
      country: country ?? (platform == null ? null : PlatformCountryPort(platform)),
      activity: const UnknownActivityPort(),
      audio: route,
    );
    _subs.add(
      settings.watch(AppSettings.weatherEnabled).listen((on) {
        _weatherOn = on;
        _syncWeather();
      }, onError: (Object _) {}),
    );
    if (platform != null) {
      _subs
        ..add(
          settings
              .watch(AppSettings.locationEnabled)
              .listen((on) => _enqueue(() => _locationChanged(on)), onError: (Object _) {}),
        )
        ..add(
          settings
              .watch(onboardingDoneSetting)
              .listen((done) => _enqueue(() => _onboardingChanged(done)), onError: (Object _) {}),
        );
    }
  }

  final OutputDeviceRoutePort route;
  final OpenMeteoWeatherService weather;
  late final ContextService service;

  /// Place tracker (null without a location platform).
  final PlaceTracker? places;

  final Clock _clock;
  final LocationPlatform? _platform;
  final List<StreamSubscription<Object?>> _subs = [];
  StreamSubscription<LocationFix>? _fixSub;
  Future<void> _queue = Future.value();
  bool _disposed = false;
  bool _weatherOn = true;
  bool _locationOn = false;
  bool _active = false;
  bool _initialLocation = true;
  bool _initialOnboarding = true;
  bool _playing = false;
  bool _placesLoaded = false;
  DateTime? _lastCheck;
  LocationFix? _latest;

  /// Feeds the playing state (playback is created after this object): the platform may use its faster "road" update
  /// interval only while audio is playing.
  void bindPlaying(Stream<bool> playing) =>
      _subs.add(playing.listen((p) => unawaited(_setPlaying(p)), onError: (Object _) {}));

  /// Whether location is being used right now (setting on and permission granted).
  bool get locationActive => _active;

  void _enqueue(Future<void> Function() job) {
    _queue = _queue.then((_) => _disposed ? null : job()).catchError((Object _) {});
  }

  void _syncWeather() => weather.enabled = _weatherOn && (_platform == null || _active);

  Future<void> _locationChanged(bool on) async {
    final first = _initialLocation;
    _initialLocation = false;
    _locationOn = on;
    if (!on) return _deactivate();
    final platform = _platform!;
    var state = await platform.permission();
    // A switch turned on by the user (not the stored value at start) may show the system dialog.
    if (!first && !state.isSatisfied) state = await platform.requestPermission();
    if (state == PermissionState.granted) {
      await _activate();
    } else {
      await _deactivate();
    }
  }

  Future<void> _onboardingChanged(bool done) async {
    final first = _initialOnboarding;
    _initialOnboarding = false;
    // Only the moment onboarding gets finished, not every app start.
    if (first || !done || !_locationOn || _active) return;
    final state = await _platform!.requestPermission();
    if (state == PermissionState.granted) await _activate();
  }

  Future<void> _activate() async {
    if (_active || _disposed) return;
    final tracker = places!;
    if (!_placesLoaded) {
      await tracker.load();
      _placesLoaded = true;
    }
    final platform = _platform!;
    _active = true;
    tracker.enabled = true;
    _syncWeather();
    unawaited(platform.setPlaying(_playing, car: route.isCar).catchError((Object _) {}));
    _fixSub = platform.fixes.listen((fix) {
      _latest = fix;
      unawaited(service.refresh());
    }, onError: (Object _) {});
    unawaited(service.refresh());
  }

  Future<void> _deactivate() async {
    _active = false;
    places?.enabled = false;
    _latest = null;
    _syncWeather();
    final sub = _fixSub;
    _fixSub = null;
    await sub?.cancel();
  }

  Future<void> _setPlaying(bool playing) {
    _playing = playing;
    return _pushPlaying();
  }

  Future<void> _pushPlaying() async {
    if (!_active || _disposed) return;
    try {
      await _platform!.setPlaying(_playing, car: route.isCar);
    } catch (_) {}
  }

  /// Newest fix as a sample (the stream's, or the platform's cached one); null while location is not in use.
  Future<LocationSample?> _lastSample() async {
    if (!_active) return null;
    var fix = _latest;
    final cached = await _platform!.lastKnown();
    if (cached != null && (fix == null || cached.timeMs > fix.timeMs)) fix = cached;
    if (fix == null || !_active) return null;
    _latest = fix;
    return LocationSample(
      GeoPoint(fix.lat, fix.lon),
      DateTime.fromMillisecondsSinceEpoch(fix.timeMs),
      accuracyMeters: fix.accuracyMeters,
    );
  }

  /// While the setting is on but the permission is missing: looks again (at most once a minute), e.g. after the user
  /// granted it in the system settings. Never shows a dialog.
  void _recheckPermission() {
    if (_platform == null || !_locationOn || _active || _disposed) return;
    final now = _clock.now();
    final last = _lastCheck;
    if (last != null && now.difference(last) < const Duration(minutes: 1)) return;
    _lastCheck = now;
    _enqueue(() async {
      if (_active || !_locationOn) return;
      if (await _platform.permission() == PermissionState.granted) await _activate();
    });
  }

  /// Context of a play starting now (cached data only, never blocks).
  Future<ListeningContext?> snapshot() async {
    _recheckPermission();
    return service.snapshot();
  }

  /// Resolves when pending location (de)activation work is done.
  Future<void> settled() => _queue;

  Future<void> dispose() async {
    _disposed = true;
    for (final s in _subs) {
      await s.cancel();
    }
    await _fixSub?.cancel();
    _fixSub = null;
    await route.dispose();
  }
}

class _PlatformLocationPort implements LocationPort {
  const _PlatformLocationPort(this._wiring);

  final ContextWiring _wiring;

  @override
  Future<LocationSample?> lastKnown() => _wiring._lastSample();
}
