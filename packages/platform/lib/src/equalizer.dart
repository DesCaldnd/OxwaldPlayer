import 'package:flutter/services.dart';

/// Native equalizer on an Android audio session (§5.4), over the `oxwald/equalizer` channel.
///
/// Shaped identically to the app's `EqualizerEngine` (domain/equalizer.dart) so that the app can wrap it with a
/// one-line adapter; this package must not depend on the app. API >= 28 uses `DynamicsProcessing` (10 standard
/// bands, [preampDb] as input gain); API 26-27 uses `android.media.audiofx.Equalizer` whose band centers
/// [deviceBandFrequencies] reports once attached (empty before): pass gains at those centers, they are clamped to the
/// device range and the preamp lowers every band.
class PlatformEqualizer {
  PlatformEqualizer([MethodChannel? channel]) : _channel = channel ?? const MethodChannel(channelName);

  static const channelName = 'oxwald/equalizer';

  final MethodChannel _channel;

  /// Whether the device supports an equalizer effect (false after an effect failed to be created).
  Future<bool> isAvailable() async => await _channel.invokeMethod<bool>('isAvailable') ?? false;

  /// Binds the effect to [audioSessionId], releasing a previous one; 0 or a negative id only detaches.
  Future<void> attach(int audioSessionId) => _channel.invokeMethod<void>('attach', {'sessionId': audioSessionId});

  /// Releases the effect.
  Future<void> detach() => _channel.invokeMethod<void>('detach');

  /// Band centers in Hz the device can set; empty when unknown (not attached on the legacy backend).
  Future<List<double>> deviceBandFrequencies() async {
    final raw = await _channel.invokeListMethod<Object?>('deviceBandFrequencies');
    return [
      for (final v in raw ?? const <Object?>[])
        if (v is num) v.toDouble(),
    ];
  }

  /// Sets [gainsDb] at [frequenciesHz] (same length) and the [preampDb] (<= 0). Remembered natively and re-applied on
  /// the next [attach].
  Future<void> apply({required List<double> frequenciesHz, required List<double> gainsDb, required double preampDb}) {
    if (frequenciesHz.length != gainsDb.length) {
      throw ArgumentError('frequenciesHz and gainsDb must have the same length');
    }
    return _channel.invokeMethod<void>('apply', {
      'frequenciesHz': frequenciesHz,
      'gainsDb': gainsDb,
      'preampDb': preampDb,
    });
  }

  /// Enables / bypasses the effect.
  Future<void> setEnabled(bool enabled) => _channel.invokeMethod<void>('setEnabled', {'enabled': enabled});
}
