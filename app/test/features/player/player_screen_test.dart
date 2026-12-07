import 'package:flutter/material.dart' hide RepeatMode;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:oxwald_app/domain/providers.dart';
import 'package:oxwald_app/features/player/background/mood_providers.dart';
import 'package:oxwald_app/features/player/player_providers.dart';
import 'package:oxwald_app/features/player/player_screen.dart';
import 'package:oxwald_app/features/player/sheets/player_sheets.dart';
import 'package:oxwald_app/features/player/widgets/swipeable_cover.dart';
import 'package:oxwald_app/l10n/l10n.dart';
import 'package:oxwald_app/ui/theme/app_theme.dart';
import 'package:oxwald_app/ui/widgets/app_bottom_sheet.dart';
import 'package:oxwald_core/oxwald_core.dart';
import 'package:oxwald_player/oxwald_player.dart';

import '../../helpers.dart';
import 'player_test_utils.dart';

const _context = PlayerContext(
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
);

void main() {
  late TestPlayback playback;

  setUp(() {
    playback = TestPlayback(initial: playingSnapshot());
    playback.queue.setQueue([for (var i = 1; i <= 5; i++) QueueTrack(i)], sourceLabel: 'Все треки');
    playback.queue.setSeeds([1, 2, 3]);
  });

  tearDown(() => playback.sleepTimer.cancel());

  Future<void> pump(WidgetTester tester, {Widget? screen, double scale = 1}) => pumpWithPlayback(
    tester,
    playback,
    screen ?? const PlayerScreen(),
    textScale: scale,
    overrides: [
      listeningContextProvider.overrideWithValue(_context),
      currentMoodLabelProvider.overrideWithValue('тёмное · эпичное'),
    ],
  );

  testWidgets('renders the 06 layout', (tester) async {
    await pump(tester);
    expect(find.text('ВОЛНА'), findsOneWidget);
    expect(find.text('по 3 вашим трекам'), findsOneWidget);
    expect(find.text('Вечер'), findsOneWidget);
    expect(find.text('Пасмурно, +6°'), findsOneWidget);
    expect(find.text('Будний'), findsOneWidget);
    expect(find.text('Пепел над городом'), findsOneWidget);
    expect(find.text('Северный Свет'), findsOneWidget);
    expect(find.text('Новое для вас'), findsOneWidget);
    expect(find.text('тёмное · эпичное'), findsOneWidget);
    expect(find.text('1:47'), findsOneWidget);
    expect(find.text('−3:00'), findsOneWidget);
    expect(find.text('1,0×'), findsOneWidget);
    for (final l in ['скорость', 'таймер', 'волна', 'очередь']) {
      expect(find.text(l), findsOneWidget);
    }
    expect(find.byIcon(Icons.pause_rounded), findsOneWidget);
    // The cover takes the height left over by the fixed rows (≤ 310), so the page never scrolls.
    expect(tester.getSize(find.byType(SwipeableCover)).width, inInclusiveRange(240, 310));
    expect(tester.takeException(), isNull);
  });

  testWidgets('normal source shows «ИГРАЕТ ИЗ», no chips/mood when null, long-not-heard hint', (tester) async {
    playback.emit(playingSnapshot(source: QueueSourceMode.normal, hint: SourceHint.longNotHeard));
    await pumpWithPlayback(tester, playback, const PlayerScreen());
    expect(find.text('ИГРАЕТ ИЗ'), findsOneWidget);
    expect(find.text('Все треки'), findsOneWidget);
    expect(find.byKey(const ValueKey('playerContextChips')), findsNothing);
    expect(find.text('Давно не слушали'), findsOneWidget);
    expect(find.text('тёмное · эпичное'), findsNothing);
  });

  testWidgets('without track shows the empty state; collapse pops', (tester) async {
    playback.emit(const PlaybackSnapshot());
    await pumpWithPlayback(tester, playback, const _Launcher());
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    expect(find.text('Ничего не играет'), findsOneWidget);
    await tester.tap(findIconButton('Свернуть'));
    await tester.pumpAndSettle();
    expect(find.byType(PlayerScreen), findsNothing);
  });

  testWidgets('transport controls call the facade', (tester) async {
    await pump(tester);
    await tester.tap(find.byKey(const ValueKey('playerPlayPause')));
    await tester.pump();
    expect(playback.methods.last, 'playPause');
    expect(find.byIcon(Icons.play_arrow_rounded), findsOneWidget);
    await tester.tap(findIconButton('Следующий'));
    await tester.tap(findIconButton('Предыдущий'));
    expect(playback.methods.sublist(playback.methods.length - 2), ['next', 'previous']);

    await tester.tap(findIconButton('Перемешать'));
    await tester.pump();
    expect(playback.lastOf('setOrder')!.args['order'], QueueOrder.shuffle);
    await tester.tap(findIconButton('Перемешать'));
    await tester.pump();
    expect(playback.lastOf('setOrder')!.args['order'], QueueOrder.sequential);
  });

  testWidgets('repeat cycles all → one → off → all', (tester) async {
    await pump(tester);
    final seen = <RepeatMode>[];
    for (final label in ['Повтор: все', 'Повтор: один', 'Повтор: выкл']) {
      await tester.tap(findIconButton(label));
      await tester.pump();
      seen.add(playback.lastOf('setRepeat')!.args['mode']! as RepeatMode);
    }
    expect(seen, [RepeatMode.one, RepeatMode.off, RepeatMode.all]);
    expect(find.byIcon(Icons.repeat_rounded), findsOneWidget);
  });

  testWidgets('like / dislike toggle the rating', (tester) async {
    await pump(tester);
    await tester.tap(findIconButton('Лайк'));
    await tester.pump();
    expect(playback.lastOf('rateCurrent')!.args['rating'], Rating.like);
    expect(find.byIcon(Icons.favorite_rounded), findsOneWidget);
    await tester.tap(findIconButton('Лайк'));
    await tester.pump();
    expect(playback.lastOf('rateCurrent')!.args['rating'], Rating.none);
    await tester.tap(findIconButton('Дизлайк'));
    await tester.pump();
    expect(playback.lastOf('rateCurrent')!.args['rating'], Rating.dislike);
    expect(find.byIcon(Icons.thumb_down_alt_rounded), findsOneWidget);
  });

  testWidgets('title tap opens the artist (stub callback)', (tester) async {
    Object? opened;
    await pump(tester, screen: PlayerScreen(onOpenArtist: (t) => opened = t));
    await tester.tap(find.byKey(const ValueKey('playerTitle')));
    expect(opened, playback.snapshot.current);
  });

  testWidgets('waveform drag and tap seek', (tester) async {
    await pump(tester);
    final bar = find.byKey(const ValueKey('waveformSeekBar'));
    final rect = tester.getRect(bar);
    final gesture = await tester.startGesture(rect.centerLeft + const Offset(10, 0));
    await gesture.moveBy(const Offset(30, 0));
    await gesture.moveTo(rect.center);
    await tester.pump();
    // Preview while dragging, no seek yet.
    expect(find.text('2:23'), findsOneWidget);
    expect(playback.callsOf('seekTo'), isEmpty);
    await gesture.up();
    await tester.pump();
    expect(playback.lastOf('seekTo')!.args['positionMs'], closeTo(143500, 1000));

    await tester.tapAt(rect.centerRight - const Offset(1, 0));
    await tester.pump();
    expect(playback.lastOf('seekTo')!.args['positionMs'], greaterThan(280000));
  });

  testWidgets('cover swipe left → next, right → previous, short drag → nothing', (tester) async {
    await pump(tester);
    final cover = find.byKey(const ValueKey('playerCover'));
    await tester.drag(cover, const Offset(-150, 0));
    await tester.pumpAndSettle();
    expect(playback.methods.last, 'next');
    playback.update(current: demoTrack(id: 8, title: 'Высота'));
    await tester.pump();
    await tester.pumpAndSettle();
    expect(find.text('Высота'), findsOneWidget);

    await tester.drag(cover, const Offset(150, 0));
    await tester.pumpAndSettle();
    expect(playback.methods.last, 'previous');

    final before = playback.calls.length;
    await tester.drag(cover, const Offset(30, 0));
    await tester.pumpAndSettle();
    expect(playback.calls.length, before);
  });

  testWidgets('swipe down closes the player', (tester) async {
    await pumpWithPlayback(tester, playback, const _Launcher());
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    expect(find.byType(PlayerScreen), findsOneWidget);
    await tester.drag(find.text('Северный Свет'), const Offset(0, 300));
    await tester.pumpAndSettle();
    expect(find.byType(PlayerScreen), findsNothing);
  });

  testWidgets('dock: wave toggles source, speed/timer open sheets', (tester) async {
    await pump(tester);
    await tester.tap(find.text('волна'));
    await tester.pump();
    expect(playback.lastOf('setSourceMode')!.args['mode'], QueueSourceMode.normal);
    await tester.tap(find.text('волна'));
    await tester.pump();
    expect(playback.lastOf('setSourceMode')!.args['mode'], QueueSourceMode.recommendations);

    await tester.tap(find.text('скорость'));
    await tester.pumpAndSettle();
    expect(find.byType(SpeedSheet), findsOneWidget);
    await tester.tapAt(const Offset(195, 40));
    await tester.pumpAndSettle();
    await tester.tap(find.text('таймер'));
    await tester.pumpAndSettle();
    expect(find.byType(SleepTimerSheet), findsOneWidget);
  });

  testWidgets('dock timer shows the remaining time and tracks', (tester) async {
    await pump(tester);
    playback.sleepTimer.startMinutes(30);
    await tester.pump();
    expect(find.text('30:00'), findsOneWidget);
    playback.clock.advance(const Duration(minutes: 1, seconds: 2));
    await tester.pump(const Duration(seconds: 1));
    expect(find.text('28:58'), findsOneWidget);
    playback.sleepTimer.start(const SleepAfterTracks(3));
    await tester.pump();
    expect(find.text('3 тр.'), findsOneWidget);
    playback.sleepTimer.start(const SleepAtEndOfTrack());
    await tester.pump();
    expect(find.text('конец'), findsOneWidget);
    playback.sleepTimer.cancel();
    await tester.pump();
    expect(find.byIcon(Icons.bedtime_outlined), findsOneWidget);
  });

  testWidgets('menu opens modes, speed and timer sheets; long-press repeat opens modes', (tester) async {
    await pump(tester);
    for (final (label, type) in [
      ('Воспроизведение', PlayModesSheet),
      ('Скорость воспроизведения', SpeedSheet),
      ('Таймер сна', SleepTimerSheet),
    ]) {
      await tester.tap(findIconButton('Меню трека'));
      await tester.pumpAndSettle();
      await tester.tap(find.text(label));
      await tester.pumpAndSettle();
      expect(find.byType(type), findsOneWidget);
      await tester.tapAt(const Offset(195, 20));
      await tester.pumpAndSettle();
    }
    await tester.tap(findIconButton('Меню трека'));
    await tester.pumpAndSettle();
    await tester.tapAt(const Offset(195, 20));
    await tester.pumpAndSettle();
    expect(find.byType(AppBottomSheet), findsNothing);

    await tester.longPress(findIconButton('Повтор: все'));
    await tester.pumpAndSettle();
    expect(find.byType(PlayModesSheet), findsOneWidget);
  });

  testWidgets('queue: callback, guarded router push', (tester) async {
    var opened = 0;
    await pump(tester, screen: PlayerScreen(onOpenQueue: () => opened++));
    await tester.tap(find.text('очередь'));
    expect(opened, 1);

    // No router: tap is a no-op.
    await pump(tester);
    await tester.tap(find.text('очередь'));
    await tester.pump();

    for (final withQueue in [false, true]) {
      final router = GoRouter(
        initialLocation: '/player',
        routes: [
          GoRoute(path: '/player', builder: (_, _) => const PlayerScreen()),
          if (withQueue) GoRoute(path: '/queue', builder: (_, _) => const Text('QUEUE')),
        ],
      );
      addTearDown(router.dispose);
      await tester.pumpWidget(
        ProviderScope(
          key: ValueKey(withQueue),
          overrides: [
            playbackProvider.overrideWithValue(playback),
            moodBackgroundSettingsProvider.overrideWith(StaticMoodSettings.new),
          ],
          child: MaterialApp.router(
            theme: buildDarkTheme(),
            locale: const Locale('ru'),
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            routerConfig: router,
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('очередь'));
      await tester.pumpAndSettle();
      expect(find.text('QUEUE'), withQueue ? findsOneWidget : findsNothing);
    }
  });

  testWidgets('semantics labels', (tester) async {
    final handle = tester.ensureSemantics();
    await pump(tester);
    for (final label in [
      'Свернуть',
      'Меню трека',
      'Лайк',
      'Дизлайк',
      'Перемешать',
      'Предыдущий',
      'Пауза',
      'Следующий',
    ]) {
      expect(find.bySemanticsLabel(label), findsWidgets, reason: label);
    }
    expect(find.bySemanticsLabel('Повтор: все'), findsOneWidget);
    final seek = tester.getSemantics(find.byKey(const ValueKey('waveformSeekBar')));
    expect(seek.label, 'Позиция в треке');
    expect(seek.value, '1:47');
    handle.dispose();
  });

  testWidgets('semantic seek actions move by 10 s', (tester) async {
    final handle = tester.ensureSemantics();
    await pump(tester);
    final seek = find.semantics.byLabel('Позиция в треке');
    tester.semantics.increase(seek);
    await tester.pump();
    expect(playback.lastOf('seekTo')!.args['positionMs'], 117000);
    await tester.pump();
    expect(find.text('1:57'), findsOneWidget);
    tester.semantics.decrease(seek);
    await tester.pump();
    expect(playback.lastOf('seekTo')!.args['positionMs'], 107000);
    handle.dispose();
  });

  for (final scale in [1.5, 2.0]) {
    testWidgets('no overflow at ${scale}x', (tester) async {
      playback.update(current: demoTrack(title: 'Очень длинное название трека, чтобы проверить перенос строк'));
      await pump(tester, scale: scale);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
      await pumpWithPlayback(tester, playback, const PlayerScreen(), textScale: scale, size: const Size(320, 568));
      expect(tester.takeException(), isNull);
    });
  }

  for (final size in phoneSizes) {
    testWidgets('fits ${size.width.toInt()}×${size.height.toInt()} without scrolling', (tester) async {
      playback.update(current: demoTrack(title: 'Очень длинное название трека, чтобы проверить перенос строк'));
      await pumpWithPlayback(
        tester,
        playback,
        const PlayerScreen(),
        size: size,
        overrides: [
          listeningContextProvider.overrideWithValue(_context),
          currentMoodLabelProvider.overrideWithValue('тёмное · эпичное'),
        ],
      );
      expectNothingScrolls(tester);
      expect(tester.getSize(find.byType(SwipeableCover)).width, greaterThanOrEqualTo(64));
      expect(tester.getRect(find.text('очередь')).bottom, lessThanOrEqualTo(size.height));
    });
  }

  testWidgets('large text may scroll and still closes on top overscroll', (tester) async {
    await pumpWithPlayback(tester, playback, const _Launcher(), textScale: 2.0, size: const Size(360, 640));
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    expect(find.byType(Scrollable), findsWidgets);
    final position = Scrollable.of(tester.element(find.byType(SwipeableCover))).position;
    expect(position.maxScrollExtent, greaterThan(0));
    expect(position.physics, isA<AlwaysScrollableScrollPhysics>());
    await tester.drag(find.text('Северный Свет'), const Offset(0, 400));
    await tester.pumpAndSettle();
    expect(find.byType(PlayerScreen), findsNothing);
  });

  testWidgets('English locale', (tester) async {
    await pumpWithPlayback(tester, playback, const PlayerScreen(), locale: const Locale('en'));
    expect(find.text('WAVE'), findsOneWidget);
    expect(find.text('1.0×'), findsOneWidget);
  });
}

class _Launcher extends StatelessWidget {
  const _Launcher();

  @override
  Widget build(BuildContext context) => Scaffold(
    body: Center(
      child: TextButton(
        onPressed: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const PlayerScreen())),
        child: const Text('open'),
      ),
    ),
  );
}
