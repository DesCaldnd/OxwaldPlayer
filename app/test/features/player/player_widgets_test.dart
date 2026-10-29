import 'package:flutter/material.dart' hide RepeatMode;
import 'package:flutter_test/flutter_test.dart';
import 'package:oxwald_app/features/player/listening_context.dart';
import 'package:oxwald_app/features/player/player_format.dart';
import 'package:oxwald_app/features/player/widgets/control_dock.dart';
import 'package:oxwald_app/features/player/widgets/mood_background.dart';
import 'package:oxwald_app/features/player/widgets/sheet_controls.dart';
import 'package:oxwald_app/features/player/widgets/swipeable_cover.dart';
import 'package:oxwald_app/features/player/widgets/transport_controls.dart';
import 'package:oxwald_app/features/player/widgets/waveform_seek_bar.dart';
import 'package:oxwald_app/l10n/l10n.dart';
import 'package:oxwald_app/ui/theme/app_theme.dart';
import 'package:oxwald_core/oxwald_core.dart';

import '../../helpers.dart';

void main() {
  late AppLocalizations ru, en;
  setUpAll(() async {
    ru = await loadL10n('ru');
    en = await loadL10n('en');
  });

  group('format', () {
    test('speed labels', () {
      expect(ru.speedLabel(1.0), '1,0×');
      expect(ru.speedLabel(1.25), '1,25×');
      expect(en.speedLabel(1.5), '1.5×');
      expect(ru.speedCompact(2.0), '2×');
      expect(ru.speedCompact(0.25), '0,25×');
      expect(ru.speedCompact(1.5), '1,5×');
      expect(ru.decimalCompact(0.05), '0,05');
    });

    test('timer presets and remaining', () {
      expect(ru.timerPresetLabel(5), '5 мин');
      expect(ru.timerPresetLabel(60), '1 ч');
      expect(ru.timerPresetLabel(90), '1,5 ч');
      expect(en.timerPresetLabel(90), '1.5 h');
      expect(ru.remainingLabel(180000), '−3:00');
    });

    test('repeat cycle and labels', () {
      expect(nextRepeatMode(RepeatMode.off), RepeatMode.all);
      expect(nextRepeatMode(RepeatMode.all), RepeatMode.one);
      expect(nextRepeatMode(RepeatMode.one), RepeatMode.off);
      expect([for (final m in RepeatMode.values) repeatLabel(m, ru)], ['Повтор: выкл', 'Повтор: все', 'Повтор: один']);
    });
  });

  group('PlayerContext', () {
    ListeningContext ctx({
      DayPart part = DayPart.evening,
      DayType day = DayType.workday,
      Weather weather = Weather.overcast,
      Place place = Place.home,
      AudioOutput output = AudioOutput.headphones,
    }) => ListeningContext(
      dayPart: part,
      hour: 21,
      dayType: day,
      season: Season.autumn,
      dayOfYear: 302,
      weather: weather,
      place: place,
      output: output,
    );

    test('chips and factors', () {
      final c = PlayerContext(ctx(), temperature: 6);
      expect(c.chips(ru), ['Вечер', 'Пасмурно, +6°', 'Будний']);
      expect(c.factors(ru), 'вечер, пасмурно, +6°, будний, дома, наушники');
      expect(
        PlayerContext(ctx(weather: Weather.unknown, place: Place.unknown, output: AudioOutput.unknown)).factors(ru),
        'вечер, будний',
      );
      expect(PlayerContext(ctx(weather: Weather.rain)).chips(ru)[1], 'Дождь');
    });

    test('all labels', () {
      expect([for (final p in DayPart.values) PlayerContext.dayPartLabel(p, ru)], ['Ночь', 'Утро', 'День', 'Вечер']);
      expect(
        [for (final d in DayType.values) PlayerContext.dayTypeLabel(d, ru)],
        ['Будний', 'Выходной', 'Праздник', 'Сокращённый'],
      );
      expect(
        [for (final w in Weather.values) PlayerContext.weatherLabel(w, ru)],
        ['Ясно', 'Облачно', 'Пасмурно', 'Дождь', 'Снег', 'Туман', null],
      );
      expect(
        [for (final p in Place.values) PlayerContext.placeLabel(p, ru)],
        ['Дома', 'На работе', null, 'В дороге', 'В другом городе', 'За границей', null],
      );
      expect(
        [for (final o in AudioOutput.values) PlayerContext.outputLabel(o, ru)],
        ['Наушники', 'Колонка', 'Машина', 'Динамик', null],
      );
      expect(PlayerContext.signedTemperature(-3), '−3');
      expect(PlayerContext.signedTemperature(0), '0');
    });
  });

  group('WaveformSeekBar', () {
    test('bars are deterministic per seed and in range', () {
      final a = WaveformSeekBar.barHeights(7);
      expect(a, hasLength(40));
      expect(WaveformSeekBar.barHeights(7), a);
      expect(WaveformSeekBar.barHeights(8), isNot(a));
      expect(a.every((h) => h >= WaveformSeekBar.minBar && h <= WaveformSeekBar.height), isTrue);
    });

    testWidgets('played bars follow position; reseeds on new track; disabled without duration', (tester) async {
      Widget bar(int seed, int pos, int dur) => Padding(
        padding: const EdgeInsets.all(20),
        child: WaveformSeekBar(seed: seed, positionMs: pos, durationMs: dur, onSeek: (_) {}),
      );
      await pumpApp(tester, bar(1, 50000, 100000));
      WaveformPainter painter() =>
          tester
                  .widget<CustomPaint>(
                    find.descendant(of: find.byType(WaveformSeekBar), matching: find.byType(CustomPaint)).first,
                  )
                  .painter!
              as WaveformPainter;
      expect(painter().playedCount, 20);
      final first = painter().bars;
      await pumpApp(tester, bar(2, 0, 0));
      expect(painter().bars, isNot(first));
      expect(painter().playedCount, 0);
      expect(find.text('0:00'), findsOneWidget);
      expect(painter().shouldRepaint(painter()), isFalse);
    });
  });

  testWidgets('MoodBackground paints three blobs and the child', (tester) async {
    await pumpApp(tester, const MoodBackground(child: Text('x')));
    expect(find.text('x'), findsOneWidget);
    final boxes = tester.widgetList<DecoratedBox>(
      find.descendant(of: find.byType(MoodBackground), matching: find.byType(DecoratedBox)),
    );
    expect(boxes.where((b) => (b.decoration as BoxDecoration).gradient is RadialGradient), hasLength(3));
    final blob = boxes.firstWhere((b) => (b.decoration as BoxDecoration).gradient is RadialGradient);
    expect(
      ((blob.decoration as BoxDecoration).gradient! as RadialGradient).colors.first.toARGB32() & 0xFFFFFF,
      AppColors.ambientBlobs.first.toARGB32() & 0xFFFFFF,
    );
  });

  testWidgets('SwipeableCover fling uses velocity', (tester) async {
    var next = 0, prev = 0;
    await pumpApp(
      tester,
      Center(
        child: SwipeableCover(trackKey: 1, size: 200, onNext: () => next++, onPrevious: () => prev++),
      ),
    );
    await tester.fling(find.byType(SwipeableCover), const Offset(-60, 0), 1000);
    await tester.pumpAndSettle();
    await tester.fling(find.byType(SwipeableCover), const Offset(60, 0), 1000);
    await tester.pumpAndSettle();
    expect((next, prev), (1, 1));
  });

  testWidgets('ControlDock highlights and taps', (tester) async {
    var taps = 0;
    await pumpApp(
      tester,
      ControlDock(
        items: [
          ControlDockItem(label: 'скорость', value: '1,0×', onTap: () => taps++),
          const ControlDockItem(label: 'волна', icon: Icons.auto_awesome_outlined, highlighted: true),
        ],
      ),
    );
    await tester.tap(find.text('1,0×'));
    expect(taps, 1);
    final label = tester.widget<Text>(find.text('волна'));
    expect(label.style!.color, AppColors.accentOnTint);
  });

  testWidgets('PresetGrid pads partial rows; segmented control disabled', (tester) async {
    await pumpApp(
      tester,
      const Padding(
        padding: EdgeInsets.all(20),
        child: Column(
          children: [
            PresetGrid(
              items: [
                PresetItem(label: 'a', selected: true),
                PresetItem(label: 'b', selected: false),
              ],
            ),
            SheetSegmentedControl<int>(
              options: [SegmentOption(1, 'one'), SegmentOption(2, 'two')],
              selected: 1,
              onChanged: null,
            ),
            SheetPrimaryButton(label: 'go'),
          ],
        ),
      ),
    );
    expect(tester.getSize(find.text('a')).width, lessThan(120));
    expect(find.byType(Spacer), findsOneWidget);
    await tester.tap(find.text('two'));
    expect(find.text('go'), findsOneWidget);
  });
}
