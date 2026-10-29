import 'package:flutter/material.dart' hide RepeatMode;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:oxwald_app/domain/providers.dart';
import 'package:oxwald_app/l10n/l10n.dart';
import 'package:oxwald_app/features/player/background/mood_providers.dart';
import 'package:oxwald_app/ui/theme/app_theme.dart';
import 'package:oxwald_core/oxwald_core.dart';
import 'package:oxwald_player/oxwald_player.dart';

import '../../fakes/fake_playback_facade.dart';

/// Demo track «Пепел над городом — Северный Свет», 4:47.
Track demoTrack({int id = 7, String title = 'Пепел над городом', String artist = 'Северный Свет'}) => Track(
  id: id,
  path: '/Music/$id.mp3',
  size: 1,
  mtime: 0,
  durationMs: 287000,
  title: title,
  artist: artist,
  addedAt: 0,
);

/// [FakePlaybackFacade] whose sleep timer runs on a [FakeClock].
class TestPlayback extends FakePlaybackFacade {
  TestPlayback({super.initial, DateTime? now}) : clock = FakeClock(now ?? DateTime(2026, 10, 29, 21));

  final FakeClock clock;

  @override
  // ignore: overridden_fields
  late final SleepTimerController sleepTimer = SleepTimerController(clock: clock);

  /// Replaces the snapshot keeping everything but the given fields.
  void update({Track? current, int? positionMs, SourceHint? sourceHint, QueueView? queue, bool clearHint = false}) {
    final s = snapshot;
    emit(
      PlaybackSnapshot(
        current: current ?? s.current,
        positionMs: positionMs ?? s.positionMs,
        durationMs: s.durationMs,
        playing: s.playing,
        repeat: s.repeat,
        order: s.order,
        source: s.source,
        speed: s.speed,
        keepPitch: s.keepPitch,
        rating: s.rating,
        sourceHint: clearHint ? null : (sourceHint ?? s.sourceHint),
        queue: queue ?? s.queue,
      ),
    );
  }
}

/// Snapshot of [demoTrack] playing at 1:47.
PlaybackSnapshot playingSnapshot({
  Track? track,
  RepeatMode repeat = RepeatMode.all,
  QueueOrder order = QueueOrder.sequential,
  QueueSourceMode source = QueueSourceMode.recommendations,
  double speed = 1.0,
  Rating rating = Rating.none,
  SourceHint? hint = SourceHint.newForYou,
  bool playing = true,
}) => PlaybackSnapshot(
  current: track ?? demoTrack(),
  positionMs: 107000,
  durationMs: 287000,
  playing: playing,
  repeat: repeat,
  order: order,
  source: source,
  speed: speed,
  rating: rating,
  sourceHint: hint,
);

/// Settings with the animated background switched off.
class StaticMoodSettings extends MoodBackgroundSettingsNotifier {
  @override
  MoodBackgroundSettings build() => const MoodBackgroundSettings(enabled: false);
}

/// Pumps [child] with [playback] bound, at phone size.
Future<void> pumpWithPlayback(
  WidgetTester tester,
  FakePlaybackFacade playback,
  Widget child, {
  List<Override> overrides = const [],
  double textScale = 1.0,
  Size size = const Size(390, 844),
  Locale locale = const Locale('ru'),
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        playbackProvider.overrideWithValue(playback),
        // The ambient background ticks forever; keep pumpAndSettle working.
        moodBackgroundSettingsProvider.overrideWith(StaticMoodSettings.new),
        ...overrides,
      ],
      child: MaterialApp(
        theme: buildDarkTheme(),
        locale: locale,
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(textScale)),
          child: child!,
        ),
        home: child,
      ),
    ),
  );
  await tester.pump();
  await tester.pump();
}
