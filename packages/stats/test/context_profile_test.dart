import 'dart:math' as math;

import 'package:oxwald_core/oxwald_core.dart';
import 'package:oxwald_stats/oxwald_stats.dart';
import 'package:test/test.dart';

import 'helpers.dart';

ListeningContext ctx({
  DayPart dayPart = DayPart.evening,
  DayType dayType = DayType.workday,
  Season season = Season.autumn,
  Weather weather = Weather.unknown,
  int? temp,
  bool? dark,
  Place place = Place.unknown,
  AudioOutput output = AudioOutput.unknown,
}) => ListeningContext(
  dayPart: dayPart,
  hour: 20,
  dayType: dayType,
  season: season,
  dayOfYear: 300,
  weather: weather,
  temperatureBucket: temp,
  isDark: dark,
  place: place,
  output: output,
);

PlayEvent cev(int trackId, ListeningContext? c, {int playedMs = 120000}) {
  final e = ev(trackId, 0, playedMs: playedMs);
  return PlayEvent(
    id: e.id,
    trackId: trackId,
    startedAt: 0,
    endedAt: playedMs,
    playedMs: playedMs,
    durationMs: e.durationMs,
    endReason: e.endReason,
    source: e.source,
    context: c,
  );
}

void main() {
  group('ContextFeature', () {
    test('bins exclude unknown values', () {
      expect(ContextFeature.dayPart.bins, 4);
      expect(ContextFeature.dayType.bins, 4);
      expect(ContextFeature.season.bins, 4);
      expect(ContextFeature.weather.bins, 6);
      expect(ContextFeature.temperature.bins, 5);
      expect(ContextFeature.light.bins, 2);
      expect(ContextFeature.place.bins, 6);
      expect(ContextFeature.output.bins, 4);
    });

    test('binOf / valueOf round-trip', () {
      final c = ctx(
        dayPart: DayPart.night,
        dayType: DayType.holiday,
        season: Season.winter,
        weather: Weather.rain,
        temp: 7,
        dark: true,
        place: Place.abroad,
        output: AudioOutput.car,
      );
      final values = {for (final f in ContextFeature.values) f: f.valueOf(f.binOf(c)!)};
      expect(values, {
        ContextFeature.dayPart: DayPart.night,
        ContextFeature.dayType: DayType.holiday,
        ContextFeature.season: Season.winter,
        ContextFeature.weather: Weather.rain,
        ContextFeature.temperature: 4, // clamped
        ContextFeature.light: true,
        ContextFeature.place: Place.abroad,
        ContextFeature.output: AudioOutput.car,
      });
      expect(ContextFeature.light.binOf(ctx(dark: false)), 0);
      final missing = ctx();
      expect([for (final f in ContextFeature.values) f.binOf(missing)], [3, 0, 3, null, null, null, null, null]);
    });
  });

  group('ContextProfile', () {
    final events = [
      for (var i = 0; i < 8; i++) cev(1, ctx(weather: Weather.overcast, place: Place.home, dark: true)),
      cev(1, ctx(dayPart: DayPart.night, weather: Weather.rain, place: Place.work)),
      cev(1, ctx(dayPart: DayPart.morning, place: Place.onTheRoad)),
      cev(1, ctx(), playedMs: 1000), // not counted
      cev(1, null), // no context
      cev(2, ctx(dayPart: DayPart.morning)),
    ];

    test('fromEvents counts counted listens with context', () {
      final p = ContextProfile.fromEvents(events, trackId: 1);
      expect(p.total, 10);
      expect(p.counts[ContextFeature.dayPart], [1, 1, 0, 8]);
      expect(p.observed(ContextFeature.weather), 9);
      expect(p.observed(ContextFeature.output), 0);
      expect(p.counts.containsKey(ContextFeature.output), isFalse);
      expect(ContextProfile.fromEvents(events).total, 11);
    });

    test('distribution with and without smoothing', () {
      final p = ContextProfile.fromEvents(events, trackId: 1);
      expect(p.distribution(ContextFeature.dayPart, alpha: 0), [0.1, 0.1, 0, 0.8]);
      final s = p.distribution(ContextFeature.dayPart);
      expect(s[3], closeTo(9 / 14, 1e-12));
      expect(s.reduce((a, b) => a + b), closeTo(1, 1e-12));
      expect(p.distribution(ContextFeature.output), [0.25, 0.25, 0.25, 0.25]);
      expect(p.distribution(ContextFeature.output, alpha: 0), [0.25, 0.25, 0.25, 0.25]);
      expect(p.lift(ContextFeature.dayPart, 3), closeTo(36 / 14, 1e-12));
      expect(p.lift(ContextFeature.output, 0), 1);
    });

    test('peakedness: 0 for even / no data, 1 for a single bin without smoothing, damped by smoothing', () {
      final one = ContextProfile.fromEvents([cev(1, ctx())]);
      expect(one.peakedness(ContextFeature.dayPart, alpha: 0), closeTo(1, 1e-12));
      expect(one.peakedness(ContextFeature.dayPart), lessThan(0.2)); // 1 listen is weak evidence
      final many = ContextProfile.fromEvents([for (var i = 0; i < 200; i++) cev(1, ctx())]);
      expect(many.peakedness(ContextFeature.dayPart), greaterThan(0.9));
      final even = ContextProfile.fromEvents([for (final d in DayPart.values) cev(1, ctx(dayPart: d))]);
      expect(even.peakedness(ContextFeature.dayPart, alpha: 0), closeTo(0, 1e-12));
      expect(ContextProfile.empty.peakedness(ContextFeature.place), closeTo(0, 1e-12));
      // Entropy formula check.
      final p = ContextProfile.fromEvents(events, trackId: 1);
      final d = p.distribution(ContextFeature.dayPart);
      final hh = -d.fold<double>(0, (a, x) => a + x * math.log(x));
      expect(p.peakedness(ContextFeature.dayPart), closeTo(1 - hh / math.log(4), 1e-12));
    });

    test('overall peakedness averages features with data', () {
      expect(ContextProfile.empty.overallPeakedness(), 0);
      final one = ContextProfile.fromEvents([cev(1, ctx())]);
      // dayPart, dayType, season observed (each one bin), others missing.
      expect(one.overallPeakedness(alpha: 0), closeTo(1, 1e-12));
      final p = ContextProfile.fromEvents(events, trackId: 1);
      final fs = [
        for (final f in ContextFeature.values)
          if (p.observed(f) > 0) p.peakedness(f),
      ];
      expect(p.overallPeakedness(), closeTo(fs.reduce((a, b) => a + b) / fs.length, 1e-12));
    });

    test('topContexts: combined bins up to coverage, most peaked first', () {
      final p = ContextProfile.fromEvents(events, trackId: 1);
      final top = p.topContexts(maxItems: 10);
      expect(top.map((t) => t.feature).toSet(), {
        ContextFeature.dayPart,
        ContextFeature.dayType,
        ContextFeature.season,
        ContextFeature.weather,
        ContextFeature.light,
        ContextFeature.place,
      });
      for (var i = 1; i < top.length; i++) {
        expect(top[i - 1].peakedness, greaterThanOrEqualTo(top[i].peakedness));
      }
      final place = top.firstWhere((t) => t.feature == ContextFeature.place);
      expect(place.values, [Place.home]);
      expect(place.share, closeTo(9 / 16, 1e-12));
      final light = top.firstWhere((t) => t.feature == ContextFeature.light);
      expect(light.values, [true]);
      final wide = p.topContexts(coverage: 0.9, maxBins: 3, maxItems: 10);
      final dp = wide.firstWhere((t) => t.feature == ContextFeature.dayPart);
      // night and morning tie; the lower bin index (night) comes first.
      expect(dp.values, [DayPart.evening, DayPart.night, DayPart.morning]);
      expect(p.topContexts(maxItems: 2), hasLength(2));
      expect(p.topContexts(minPeakedness: 0.99), isEmpty);
      expect(ContextProfile.empty.topContexts(), isEmpty);
      expect(place.toString(), 'ContextHighlight(place: [Place.home] 56%)');
    });

    test('blend: weighted average of counts; validates input', () {
      final a = ContextProfile.fromEvents([for (var i = 0; i < 4; i++) cev(1, ctx(place: Place.home))]);
      final b = ContextProfile.fromEvents([cev(1, ctx(dayPart: DayPart.morning, output: AudioOutput.car))]);
      final m = ContextProfile.blend([a, b, ContextProfile.empty], [3, 1, 0]);
      expect(m.total, closeTo((3 * 4 + 1) / 4, 1e-12));
      expect(m.counts[ContextFeature.dayPart], [0, 0.25, 0, 3]);
      expect(m.counts[ContextFeature.place]![Place.home.index], 3);
      expect(m.counts[ContextFeature.output]![AudioOutput.car.index], 0.25);
      expect(ContextProfile.blend(const [], const []), same(ContextProfile.empty));
      expect(ContextProfile.blend([a], [double.nan]), same(ContextProfile.empty));
      expect(ContextProfile.blend([a], [-1]), same(ContextProfile.empty));
      expect(() => ContextProfile.blend([a], const []), throwsArgumentError);
      // Blend of one neighbour equals it.
      expect(ContextProfile.blend([a], [0.3]).distribution(ContextFeature.place), a.distribution(ContextFeature.place));
    });

    test('buildContextProfiles in one pass equals per-track fromEvents', () {
      final all = buildContextProfiles(events);
      expect(all.keys, unorderedEquals([1, 2]));
      final one = ContextProfile.fromEvents(events, trackId: 1);
      for (final f in ContextFeature.values) {
        expect(all[1]!.counts[f], one.counts[f]);
      }
      expect(all[2]!.total, 1);
    });

    test('computeTrackStats exposes the profile', () {
      final s = computeTrackStats(trackId: 1, events: events, clock: clockAt(utc(2026)), zone: FixedOffsetTimeZone.utc);
      expect(s.context.total, 10);
      expect(s.context.topContexts().first.feature, isNotNull);
      expect(
        computeTrackStats(
          trackId: 9,
          events: events,
          clock: clockAt(utc(2026)),
          zone: FixedOffsetTimeZone.utc,
        ).context.total,
        0,
      );
    });
  });
}
