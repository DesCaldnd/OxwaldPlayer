import 'package:flutter/material.dart' hide RepeatMode;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:oxwald_app/features/player/player_providers.dart';
import 'package:oxwald_app/features/player/sheets/player_sheets.dart';
import 'package:oxwald_app/features/player/widgets/sheet_controls.dart';
import 'package:oxwald_app/ui/widgets/app_switch.dart';
import 'package:oxwald_core/oxwald_core.dart';
import 'package:oxwald_player/oxwald_player.dart';

import 'player_test_utils.dart';

Finder _round(String label) =>
    find.byWidgetPredicate((w) => w is RoundStepButton && w.semanticLabel == label, description: 'step "$label"');

void main() {
  late TestPlayback playback;

  setUp(() => playback = TestPlayback(initial: playingSnapshot(speed: 1.25)));
  tearDown(() => playback.sleepTimer.cancel());

  /// Pumps a page with a button that opens the sheet via [open].
  Future<void> pumpSheet(
    WidgetTester tester,
    Future<void> Function(BuildContext) open, {
    double scale = 1,
    Locale locale = const Locale('ru'),
  }) async {
    await pumpWithPlayback(
      tester,
      playback,
      Scaffold(
        body: Builder(
          builder: (context) => Center(
            child: TextButton(onPressed: () => open(context), child: const Text('open')),
          ),
        ),
      ),
      textScale: scale,
      locale: locale,
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
  }

  group('speed sheet', () {
    testWidgets('renders 09 and steps by 0.05', (tester) async {
      await pumpSheet(tester, showSpeedSheet);
      expect(find.text('Скорость воспроизведения'), findsOneWidget);
      expect(find.text('1,25×'), findsNWidgets(2)); // value + preset
      for (final l in ['0,25×', '1×', '2×', '3×', '0,75×', 'Обычная', '1,5×', '1,75×']) {
        expect(find.text(l), findsWidgets, reason: l);
      }
      expect(find.text('Сохранять тон'), findsOneWidget);
      expect(find.text('Для музыки — общая скорость. У каждой книги — своя.'), findsOneWidget);

      await tester.tap(_round('Быстрее на 0,05'));
      await tester.pump();
      expect(playback.lastOf('setSpeed')!.args['speed'], 1.3);
      await tester.pump();
      expect(find.text('1,3×'), findsOneWidget);
      await tester.tap(_round('Медленнее на 0,05'));
      await tester.pump();
      expect(playback.lastOf('setSpeed')!.args['speed'], 1.25);
    });

    testWidgets('presets, slider and keep pitch', (tester) async {
      await pumpSheet(tester, showSpeedSheet);
      await tester.tap(find.text('Обычная'));
      await tester.pump();
      expect(playback.lastOf('setSpeed')!.args['speed'], 1.0);
      await tester.tap(find.text('1,75×'));
      await tester.pump();
      expect(playback.lastOf('setSpeed')!.args['speed'], 1.75);

      final calls = playback.callsOf('setSpeed').length;
      final slider = find.byType(Slider);
      final gesture = await tester.startGesture(tester.getCenter(slider));
      await gesture.moveTo(tester.getTopRight(slider) + const Offset(10, 14));
      await tester.pump();
      expect(find.text('3,0×'), findsOneWidget);
      expect(playback.callsOf('setSpeed').length, calls);
      await gesture.up();
      await tester.pump();
      expect(playback.lastOf('setSpeed')!.args['speed'], 3.0);
      await tester.pump();
      expect(tester.widget<RoundStepButton>(_round('Быстрее на 0,05')).onPressed, isNull);

      await tester.tap(find.text('Сохранять тон'));
      await tester.pump();
      expect(playback.lastOf('setKeepPitch')!.args['keep'], isFalse);
    });

    testWidgets('minimum disables minus; English decimal point', (tester) async {
      playback.emit(playingSnapshot(speed: 0.25));
      await pumpSheet(tester, showSpeedSheet, locale: const Locale('en'));
      expect(find.text('0.25×'), findsWidgets);
      expect(tester.widget<RoundStepButton>(_round('Slower by 0.05')).onPressed, isNull);
    });
  });

  group('sleep timer sheet', () {
    testWidgets('renders 10 with presets, stepper, fade info, shake switch', (tester) async {
      await pumpSheet(tester, showSleepTimerSheet);
      expect(find.text('Таймер сна'), findsOneWidget);
      for (final l in ['По времени', 'По трекам', '30', 'мин', '5 мин', '15 мин', '30 мин', '45 мин', '1 ч', '1,5 ч']) {
        expect(find.text(l), findsWidgets, reason: l);
      }
      expect(find.text('Конец трека / главы'), findsOneWidget);
      expect(find.text('180 мин'), findsOneWidget);
      expect(find.text('3 трека'), findsOneWidget);
      expect(find.text('Плавно затихать (30 с)'), findsOneWidget);
      expect(find.text('Встряхнуть — +10 мин'), findsOneWidget);
      expect(find.text('Запустить'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('preset → start duration timer, then active state with cancel/extend', (tester) async {
      await pumpSheet(tester, showSleepTimerSheet);
      await tester.tap(find.text('45 мин'));
      await tester.pump();
      expect(find.text('45'), findsOneWidget);
      await tester.tap(find.text('Запустить'));
      await tester.pumpAndSettle();
      expect(playback.sleepTimer.state.mode, const SleepAfterDuration(Duration(minutes: 45)));
      expect(find.byType(SleepTimerSheet), findsNothing);

      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
      expect(find.text('45:00'), findsOneWidget);
      expect(find.text('Осталось 45:00'), findsOneWidget);
      playback.clock.advance(const Duration(minutes: 5));
      await tester.pump(const Duration(seconds: 1));
      expect(find.text('40:00'), findsOneWidget);

      await tester.tap(find.text('+10 мин'));
      await tester.pump();
      expect(playback.sleepTimer.state.remaining, const Duration(minutes: 50));
      expect(find.text('50:00'), findsOneWidget);

      await tester.tap(find.text('Отменить'));
      await tester.pump();
      expect(playback.sleepTimer.active, isFalse);
      expect(find.text('Запустить'), findsOneWidget);
    });

    testWidgets('slider sets minutes; stepper sets tracks', (tester) async {
      await pumpSheet(tester, showSleepTimerSheet);
      final slider = find.byType(Slider);
      await tester.drag(slider, const Offset(1000, 0));
      await tester.pump();
      expect(find.text('180'), findsOneWidget);

      await tester.tap(_round('Больше'));
      await tester.pump();
      expect(find.text('4 трека'), findsOneWidget);
      expect(find.text('4'), findsOneWidget); // big value switched to tracks
      for (var i = 0; i < 25; i++) {
        final b = tester.widget<RoundStepButton>(_round('Больше'));
        if (b.onPressed == null) break;
        b.onPressed!();
        await tester.pump();
      }
      expect(find.text('20 треков'), findsOneWidget);
      for (var i = 0; i < 25; i++) {
        final b = tester.widget<RoundStepButton>(_round('Меньше'));
        if (b.onPressed == null) break;
        b.onPressed!();
        await tester.pump();
      }
      expect(find.text('1 трек'), findsOneWidget);
      await tester.tap(find.text('Запустить'));
      await tester.pumpAndSettle();
      expect(playback.sleepTimer.state.mode, const SleepAfterTracks(1));

      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
      expect(find.text('Остался 1 трек'), findsOneWidget);
    });

    testWidgets('segment switch and end of track', (tester) async {
      await pumpSheet(tester, showSleepTimerSheet);
      await tester.tap(find.text('По трекам'));
      await tester.pump();
      expect(find.text('трека'), findsOneWidget);
      await tester.tap(find.text('По времени'));
      await tester.pump();
      await tester.tap(find.text('Конец трека / главы'));
      await tester.pump();
      expect(find.text('Конец трека / главы'), findsNWidgets(2));
      await tester.tap(find.text('Запустить'));
      await tester.pumpAndSettle();
      expect(playback.sleepTimer.state.mode, const SleepAtEndOfTrack());
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
      expect(find.text('Остановится в конце трека или главы'), findsOneWidget);
      // Remaining becomes known from position ticks.
      playback.sleepTimer.updatePosition(const Duration(minutes: 2), const Duration(minutes: 3));
      await tester.pump();
      expect(find.text('1:00'), findsOneWidget);
    });

    testWidgets('shake switch updates provider and callback', (tester) async {
      final values = <bool>[];
      await pumpSheet(tester, (c) => showSleepTimerSheet(c, onShakeToExtendChanged: values.add));
      await tester.tap(find.text('Встряхнуть — +10 мин'));
      await tester.pump();
      expect(values, [true]);
      final container = ProviderScope.containerOf(tester.element(find.byType(SleepTimerSheet)));
      expect(container.read(shakeToExtendProvider), isTrue);
      final sw = tester.widgetList<AppSwitch>(find.byType(AppSwitch)).last;
      expect(sw.value, isTrue);
    });
  });

  group('play modes sheet', () {
    testWidgets('renders 11 and changes each axis independently', (tester) async {
      await pumpSheet(tester, showPlayModesSheet);
      for (final l in [
        'Воспроизведение',
        'ИСТОЧНИК',
        'Обычная очередь',
        'Волна',
        'ПОРЯДОК',
        'По очереди',
        'Рандом',
        'ПОВТОР',
        'Не повторять',
        'Все',
        'Один',
      ]) {
        expect(find.text(l), findsOneWidget, reason: l);
      }
      expect(find.text('Когда очередь закончится, волна продолжит похожими треками.'), findsOneWidget);
      expect(find.text('Очередь начнётся заново.'), findsOneWidget);
      expect(find.byKey(const ValueKey('waveCard')), findsOneWidget);

      await tester.tap(find.text('Обычная очередь'));
      await tester.pump();
      expect(playback.lastOf('setSourceMode')!.args['mode'], QueueSourceMode.normal);
      await tester.pump();
      expect(find.byKey(const ValueKey('waveCard')), findsNothing);
      expect(find.text('Играет только то, что вы выбрали.'), findsOneWidget);

      await tester.tap(find.text('Рандом'));
      await tester.pump();
      expect(playback.lastOf('setOrder')!.args['order'], QueueOrder.shuffle);
      await tester.pump();
      expect(find.text('Честный рандом: каждый трек прозвучит один раз.'), findsOneWidget);

      await tester.tap(find.text('Не повторять'));
      await tester.pump();
      expect(playback.lastOf('setRepeat')!.args['mode'], RepeatMode.off);
      await tester.pump();
      expect(find.text('После последнего трека воспроизведение остановится.'), findsOneWidget);
      expect(find.byKey(const ValueKey('repeatOnePriority')), findsNothing);

      await tester.tap(find.text('Один'));
      await tester.pump();
      await tester.pump();
      expect(find.text('Текущий трек играет по кругу.'), findsOneWidget);
      expect(find.byKey(const ValueKey('repeatOnePriority')), findsOneWidget);
      // Other axes untouched by the repeat change.
      expect(playback.snapshot.order, QueueOrder.shuffle);
      expect(playback.snapshot.source, QueueSourceMode.normal);
    });

    testWidgets('wave card shows seeds, context and balance', (tester) async {
      playback.queue.setSeeds([1, 2, 3]);
      await pumpWithPlayback(
        tester,
        playback,
        Scaffold(
          body: Builder(
            builder: (context) => TextButton(onPressed: () => showPlayModesSheet(context), child: const Text('open')),
          ),
        ),
        overrides: [
          waveFreshShareProvider.overrideWithValue(0.25),
          listeningContextProvider.overrideWithValue(
            const PlayerContext(
              ListeningContext(
                dayPart: DayPart.evening,
                hour: 21,
                dayType: DayType.workday,
                season: Season.autumn,
                dayOfYear: 302,
                weather: Weather.overcast,
                place: Place.home,
                output: AudioOutput.headphones,
              ),
              temperature: 6,
            ),
          ),
        ],
      );
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
      expect(find.text('Волна строится по трекам'), findsOneWidget);
      expect(find.text('по 3 вашим трекам'), findsOneWidget);
      expect(find.text('Учитывает: вечер, пасмурно, +6°, будний, дома, наушники.'), findsOneWidget);
      expect(find.text('привычное 75 · новое 25'), findsOneWidget);
      expect(find.text('Баланс подбирается сам по тому, что вы дослушиваете.'), findsOneWidget);
    });
  });

  for (final scale in [1.5, 2.0]) {
    testWidgets('sheets do not overflow at ${scale}x', (tester) async {
      for (final open in [showSpeedSheet, showSleepTimerSheet, showPlayModesSheet]) {
        await pumpSheet(tester, open, scale: scale);
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox());
      }
      playback.sleepTimer.startMinutes(10);
      await pumpSheet(tester, showSleepTimerSheet, scale: scale);
      expect(tester.takeException(), isNull);
      playback.sleepTimer.cancel();
    });
  }

  testWidgets('semantics: steppers, presets and segments are labelled', (tester) async {
    final handle = tester.ensureSemantics();
    await pumpSheet(tester, showSpeedSheet);
    expect(find.bySemanticsLabel('Быстрее на 0,05'), findsOneWidget);
    expect(find.bySemanticsLabel('Медленнее на 0,05'), findsOneWidget);
    expect(tester.getSemantics(find.text('Обычная')), isSemantics(isButton: true, isSelected: false));
    expect(tester.getSemantics(find.text('1,75×')), isSemantics(isButton: true));
    await tester.pumpWidget(const SizedBox());
    await pumpSheet(tester, showPlayModesSheet);
    expect(
      tester.getSemantics(find.text('Волна')),
      isSemantics(isSelected: true, isInMutuallyExclusiveGroup: true, isButton: true),
    );
    handle.dispose();
  });
}
