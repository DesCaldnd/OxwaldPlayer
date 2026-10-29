import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:oxwald_app/domain/stats.dart';
import 'package:oxwald_app/features/stats/stats_charts.dart';
import 'package:oxwald_app/features/stats/stats_screen.dart';
import 'package:oxwald_app/features/stats/stats_widgets.dart';
import 'package:oxwald_app/ui/theme/app_theme.dart';
import 'package:oxwald_core/oxwald_core.dart';

import '../../fakes/fakes.dart';
import '../../helpers.dart';
import 'stats_harness.dart';

FakeStatsRepository _repo({bool empty = false}) => FakeStatsRepository(
  userStatsFor: (p, shift) => empty ? fakeUserStats(period: p) : sampleStats(period: p, shift: shift),
);

Future<void> _scrollTo(WidgetTester tester, Finder f) async {
  await tester.scrollUntilVisible(f, 200, scrollable: find.byType(Scrollable).first);
  await tester.pump();
}

void main() {
  testWidgets('headline tiles, chart and default month period', (tester) async {
    final repo = _repo();
    await pumpStats(tester, const StatsScreen(), repo: repo);
    expect(repo.userStatsCalls, [(period: StatsPeriod.month, shift: 0)]);
    expect(find.text('Я'), findsOneWidget);
    expect(find.text('41 ч'), findsOneWidget);
    expect(find.text('712'), findsOneWidget);
    expect(find.text('прослушиваний'), findsOneWidget);
    expect(find.text('230'), findsOneWidget);
    expect(find.text('уникальных треков'), findsOneWidget);
    expect(find.text('Минут в день'), findsOneWidget);
    expect(find.text('1 окт'), findsOneWidget);
    expect(find.text('29 окт'), findsOneWidget);
    expect(find.byKey(const ValueKey('statsRangeLabel')), findsOneWidget);
    expect(tester.widget<Text>(find.byKey(const ValueKey('statsRangeLabel'))).data, 'окт 2026');
    expect(tester.takeException(), isNull);
  });

  testWidgets('period chips and previous/next navigation call the repository with the right args', (tester) async {
    final repo = _repo();
    await pumpStats(tester, const StatsScreen(), repo: repo);
    await tester.tap(find.byKey(const ValueKey('statsPrev')));
    await tester.pump();
    await tester.pump();
    expect(repo.userStatsCalls.last, (period: StatsPeriod.month, shift: -1));
    expect(tester.widget<Text>(find.byKey(const ValueKey('statsRangeLabel'))).data, 'сент 2026');
    await tester.tap(find.byKey(const ValueKey('statsNext')));
    await tester.pump();
    await tester.pump();
    expect(repo.userStatsCalls.last, (period: StatsPeriod.month, shift: 0));
    // Next is disabled at the current period.
    await tester.tap(find.byKey(const ValueKey('statsNext')));
    await tester.pump();
    expect(repo.userStatsCalls.last, (period: StatsPeriod.month, shift: 0));

    await tester.tap(find.byKey(const ValueKey('statsPeriod-week')));
    await tester.pump();
    await tester.pump();
    expect(repo.userStatsCalls.last, (period: StatsPeriod.week, shift: 0));
    expect(tester.widget<Text>(find.byKey(const ValueKey('statsRangeLabel'))).data, '1 окт – 31 окт');

    await tester.tap(find.byKey(const ValueKey('statsPeriod-year')));
    await tester.pump();
    await tester.pump();
    expect(repo.userStatsCalls.last, (period: StatsPeriod.year, shift: 0));
    await tester.tap(find.byKey(const ValueKey('statsPrev')));
    await tester.pump();
    await tester.pump();
    expect(repo.userStatsCalls.last, (period: StatsPeriod.year, shift: -1));
    expect(tester.widget<Text>(find.byKey(const ValueKey('statsRangeLabel'))).data, '2026');

    await tester.tap(find.byKey(const ValueKey('statsPeriod-allTime')));
    await tester.pump();
    await tester.pump();
    expect(repo.userStatsCalls.last, (period: StatsPeriod.allTime, shift: 0));
    expect(find.byKey(const ValueKey('statsPrev')), findsNothing);
    expect(find.text('Часов в месяц'), findsOneWidget);
  });

  testWidgets('chart has a summary label, paints and selects a bar on tap', (tester) async {
    final semantics = tester.ensureSemantics();
    await pumpStats(tester, const StatsScreen(), repo: _repo());
    final chart = find.byType(StatsBarChart);
    expect(chart, findsOneWidget);
    expect(
      find.bySemanticsLabel(RegExp(r'^Минут в день: всего 41 ч\. Больше всего — \d+ мин, \d+ окт\.$')),
      findsOneWidget,
    );
    await tester.tapAt(tester.getTopRight(chart) + const Offset(-2, 40));
    await tester.pump();
    expect(find.byKey(const ValueKey('barReadout')), findsOneWidget);
    expect(find.textContaining('29 окт ·'), findsOneWidget);
    await tester.tapAt(tester.getTopRight(chart) + const Offset(-2, 40));
    await tester.pump();
    expect(find.byKey(const ValueKey('barReadout')), findsNothing);
    semantics.dispose();
  });

  testWidgets('month granularity chart shows hours per month', (tester) async {
    final repo = FakeStatsRepository(
      userStatsFor: (p, s) => fakeUserStats(
        period: StatsPeriod.year,
        totalListenedMs: 30 * hourMs,
        listens: 10,
        chart: [
          ChartBucket(startMs: utc(2026, 1), endMs: utc(2026, 2), listenedMs: 90 * 60000),
          ChartBucket(startMs: utc(2026, 2), endMs: utc(2026, 3), listenedMs: 12 * hourMs),
          ChartBucket(startMs: utc(2026, 3), endMs: utc(2026, 4)),
        ],
      ),
    );
    await pumpStats(tester, const StatsScreen(), repo: repo);
    expect(find.text('Часов в месяц'), findsOneWidget);
    expect(find.text('янв 2026'), findsOneWidget);
    final chart = find.byType(StatsBarChart);
    await tester.tapAt(tester.getTopLeft(chart) + const Offset(2, 40));
    await tester.pump();
    expect(find.text('янв 2026 · 1,5 ч'), findsOneWidget);
    await tester.tapAt(tester.getCenter(chart));
    await tester.pump();
    expect(find.text('февр 2026 · 12 ч'), findsOneWidget);
  });

  testWidgets('empty period shows an empty state instead of the charts', (tester) async {
    await pumpStats(tester, const StatsScreen(), repo: _repo(empty: true));
    expect(find.byKey(const ValueKey('statsPeriodEmpty')), findsOneWidget);
    expect(find.byType(StatsBarChart), findsNothing);
    expect(find.text('0 мин'), findsOneWidget);
    await _scrollTo(tester, find.byKey(const ValueKey('statsForgotten')));
    expect(find.text('Вы открывали каждый трек'), findsOneWidget);
    expect(find.text('Забытых любимых нет'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('statsNeverOpened')));
    await tester.pump();
    expect(find.byType(StatsTrackRow), findsNothing);
    expect(find.byKey(const ValueKey('statsAudiobooks')), findsNothing);
  });

  testWidgets('chart with all-zero buckets shows the empty text', (tester) async {
    final repo = FakeStatsRepository(
      userStatsFor: (p, s) => fakeUserStats(
        quickSkips: 1,
        listens: 1,
        chart: [ChartBucket(startMs: utc(2026, 10), endMs: utc(2026, 10, 2))],
      ),
    );
    await pumpStats(tester, const StatsScreen(), repo: repo);
    expect(find.byType(StatsBarChart), findsNothing);
    expect(find.text('За этот период прослушиваний нет'), findsWidgets);
    expect(find.text('Треки ещё анализируются'), findsOneWidget);
  });

  testWidgets('tops tabs switch between tracks, artists, albums and folders', (tester) async {
    final opened = <int>[];
    await pumpStats(tester, StatsScreen(onOpenTrack: opened.add), repo: _repo());
    await _scrollTo(tester, find.byKey(const ValueKey('statsTops')));
    expect(find.textContaining('Северный Свет'), findsWidgets);
    expect(find.textContaining('· 6 ч'), findsOneWidget);
    expect(find.textContaining('Неизвестный исполнитель'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('statsTopTab-tracks')));
    await tester.pump();
    expect(find.textContaining('Голоса в тумане · Серый Шёлк'), findsOneWidget);
    await tester.tap(find.textContaining('Голоса в тумане · Серый Шёлк'));
    expect(opened, [1]);

    await tester.tap(find.byKey(const ValueKey('statsTopTab-albums')));
    await tester.pump();
    expect(find.textContaining('Дым и шёлк · Серый Шёлк'), findsOneWidget);
    expect(find.textContaining('Сборник'), findsOneWidget);
    expect(find.textContaining('Без альбома'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('statsTopTab-folders')));
    await tester.pump();
    expect(find.textContaining('Rock'), findsOneWidget);
  });

  testWidgets('tops semantics read rank, name and value', (tester) async {
    final semantics = tester.ensureSemantics();
    await pumpStats(tester, const StatsScreen(), repo: _repo());
    await _scrollTo(tester, find.byKey(const ValueKey('statsTops')));
    expect(find.bySemanticsLabel('1. Северный Свет, 6 ч'), findsOneWidget);
    semantics.dispose();
  });

  testWidgets('empty tops tab', (tester) async {
    final repo = FakeStatsRepository(
      userStatsFor: (p, s) => fakeUserStats(totalListenedMs: hourMs, listens: 1, chart: octoberChart()),
    );
    await pumpStats(tester, const StatsScreen(), repo: repo);
    await _scrollTo(tester, find.byKey(const ValueKey('statsTops')));
    expect(
      find.descendant(
        of: find.byKey(const ValueKey('statsTops')),
        matching: find.text('За этот период прослушиваний нет'),
      ),
      findsOneWidget,
    );
  });

  testWidgets('mood map and heatmap paint with summaries', (tester) async {
    final semantics = tester.ensureSemantics();
    await pumpStats(tester, const StatsScreen(), repo: _repo());
    await _scrollTo(tester, find.byKey(const ValueKey('statsMoodMap')));
    expect(find.text('энергично'), findsOneWidget);
    expect(find.text('светло'), findsOneWidget);
    expect(find.byWidgetPredicate((w) => w is CustomPaint && w.painter is MoodMapPainter), findsOneWidget);
    expect(
      find.bySemanticsLabel('Карта настроения: 4 трека. Больше всего времени — энергично и мрачно.'),
      findsOneWidget,
    );
    await _scrollTo(tester, find.byKey(const ValueKey('statsHeatmap')));
    expect(find.bySemanticsLabel('Активность по дням и часам. Чаще всего — пт, 21:00.'), findsOneWidget);
    expect(find.byWidgetPredicate((w) => w is CustomPaint && w.painter is HeatmapPainter), findsOneWidget);
    expect(tester.takeException(), isNull);
    semantics.dispose();
  });

  testWidgets('library share and audiobooks block', (tester) async {
    await pumpStats(tester, const StatsScreen(), repo: _repo());
    await _scrollTo(tester, find.byKey(const ValueKey('statsAudiobooks')));
    expect(find.textContaining(RegExp(r'^920 из 5\s130 треков$')), findsOneWidget);
    expect(find.text('18%'), findsOneWidget);
    expect(find.text('3,5 ч'), findsOneWidget);
    expect(find.text('книга дочитана'), findsOneWidget);
    expect(find.text('Пятый легион'), findsOneWidget);
  });

  testWidgets('never opened: expand, page, play and delete via callbacks', (tester) async {
    final played = <(List<int>, int)>[];
    final deleted = <int>[];
    final repo = _repo();
    await pumpStats(
      tester,
      StatsScreen(onPlay: (ids, i) async => played.add((ids, i)), onDelete: (t) async => deleted.add(t.id)),
      repo: repo,
    );
    final card = find.byKey(const ValueKey('statsNeverOpened'));
    await _scrollTo(tester, card);
    expect(find.text('2 104 трека'), findsNothing);
    expect(find.text('25 треков · 41% библиотеки'), findsOneWidget);
    await tester.tap(card);
    await tester.pump();
    expect(find.byType(StatsTrackRow), findsNWidgets(10));
    await _scrollTo(tester, find.byKey(const ValueKey('statsNeverMore')));
    await tester.tap(find.byKey(const ValueKey('statsNeverMore')));
    await tester.pump();
    expect(find.byKey(const ValueKey('never-29')), findsOneWidget);

    await _scrollTo(tester, find.byKey(const ValueKey('never-12')));
    await tester.tap(findIconButton('Играть «Новый 12»'));
    expect(played.single.$1, [12]);
    expect(played.single.$2, 0);
    final calls = repo.userStatsCalls.length;
    await tester.tap(findIconButton('Удалить «Новый 12»'));
    await tester.pump();
    await tester.pump();
    expect(deleted, [12]);
    expect(repo.userStatsCalls.length, calls + 1); // refreshed

    await _scrollTo(tester, card);
    await tester.tap(card);
    await tester.pump();
    expect(find.byType(StatsTrackRow), findsNothing);
  });

  testWidgets('default play and delete go to playback and the library', (tester) async {
    final playback = FakePlaybackFacade();
    final library = FakeLibraryRepository.ofTracks(statsTracks);
    await pumpStats(tester, const StatsScreen(), repo: _repo(), playback: playback, library: library);
    final card = find.byKey(const ValueKey('statsNeverOpened'));
    await _scrollTo(tester, card);
    await tester.tap(card);
    await tester.pump();
    await _scrollTo(tester, find.byKey(const ValueKey('never-10')));
    await tester.tap(findIconButton('Играть «Новый 10»'));
    await tester.pump();
    expect(playback.lastOf('playTracks')!.args['trackIds'], [10]);

    await tester.tap(findIconButton('Удалить «Новый 10»'));
    await tester.pumpAndSettle();
    expect(find.text('Удалить 1 файл?'), findsOneWidget);
    await tester.tap(find.text('Отмена'));
    await tester.pumpAndSettle();
    expect(library.deleteCalls, isEmpty);

    await tester.tap(findIconButton('Удалить «Новый 10»'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(TextButton, 'Удалить'));
    await tester.pumpAndSettle();
    expect(library.deleteCalls, [
      [10],
    ]);
  });

  testWidgets('forgotten favorites: expand and play the list from a row', (tester) async {
    final played = <(List<int>, int)>[];
    final opened = <int>[];
    await pumpStats(
      tester,
      StatsScreen(onPlay: (ids, i) async => played.add((ids, i)), onOpenTrack: opened.add),
      repo: _repo(),
    );
    final card = find.byKey(const ValueKey('statsForgotten'));
    await _scrollTo(tester, card);
    expect(find.text('2 трека: много слушали, но > 90 дней назад'), findsOneWidget);
    await tester.tap(card);
    await tester.pump();
    await _scrollTo(tester, find.byKey(const ValueKey('forgotten-3')));
    expect(find.text('Тихий Порт · 30 прослушиваний · 120 дней назад'), findsNothing);
    expect(find.textContaining('Тихий Порт · 30 прослушиваний ·'), findsOneWidget);
    await tester.tap(findIconButton('Играть «Тихая гавань»'));
    expect(played.single.$1, [2, 3]);
    expect(played.single.$2, 1);
    await tester.tap(find.text('Тихая гавань'));
    expect(opened, [3]);
  });

  testWidgets('error state with retry', (tester) async {
    final repo = FakeStatsRepository(error: StateError('db'));
    await pumpStats(tester, const StatsScreen(), repo: repo);
    expect(find.text('Не удалось посчитать статистику'), findsOneWidget);
    repo.error = null;
    await tester.tap(find.text('Повторить'));
    await tester.pump();
    await tester.pump();
    expect(find.text('Не удалось посчитать статистику'), findsNothing);
    expect(find.byKey(const ValueKey('statsPeriodEmpty')), findsOneWidget);
  });

  testWidgets('tab-root header shows transfer and settings actions when given', (tester) async {
    var transfer = 0, settings = 0;
    await pumpStats(
      tester,
      StatsScreen(onOpenTransfer: () => transfer++, onOpenSettings: () => settings++),
      repo: _repo(),
    );
    await tester.tap(findIconButton('Перенос данных'));
    await tester.tap(findIconButton('Настройки'));
    expect((transfer, settings), (1, 1));
  });

  testWidgets('as a pushed route it shows a back button', (tester) async {
    await pumpStats(
      tester,
      Builder(
        builder: (context) => TextButton(
          onPressed: () => Navigator.of(context).push(
            MaterialPageRoute<void>(
              builder: (_) =>
                  UncontrolledProviderScope(container: ProviderScope.containerOf(context), child: const StatsScreen()),
            ),
          ),
          child: const Text('open'),
        ),
      ),
      repo: _repo(),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    expect(find.text('Статистика'), findsOneWidget);
    await tester.tap(findIconButton('Назад'));
    await tester.pumpAndSettle();
    expect(find.text('open'), findsOneWidget);
  });

  testWidgets('loading indicator before data', (tester) async {
    final gate = Completer<void>();
    final repo = FakeStatsRepository(
      userStatsFor: (p, s) => sampleStats(period: p, shift: s),
    );
    await pumpStats(tester, const StatsScreen(), repo: _GatedRepo(repo, gate.future));
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    gate.complete();
    await tester.pump();
    await tester.pump();
    expect(find.byType(CircularProgressIndicator), findsNothing);
  });

  for (final scale in [1.0, 2.0]) {
    testWidgets('no overflow at text scale $scale (all sections open)', (tester) async {
      await pumpStats(tester, const StatsScreen(), repo: _repo(), textScale: scale, size: const Size(360, 780));
      expect(
        find.descendant(of: find.byType(StatTileRow), matching: find.byType(IntrinsicHeight)),
        scale > 1 ? findsNothing : findsOneWidget,
      );
      await _scrollTo(tester, find.byKey(const ValueKey('statsNeverOpened')));
      await tester.tap(find.byKey(const ValueKey('statsNeverOpened')));
      await tester.pump();
      await _scrollTo(tester, find.byKey(const ValueKey('statsForgotten')));
      await tester.tap(find.byKey(const ValueKey('statsForgotten')));
      await tester.pump();
      await _scrollTo(tester, find.byKey(const ValueKey('forgotten-3')));
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('light theme and English render', (tester) async {
    await pumpStats(tester, const StatsScreen(), repo: _repo(), theme: buildLightTheme(), locale: const Locale('en'));
    expect(find.text('Minutes per day'), findsOneWidget);
    expect(find.text('unique tracks'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}

class _GatedRepo implements StatsRepository {
  _GatedRepo(this.inner, this.gate);

  final FakeStatsRepository inner;
  final Future<void> gate;

  @override
  LocalTimeZone get timeZone => inner.timeZone;

  @override
  Future<UserStats> userStats(StatsPeriod period, {int shift = 0}) async {
    await gate;
    return inner.userStats(period, shift: shift);
  }

  @override
  Future<TrackStats> trackStats(int trackId) => inner.trackStats(trackId);

  @override
  Future<List<Track>> tracksByIds(List<int> ids) => inner.tracksByIds(ids);
}
