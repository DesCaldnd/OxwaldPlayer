import 'package:oxwald_core/oxwald_core.dart';

import 'time_features.dart';

/// Stable feature layout of a [ListeningContext] for the ML model (FM `ctx(c)`, §8.4). Layout version [version].
///
/// | index  | feature                                                                     |
/// |--------|-----------------------------------------------------------------------------|
/// | 0–3    | dayPart one-hot: night, morning, day, evening                               |
/// | 4–5    | hour cyclic: sin, cos of 2π·hour/24                                         |
/// | 6–9    | dayType one-hot: workday, weekend, holiday, shortened                       |
/// | 10–13  | season one-hot: winter, spring, summer, autumn                              |
/// | 14–15  | day-of-year cyclic: sin, cos of 2π·(doy−1)/365 (doy 366 is clamped to 365)    |
/// | 16–22  | weather one-hot: clear, cloudy, overcast, rain, snow, fog, unknown          |
/// | 23–28  | temperature one-hot: buckets 0..4, then unknown                             |
/// | 29–31  | light one-hot: light, dark, unknown                                         |
/// | 32–38  | place one-hot: home, work, other, onTheRoad, otherCity, abroad, unknown     |
/// | 39–43  | output one-hot: headphones, bluetoothSpeaker, car, speaker, unknown         |
///
/// One-hot blocks follow the declaration order of the core enums; adding an enum value changes the layout and must
/// bump [version] (the model is retrained from play events, which store raw context values).
abstract final class ContextFeatures {
  static const int version = 2;

  static const int dayPartOffset = 0;
  static const int hourSin = 4;
  static const int hourCos = 5;
  static const int dayTypeOffset = 6;
  static const int seasonOffset = 10;
  static const int doySin = 14;
  static const int doyCos = 15;
  static const int weatherOffset = 16;
  static const int temperatureOffset = 23;
  static const int temperatureUnknown = 28;
  static const int lightOffset = 29;
  static const int placeOffset = 32;
  static const int outputOffset = 39;
  static const int length = 44;

  /// Indices of the active one-hot categoricals (always 8, ascending), e.g. for an FM with binary features.
  static List<int> activeIndices(ListeningContext c) => [
    dayPartOffset + c.dayPart.index,
    dayTypeOffset + c.dayType.index,
    seasonOffset + c.season.index,
    weatherOffset + c.weather.index,
    c.temperatureBucket == null ? temperatureUnknown : temperatureOffset + c.temperatureBucket!.clamp(0, 4),
    lightOffset +
        switch (c.isDark) {
          false => 0,
          true => 1,
          null => 2,
        },
    placeOffset + c.place.index,
    outputOffset + c.output.index,
  ];

  /// Sparse (index, value) pairs: active one-hots with 1.0 plus the four cyclic values, ascending by index.
  static List<(int, double)> encodeSparse(ListeningContext c) {
    final h = hourCyclic(c.hour);
    final d = dayOfYearCyclic(c.dayOfYear.clamp(1, 365));
    final out = <(int, double)>[
      for (final i in activeIndices(c)) (i, 1.0),
      (hourSin, h.sin),
      (hourCos, h.cos),
      (doySin, d.sin),
      (doyCos, d.cos),
    ]..sort((a, b) => a.$1.compareTo(b.$1));
    return out;
  }

  /// Dense vector of [length] values.
  static List<double> encode(ListeningContext c) {
    final v = List<double>.filled(length, 0);
    for (final (i, x) in encodeSparse(c)) {
      v[i] = x;
    }
    return v;
  }

  /// Human-readable name of every index (for debugging / model export).
  static final List<String> names = [
    for (final p in DayPart.values) 'dayPart.${p.name}',
    'hour.sin',
    'hour.cos',
    for (final t in DayType.values) 'dayType.${t.name}',
    for (final s in Season.values) 'season.${s.name}',
    'doy.sin',
    'doy.cos',
    for (final w in Weather.values) 'weather.${w.name}',
    for (var b = 0; b < 5; b++) 'temp.$b',
    'temp.unknown',
    'light.light',
    'light.dark',
    'light.unknown',
    for (final p in Place.values) 'place.${p.name}',
    for (final o in AudioOutput.values) 'output.${o.name}',
  ];
}
