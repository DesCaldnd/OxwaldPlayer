import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:oxwald_context/oxwald_context.dart';
import 'package:oxwald_core/oxwald_core.dart';
import 'package:oxwald_infra/oxwald_infra.dart';
import 'package:oxwald_platform/oxwald_platform.dart';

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

/// No location source is bundled yet (no geolocator): always unknown.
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
    _sub = platform.devices.listen((d) => _route = routeFor(d.kind), onError: (Object _) {});
  }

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

/// [ContextService] with its ports; weather follows [AppSettings.weatherEnabled] live.
class ContextWiring {
  ContextWiring({
    required AppSettings settings,
    required OutputDevicePlatform output,
    required HttpGetPort http,
    required Clock clock,
    CountryPort? country,
    LocationPort location = const DisabledLocationPort(),
  }) : route = OutputDeviceRoutePort(output),
       weather = OpenMeteoWeatherService(http: http, clock: clock, enabled: false) {
    service = ContextService(
      clock: clock,
      calendar: CalendarProvider(),
      weather: weather,
      location: location,
      country: country,
      activity: const UnknownActivityPort(),
      audio: route,
    );
    _sub = settings.watch(AppSettings.weatherEnabled).listen((on) => weather.enabled = on, onError: (Object _) {});
  }

  final OutputDeviceRoutePort route;
  final OpenMeteoWeatherService weather;
  late final ContextService service;
  StreamSubscription<bool>? _sub;

  /// Context of a play starting now (cached data only, never blocks).
  Future<ListeningContext?> snapshot() async => service.snapshot();

  Future<void> dispose() async {
    await _sub?.cancel();
    await route.dispose();
  }
}
