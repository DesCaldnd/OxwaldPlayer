import 'dart:math' as math;

/// Center frequencies of the 10 UI bands, Hz.
const List<double> eqBandFrequencies = [31, 62, 125, 250, 500, 1000, 2000, 4000, 8000, 16000];

const int eqBandCount = 10;
const double eqMaxDb = 12;
const double eqMinDb = -12;

double clampDb(double v) => v.isNaN ? 0 : v.clamp(eqMinDb, eqMaxDb).toDouble();

/// Preamp that keeps the loudest boosted band from clipping: −(max positive gain), 0 when no boost.
double suggestPreamp(List<double> gains) {
  final peak = gains.fold<double>(0, math.max);
  return clampDb(-peak);
}

/// Log-frequency linear interpolation of [gains] (given at [sourceHz], ascending) at [targetHz].
/// Outside the source range the nearest band value is held.
List<double> interpolateGains(List<double> gains, List<double> targetHz, {List<double> sourceHz = eqBandFrequencies}) {
  assert(gains.length == sourceHz.length && gains.isNotEmpty);
  final logs = [for (final f in sourceHz) math.log(f)];
  return [
    for (final f in targetHz)
      () {
        if (f <= sourceHz.first) return gains.first;
        if (f >= sourceHz.last) return gains.last;
        var i = 0;
        while (i < sourceHz.length - 2 && f >= sourceHz[i + 1]) {
          i++;
        }
        final t = (math.log(f) - logs[i]) / (logs[i + 1] - logs[i]);
        return gains[i] + (gains[i + 1] - gains[i]) * t;
      }(),
  ];
}

/// Built-in presets. Ids are stable (serialized); names come from l10n.
enum EqPreset {
  flat('flat', [0, 0, 0, 0, 0, 0, 0, 0, 0, 0]),
  bass('bass', [6, 5, 3, 1, 0, 0, 0, 0, 0, 0]),
  vocal('vocal', [-2, -2, -1, 1, 3, 3, 2, 1, 0, -1]),
  rock('rock', [4, 3, 1, -1, -2, -1, 1, 3, 4, 4]),
  electronic('electronic', [5, 4, 1, 0, -2, 1, 0, 2, 4, 5]),
  speech('speech', [-4, -3, -1, 1, 3, 4, 3, 1, -1, -3]);

  const EqPreset(this.id, this.gains);

  final String id;
  final List<double> gains;

  static EqPreset? byId(String? id) => values.where((p) => p.id == id).firstOrNull;
}

/// User preset: a named band curve + preamp.
class UserPreset {
  const UserPreset({required this.id, required this.name, required this.gains, required this.preampDb});

  final String id;
  final String name;
  final List<double> gains;
  final double preampDb;

  UserPreset copyWith({String? name}) => UserPreset(id: id, name: name ?? this.name, gains: gains, preampDb: preampDb);

  Map<String, Object?> toJson() => {'id': id, 'name': name, 'gains': gains, 'preamp': preampDb};

  static UserPreset? fromJson(Object? raw) {
    if (raw is! Map) return null;
    final id = raw['id'];
    final name = raw['name'];
    if (id is! String || name is! String) return null;
    return UserPreset(id: id, name: name, gains: _gains(raw['gains']), preampDb: _num(raw['preamp']));
  }
}

/// Preset id prefix of user presets in [EqSettings.presetId].
const String userPresetPrefix = 'user:';

/// Settings of one profile: switch, curve, preamp and the preset it was taken from (null = custom).
class EqSettings {
  const EqSettings({this.enabled = false, required this.gains, this.preampDb = 0, this.presetId});

  /// Flat and bypassed.
  static final EqSettings off = EqSettings(gains: List.filled(eqBandCount, 0.0, growable: false), presetId: 'flat');

  /// Preset curve with its anti-clipping preamp.
  factory EqSettings.fromPreset(EqPreset p, {bool enabled = true}) =>
      EqSettings(enabled: enabled, gains: p.gains, preampDb: suggestPreamp(p.gains), presetId: p.id);

  factory EqSettings.fromUser(UserPreset p, {bool enabled = true}) =>
      EqSettings(enabled: enabled, gains: p.gains, preampDb: p.preampDb, presetId: '$userPresetPrefix${p.id}');

  final bool enabled;
  final List<double> gains;
  final double preampDb;
  final String? presetId;

  EqSettings copyWith({bool? enabled, double? preampDb, String? presetId, List<double>? gains, bool custom = false}) =>
      EqSettings(
        enabled: enabled ?? this.enabled,
        gains: gains ?? this.gains,
        preampDb: preampDb ?? this.preampDb,
        presetId: custom ? null : (presetId ?? this.presetId),
      );

  /// One band moved by hand: the curve becomes custom.
  EqSettings withBand(int index, double db) {
    final g = List<double>.of(gains);
    g[index] = clampDb(db);
    return copyWith(gains: g, custom: true);
  }

  /// Preamp moved by hand (the preset stays: it is only a starting point for the curve).
  EqSettings withPreamp(double db) => copyWith(preampDb: clampDb(db));

  bool get isFlat => gains.every((g) => g == 0) && preampDb == 0;

  /// Gains resampled to [frequenciesHz] (device bands), see [interpolateGains].
  List<double> gainsAt(List<double> frequenciesHz) {
    if (_sameFreqs(frequenciesHz)) return gains;
    return [for (final g in interpolateGains(gains, frequenciesHz)) clampDb(g)];
  }

  bool _sameFreqs(List<double> f) {
    if (f.length != eqBandCount) return false;
    for (var i = 0; i < eqBandCount; i++) {
      if ((f[i] - eqBandFrequencies[i]).abs() > 1e-6) return false;
    }
    return true;
  }

  @override
  bool operator ==(Object other) =>
      other is EqSettings &&
      other.enabled == enabled &&
      other.preampDb == preampDb &&
      other.presetId == presetId &&
      _listEq(other.gains, gains);

  @override
  int get hashCode => Object.hash(enabled, preampDb, presetId, Object.hashAll(gains));

  Map<String, Object?> toJson() => {'enabled': enabled, 'gains': gains, 'preamp': preampDb, 'preset': presetId};

  static EqSettings fromJson(Object? raw) {
    if (raw is! Map) return off;
    final p = raw['preset'];
    return EqSettings(
      enabled: raw['enabled'] == true,
      gains: _gains(raw['gains']),
      preampDb: clampDb(_num(raw['preamp'])),
      presetId: p is String ? p : null,
    );
  }
}

double _num(Object? v) => v is num ? v.toDouble() : 0;

List<double> _gains(Object? raw) {
  final out = List<double>.filled(eqBandCount, 0, growable: false);
  if (raw is List) {
    for (var i = 0; i < eqBandCount && i < raw.length; i++) {
      out[i] = clampDb(_num(raw[i]));
    }
  }
  return out;
}

bool _listEq(List<double> a, List<double> b) {
  if (a.length != b.length) return false;
  for (var i = 0; i < a.length; i++) {
    if (a[i] != b[i]) return false;
  }
  return true;
}
