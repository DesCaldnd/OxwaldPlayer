import 'package:flutter/services.dart';

import 'storage_permissions.dart' show PermissionState;

/// One location fix (approximate or precise, depending on what the user allowed). Lives in memory only: [toString] hides the coordinates so they never reach logs.
class LocationFix {
  const LocationFix({required this.lat, required this.lon, required this.timeMs, this.accuracyMeters, this.speedMps});

  /// Parses the native wire map `{lat, lon, accuracy?, timeMs, speed?}`; null when malformed.
  static LocationFix? fromMap(Object? raw) {
    if (raw is! Map) return null;
    final lat = raw['lat'];
    final lon = raw['lon'];
    final t = raw['timeMs'];
    if (lat is! num || lon is! num || t is! num) return null;
    final acc = raw['accuracy'];
    final speed = raw['speed'];
    return LocationFix(
      lat: lat.toDouble(),
      lon: lon.toDouble(),
      timeMs: t.toInt(),
      accuracyMeters: acc is num ? acc.toDouble() : null,
      speedMps: speed is num ? speed.toDouble() : null,
    );
  }

  final double lat;
  final double lon;

  /// Epoch milliseconds of the fix.
  final int timeMs;

  /// Horizontal accuracy radius in metres, if known (coarse fixes are typically 500–3000 m).
  final double? accuracyMeters;

  /// Ground speed in m/s, reported by the provider or derived from two consecutive fixes.
  final double? speedMps;

  @override
  bool operator ==(Object other) =>
      other is LocationFix &&
      other.lat == lat &&
      other.lon == lon &&
      other.timeMs == timeMs &&
      other.accuracyMeters == accuracyMeters &&
      other.speedMps == speedMps;

  @override
  int get hashCode => Object.hash(lat, lon, timeMs, accuracyMeters, speedMps);

  @override
  String toString() => 'LocationFix(t=$timeMs)';
}

/// Location, country and the location permission (Android `LocationManager`, no Play Services).
abstract interface class LocationPlatform {
  /// Whether location is granted, approximate or precise (no prompt).
  Future<PermissionState> permission();

  /// Asks for approximate and precise location together (Android 12+ lets the user pick either; both are respected).
  /// Never asks for background location.
  Future<PermissionState> requestPermission();

  /// Freshest cached fix without starting a measurement; null when none or not permitted.
  Future<LocationFix?> lastKnown();

  /// Fixes while listened to (low-power updates start on listen and stop on cancel).
  Stream<LocationFix> get fixes;

  /// Tells the platform whether audio is playing: only then it may switch to the faster "road" update interval (and,
  /// with precise permission, to GPS). [car] says the output is car audio, a road hint that works without a speed.
  Future<void> setPlaying(bool playing, {bool car = false});

  /// Offline ISO 3166-1 alpha-2 country: network, else SIM, else device locale; null when unknown.
  Future<String?> countryIso();
}

/// [LocationPlatform] over the `oxwald/location` channels.
class ChannelLocationPlatform implements LocationPlatform {
  ChannelLocationPlatform({MethodChannel? methods, EventChannel? events})
    : _methods = methods ?? const MethodChannel(methodChannelName),
      _events = events ?? const EventChannel(eventChannelName);

  static const methodChannelName = 'oxwald/location';
  static const eventChannelName = 'oxwald/location/fixes';

  final MethodChannel _methods;
  final EventChannel _events;
  Stream<LocationFix>? _fixes;

  @override
  Future<PermissionState> permission() async =>
      PermissionState.fromWire(await _methods.invokeMethod<Object?>('status'));

  @override
  Future<PermissionState> requestPermission() async =>
      PermissionState.fromWire(await _methods.invokeMethod<Object?>('request'));

  @override
  Future<LocationFix?> lastKnown() async => LocationFix.fromMap(await _methods.invokeMethod<Object?>('lastKnown'));

  @override
  Stream<LocationFix> get fixes =>
      _fixes ??= _events.receiveBroadcastStream().map(LocationFix.fromMap).where((f) => f != null).cast<LocationFix>();

  @override
  Future<void> setPlaying(bool playing, {bool car = false}) =>
      _methods.invokeMethod<void>('setPlaying', {'playing': playing, 'car': car});

  @override
  Future<String?> countryIso() async {
    final raw = await _methods.invokeMethod<Object?>('countryIso');
    return raw is String && raw.length == 2 ? raw.toUpperCase() : null;
  }
}
