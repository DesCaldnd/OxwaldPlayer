import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:oxwald_app/domain/providers.dart';
import 'package:oxwald_app/domain/stats.dart';
import 'package:oxwald_app/features/stats/stats_charts.dart';
import 'package:oxwald_app/features/stats/stats_format.dart';
import 'package:oxwald_app/features/stats/stats_providers.dart';
import 'package:oxwald_app/features/stats/stats_screen.dart';
import 'package:oxwald_app/features/stats/track_stats_screen.dart';
import 'package:oxwald_app/l10n/l10n.dart';
import 'package:oxwald_app/router/app_router.dart';
import 'package:oxwald_core/oxwald_core.dart';

import '../../fakes/fakes.dart';
import '../../helpers.dart';
import 'stats_harness.dart';

void main() {
  late AppLocalizations ru;
  setUpAll(() async {
    await initializeDateFormatting('ru');
    ru = await loadL10n('ru');
  });

  group('format', () {
    test('formatListened', () {
      expect(formatListened(0, ru), '0 мин');
      expect(formatListened(35 * 60000, ru), '35 мин');
      expect(formatListened(2 * hourMs, ru), '2 ч');
      expect(formatListened(4 * hourMs + 20 * 60000, ru), '4 ч 20 мин');
      expect(formatListened(41 * hourMs + 20 * 60000, ru), '41 ч');
    });

    test('formatHours / count / percent / clock', () {
      expect(formatHours(1.5, 'ru', ru), '1,5 ч');
      expect(formatHours(2, 'ru', ru), '2 ч');
      expect(formatHours(12.4, 'ru', ru), '12 ч');
      expect(formatCount(2104, 'ru'), matches(RegExp(r'^2\s104$')));
      expect(percentOf(0.414), 41);
      expect(formatClock(422000), '7:02');
      expect(formatClock(3723000), '1:02:03');
    });

    test('dates in the stats zone', () {
      final d = StatsDates(const FixedOffsetTimeZone(Duration(hours: 3)), 'ru');
      // 30 Sep 22:00 UTC = 1 Oct 01:00 local.
      final ms = DateTime.utc(2026, 9, 30, 22).millisecondsSinceEpoch;
      expect(d.dayMonth(ms), '1 окт');
      expect(d.month(ms), 'окт');
      expect(d.full(ms), '1 окт 2026');
      expect(d.bucket(ms, ChartGranularity.month), 'окт 2026');
      expect(d.weekday(0), 'пн');
      expect(d.weekday(6), 'вс');
      final now = DateTime.utc(2026, 10, 29, 12);
      expect(d.relative(now.millisecondsSinceEpoch, now, ru), 'сегодня');
      expect(d.relative(now.millisecondsSinceEpoch - dayMs, now, ru), 'вчера');
      expect(d.relative(now.millisecondsSinceEpoch - 3 * dayMs, now, ru), '3 дня назад');
      expect(d.relative(utc(2025, 1, 12), now, ru), '12 янв 2025');
    });

    test('context labels for every feature', () {
      String l(ContextFeature f, Object v) => contextValueLabel(f, v, ru);
      expect(l(ContextFeature.dayPart, DayPart.morning), 'Утро');
      expect(l(ContextFeature.dayType, DayType.holiday), 'Праздник');
      for (final s in Season.values) {
        expect(l(ContextFeature.season, s), isNotEmpty);
      }
      expect(l(ContextFeature.weather, Weather.unknown), '');
      expect(
        [for (var b = 0; b < 5; b++) l(ContextFeature.temperature, b)],
        ['Мороз', 'Холодно', 'Прохладно', 'Тепло', 'Жарко'],
      );
      expect(l(ContextFeature.light, true), 'Темно');
      expect(l(ContextFeature.place, Place.abroad), 'За границей');
      expect(l(ContextFeature.place, Place.other), 'В другом месте');
      expect(l(ContextFeature.output, AudioOutput.unknown), '');
      const h = ContextHighlight(feature: ContextFeature.dayPart, bins: [3, 0], share: 0.78, peakedness: 0.3);
      expect(contextHighlightLabel(h, ru), 'Вечер, ночь');
    });

    test('mood areas', () {
      expect(moodAreaOf(0.5, 0.5), MoodArea.energeticBright);
      expect(moodAreaOf(-0.5, 0.5), MoodArea.energeticDark);
      expect(moodAreaOf(0.5, -0.5), MoodArea.calmBright);
      expect(moodAreaOf(-0.5, -0.5), MoodArea.calmDark);
      expect({for (final a in MoodArea.values) moodAreaLabel(a, ru)}.length, 4);
    });

    test('audio meta', () {
      final t = fakeTrack(1);
      expect(formatAudioMeta(t, 'ru', ru), '');
      final mp3 = Track(
        id: 1,
        path: '',
        size: 0,
        mtime: 0,
        durationMs: 0,
        title: '',
        format: 'mp3',
        bitrate: 320,
        sampleRate: 48000,
        addedAt: 0,
      );
      expect(formatAudioMeta(mp3, 'ru', ru), 'MP3 · 48 кГц · 320 кбит/с');
    });

    test('bucket value', () {
      const b = ChartBucket(startMs: 0, endMs: 1, listenedMs: 90 * 60000);
      expect(bucketValue(b, ChartGranularity.day), 90);
      expect(bucketValue(b, ChartGranularity.month), 1.5);
    });
  });

  group('selection', () {
    test('select / previous / next', () {
      final c = ProviderContainer();
      addTearDown(c.dispose);
      final n = c.read(statsSelectionProvider.notifier);
      expect(c.read(statsSelectionProvider), const StatsSelection(StatsPeriod.month));
      n.next();
      expect(c.read(statsSelectionProvider).shift, 0);
      n.previous();
      n.previous();
      expect(c.read(statsSelectionProvider), const StatsSelection(StatsPeriod.month, -2));
      n.next();
      expect(c.read(statsSelectionProvider).shift, -1);
      n.select(StatsPeriod.allTime);
      n.previous();
      expect(c.read(statsSelectionProvider), const StatsSelection(StatsPeriod.allTime));
      expect(const StatsSelection(StatsPeriod.week).hashCode, const StatsSelection(StatsPeriod.week).hashCode);
    });

    test('providers read the repository', () async {
      final repo = FakeStatsRepository(tracks: [fakeTrack(3)]);
      final c = ProviderContainer(overrides: [statsRepositoryProvider.overrideWithValue(repo)]);
      addTearDown(c.dispose);
      final sub = c.listen(statsTrackProvider(3), (_, _) {});
      final sub2 = c.listen(statsTrackProvider(4), (_, _) {});
      expect((await c.read(statsTrackProvider(3).future))!.id, 3);
      expect(await c.read(statsTrackProvider(4).future), isNull);
      sub.close();
      sub2.close();
      expect(c.read(statsClockProvider)().year, greaterThan(2000));
    });
  });

  group('painters', () {
    Future<void> paint(WidgetTester tester, CustomPainter p, {Size size = const Size(300, 100)}) async {
      await pumpApp(
        tester,
        Center(
          child: CustomPaint(size: size, painter: p),
        ),
      );
      expect(tester.takeException(), isNull);
    }

    testWidgets('bar chart edge cases', (tester) async {
      BarChartPainter bars(List<double> v, {int? selected}) => BarChartPainter(
        values: v,
        color: Colors.purple,
        recentCount: 2,
        gap: 3,
        selected: selected,
        selectedColor: Colors.white,
        baselineColor: Colors.grey,
      );
      await paint(tester, bars(const []));
      await paint(tester, bars(const [0, 0]));
      await paint(tester, bars(const [1, 0, 5, 3], selected: 2));
      await paint(tester, bars([for (var i = 0; i < 400; i++) i.toDouble()]), size: const Size(100, 50));
      expect(bars([1]).shouldRepaint(bars([1])), isTrue); // new list instance
      final same = bars(const [1]);
      expect(same.shouldRepaint(same), isFalse);
    });

    testWidgets('mood map and heatmap', (tester) async {
      final mood = MoodMapPainter(
        dots: const [MoodDot(2, -2, 1, Colors.red), MoodDot(0, 0, 0, Colors.blue)],
        crossColor: Colors.white,
        ringColor: Colors.black,
      );
      await paint(tester, mood);
      await paint(tester, mood, size: const Size(4, 4));
      expect(mood.shouldRepaint(mood), isFalse);
      final heat = HeatmapPainter(cells: List<int>.filled(168, 0), color: Colors.purple, emptyColor: Colors.grey);
      await paint(tester, heat);
      expect(heat.shouldRepaint(heat), isFalse);
      await paint(
        tester,
        HeatmapPainter(cells: [for (var i = 0; i < 168; i++) i], color: Colors.purple, emptyColor: Colors.grey),
      );
    });
  });

  testWidgets('router exposes /stats and /track/:id/stats', (tester) async {
    final router = buildAppRouter();
    addTearDown(router.dispose);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          statsRepositoryProvider.overrideWithValue(
            FakeStatsRepository(
              userStatsFor: (p, s) => sampleStats(period: p, shift: s),
              tracks: [fakeTrack(1, title: 'Голоса')],
            ),
          ),
          ...fakeOverrides(FakeLibraryRepository()),
        ],
        child: MaterialApp.router(
          routerConfig: router,
          locale: const Locale('ru'),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
        ),
      ),
    );
    await tester.pumpAndSettle();
    router.push(StatsScreen.location);
    await tester.pumpAndSettle();
    expect(find.byType(StatsScreen), findsOneWidget);
    expect(find.text('Статистика'), findsOneWidget);
    router.push(TrackStatsScreen.location(1));
    await tester.pumpAndSettle();
    expect(find.byType(TrackStatsScreen), findsOneWidget);
    expect(find.text('Голоса'), findsOneWidget);
    router.pop();
    await tester.pumpAndSettle();
    // Top-track row opens the track page through the router by default.
    await tester.scrollUntilVisible(
      find.byKey(const ValueKey('statsTopTab-tracks')),
      200,
      scrollable: find.byType(Scrollable).last,
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('statsTopTab-tracks')));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.textContaining('Голоса в тумане'));
    await tester.pumpAndSettle();
    await tester.tap(find.textContaining('Голоса в тумане'));
    await tester.pumpAndSettle();
    expect(find.byType(TrackStatsScreen), findsOneWidget);
  });
}
