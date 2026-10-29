import 'package:oxwald_app/domain/equalizer.dart';

/// Records every engine call as a string (`attach:5`, `apply:...`, `enabled:true`).
class FakeEqualizerEngine implements EqualizerEngine {
  FakeEqualizerEngine({this.available = true, this.frequencies = const [], this.throwing = false});

  bool available;
  List<double> frequencies;
  bool throwing;
  final List<String> calls = [];
  List<double>? lastFrequencies;
  List<double>? lastGains;
  double? lastPreamp;

  @override
  Future<bool> isAvailable() async => available;

  @override
  Future<void> attach(int audioSessionId) async {
    if (throwing) throw StateError('native');
    calls.add('attach:$audioSessionId');
  }

  @override
  Future<void> detach() async => calls.add('detach');

  @override
  Future<List<double>> deviceBandFrequencies() async => frequencies;

  @override
  Future<void> apply({
    required List<double> frequenciesHz,
    required List<double> gainsDb,
    required double preampDb,
  }) async {
    lastFrequencies = frequenciesHz;
    lastGains = gainsDb;
    lastPreamp = preampDb;
    calls.add('apply');
  }

  @override
  Future<void> setEnabled(bool enabled) async => calls.add('enabled:$enabled');
}
