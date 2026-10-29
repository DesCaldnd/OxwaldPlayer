import 'dart:math' as math;

import 'package:oxwald_context/oxwald_context.dart';
import 'package:oxwald_core/oxwald_core.dart';
import 'package:test/test.dart';

void main() {
  const full = ListeningContext(
    dayPart: DayPart.evening,
    hour: 18,
    dayType: DayType.shortened,
    season: Season.autumn,
    dayOfYear: 302,
    weather: Weather.rain,
    temperatureBucket: 2,
    isDark: true,
    place: Place.onTheRoad,
    output: AudioOutput.car,
  );
  const bare = ListeningContext(
    dayPart: DayPart.night,
    hour: 0,
    dayType: DayType.workday,
    season: Season.winter,
    dayOfYear: 366,
  );

  test('layout length and names are consistent', () {
    expect(ContextFeatures.names, hasLength(ContextFeatures.length));
    expect(ContextFeatures.names[ContextFeatures.placeOffset + Place.abroad.index], 'place.abroad');
    expect(ContextFeatures.names[ContextFeatures.outputOffset], 'output.headphones');
    expect(ContextFeatures.names.last, 'output.unknown');
    expect(ContextFeatures.names[ContextFeatures.temperatureUnknown], 'temp.unknown');
    expect(ContextFeatures.names[ContextFeatures.hourSin], 'hour.sin');
    expect(ContextFeatures.names[ContextFeatures.doyCos], 'doy.cos');
    expect(ContextFeatures.names[ContextFeatures.lightOffset + 1], 'light.dark');
  });

  test('active indices (stable)', () {
    expect(ContextFeatures.activeIndices(full), [3, 9, 13, 19, 25, 30, 35, 41]);
    expect(ContextFeatures.activeIndices(bare), [0, 6, 10, 22, 28, 31, 38, 43]);
    expect(
      ContextFeatures.activeIndices(full.copyWith(isDark: false, place: Place.home, output: AudioOutput.headphones)),
      [3, 9, 13, 19, 25, 29, 32, 39],
    );
  });

  test('dense encoding', () {
    final v = ContextFeatures.encode(full);
    expect(v, hasLength(44));
    expect(v.where((x) => x == 1.0).length, 8);
    expect(v[ContextFeatures.hourSin], closeTo(-1, 1e-12));
    expect(v[ContextFeatures.hourCos], closeTo(0, 1e-12));
    expect(v[ContextFeatures.doySin], closeTo(math.sin(2 * math.pi * 301 / 365), 1e-12));
    final b = ContextFeatures.encode(bare);
    expect(b[ContextFeatures.hourCos], 1.0);
    expect(b[ContextFeatures.doyCos], closeTo(math.cos(2 * math.pi * 364 / 365), 1e-12));
  });

  test('sparse encoding sorted with cyclic entries', () {
    final s = ContextFeatures.encodeSparse(full);
    expect(s, hasLength(12));
    expect([for (final e in s) e.$1], [3, 4, 5, 9, 13, 14, 15, 19, 25, 30, 35, 41]);
  });
}
