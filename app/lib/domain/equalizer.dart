/// Equalizer contracts (screen 12, §5.4).
///
/// [EqualizerEngine] is implemented natively (Kotlin `android.media.audiofx.Equalizer` /
/// `DynamicsProcessing`) behind a platform channel; [EqualizerStore] is a one-string key-value port
/// (app settings table). Both default to harmless implementations so the app works without wiring.
library;

/// Native equalizer attached to an Android audio session.
abstract interface class EqualizerEngine {
  /// Whether the device supports an equalizer effect at all.
  Future<bool> isAvailable();

  /// Binds the effect to [audioSessionId]; replaces a previous attachment.
  Future<void> attach(int audioSessionId);

  /// Releases the effect (session gone).
  Future<void> detach();

  /// Center frequencies in Hz of the bands the device can set (a legacy `Equalizer` has e.g. 5;
  /// API >= 28 `DynamicsProcessing` may report the 10 standard ones). Empty when unknown.
  Future<List<double>> deviceBandFrequencies();

  /// Sets band gains: [gainsDb] (±12) at [frequenciesHz] (same length) and the [preampDb] (<= 0
  /// typically; the native side shifts bands / uses input gain, clamped to what the device allows).
  Future<void> apply({required List<double> frequenciesHz, required List<double> gainsDb, required double preampDb});

  /// Enables / bypasses the effect.
  Future<void> setEnabled(bool enabled);
}

/// Engine used until a native one is wired: reports "unavailable" and ignores everything.
class NoopEqualizerEngine implements EqualizerEngine {
  const NoopEqualizerEngine();

  @override
  Future<bool> isAvailable() async => false;
  @override
  Future<void> attach(int audioSessionId) async {}
  @override
  Future<void> detach() async {}
  @override
  Future<List<double>> deviceBandFrequencies() async => const [];
  @override
  Future<void> apply({
    required List<double> frequenciesHz,
    required List<double> gainsDb,
    required double preampDb,
  }) async {}
  @override
  Future<void> setEnabled(bool enabled) async {}
}

/// One JSON string persisted somewhere durable (e.g. a settings row).
abstract interface class EqualizerStore {
  Future<String?> read();
  Future<void> write(String json);
}

/// Non-persistent store (default / tests).
class MemoryEqualizerStore implements EqualizerStore {
  MemoryEqualizerStore([this.value]);

  String? value;
  int writes = 0;

  @override
  Future<String?> read() async => value;

  @override
  Future<void> write(String json) async {
    value = json;
    writes++;
  }
}
