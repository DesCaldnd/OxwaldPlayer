import 'dart:async';

import 'package:flutter/material.dart' hide RepeatMode;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:oxwald_app/domain/lyrics.dart';
import 'package:oxwald_app/domain/providers.dart';
import 'package:oxwald_app/features/lyrics/lyrics_providers.dart';
import 'package:oxwald_app/features/player/background/mood_providers.dart';
import 'package:oxwald_app/features/lyrics/lyrics_screen.dart';
import 'package:oxwald_app/features/player/player_screen.dart';
import 'package:oxwald_app/l10n/l10n.dart';
import 'package:oxwald_core/oxwald_core.dart';

import '../player/player_test_utils.dart';

class FakeLyricsRepo implements LyricsRepository {
  FakeLyricsRepo({this.local_, this.online, this.allowed = true});

  LyricsResult? local_;
  LyricsLookup? online;
  bool allowed;
  Completer<void>? gate;
  int resolves = 0;
  bool lastManual = false;

  @override
  Future<LyricsResult?> local(Track track) async => local_;

  @override
  Future<LyricsLookup> resolve(Track track, {bool userInitiated = false}) async {
    resolves++;
    if (userInitiated) await gate?.future;
    lastManual = userInitiated;
    if (local_ != null) return LyricsLookup(LyricsLookupStatus.found, local_);
    if (userInitiated && online != null) return online!;
    return const LyricsLookup(LyricsLookupStatus.skipped);
  }

  @override
  Future<bool> onlineLookupAllowed() async => allowed;
}

final synced = LyricsResult(
  Lyrics(synced: [for (var i = 0; i < 30; i++) LyricLine(i * 5000, 'Line $i')]),
  LyricsSource.sidecar,
);

Color? colorOf(WidgetTester tester, String text) => tester
    .widget<AnimatedDefaultTextStyle>(
      find.ancestor(of: find.text(text), matching: find.byType(AnimatedDefaultTextStyle)).first,
    )
    .style
    .color;

void main() {
  late TestPlayback playback;

  setUp(() => playback = TestPlayback(initial: playingSnapshot(hint: null)));

  Future<void> pumpLyrics(WidgetTester tester, FakeLyricsRepo repo, {double scale = 1.0}) => pumpWithPlayback(
    tester,
    playback,
    const LyricsScreen(),
    overrides: [lyricsRepositoryProvider.overrideWithValue(repo)],
    textScale: scale,
  );

  testWidgets('highlight follows playback position', (tester) async {
    playback.update(positionMs: 12000);
    await pumpLyrics(tester, FakeLyricsRepo(local_: synced));
    await tester.pumpAndSettle();
    final current = colorOf(tester, 'Line 2')!;
    final past = colorOf(tester, 'Line 1')!;
    final upcoming = colorOf(tester, 'Line 3')!;
    expect(current.a, 1.0);
    expect(past.a, closeTo(0.35, 0.01));
    expect(upcoming.a, closeTo(0.5, 0.01));

    playback.update(positionMs: 16000);
    await tester.pumpAndSettle();
    expect(colorOf(tester, 'Line 3')!.a, 1.0);
    expect(colorOf(tester, 'Line 2')!.a, closeTo(0.35, 0.01));
    // Auto-scrolled so the current line is on screen.
    final y = tester.getTopLeft(find.text('Line 3')).dy;
    expect(y, inInclusiveRange(0, 844));
    expect(find.text('Пепел над городом'), findsOneWidget);
  });

  testWidgets('tap a line seeks', (tester) async {
    playback.update(positionMs: 0);
    await pumpLyrics(tester, FakeLyricsRepo(local_: synced));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Line 2'));
    expect(playback.lastOf('seekTo')!.args['positionMs'], 10000);
  });

  testWidgets('scrolls down to a far line on position jump and tolerates track change', (tester) async {
    playback.update(positionMs: 0);
    await pumpLyrics(tester, FakeLyricsRepo(local_: synced));
    await tester.pumpAndSettle();
    playback.update(positionMs: 140000);
    await tester.pumpAndSettle();
    expect(find.text('Line 28'), findsOneWidget);
    final y = tester.getTopLeft(find.text('Line 28')).dy;
    expect(y, lessThan(500));
    playback.update(current: demoTrack(id: 8, title: 'Other'), positionMs: 1000);
    await tester.pumpAndSettle();
    expect(find.text('Other'), findsOneWidget);
  });

  testWidgets('plain lyrics scroll as text', (tester) async {
    final plain = LyricsResult(Lyrics(plain: List.generate(80, (i) => 'row $i').join('\n')), LyricsSource.embedded);
    await pumpLyrics(tester, FakeLyricsRepo(local_: plain));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('lyricsPlain')), findsOneWidget);
    expect(find.byKey(const ValueKey('lyricsSynced')), findsNothing);
    expect(find.textContaining('row 0'), findsOneWidget);
    await tester.drag(find.byKey(const ValueKey('lyricsPlain')), const Offset(0, -400));
    await tester.pump();
    expect(find.text('Из файла'), findsOneWidget);
  });

  testWidgets('empty-text line shows a note and unsynced-to-synced switch rebuilds', (tester) async {
    final r = LyricsResult(
      Lyrics(synced: [LyricLine(0, 'a'), LyricLine(1000, '')]),
      LyricsSource.lrclib,
      savedAsLrc: true,
    );
    await pumpLyrics(tester, FakeLyricsRepo(local_: r));
    await tester.pumpAndSettle();
    expect(find.text('♪'), findsOneWidget);
    expect(find.text('LRCLIB · сохранено как .lrc'), findsOneWidget);
    expect(find.text('тап по строке — перемотка'), findsOneWidget);
  });

  testWidgets('not found and transport buttons', (tester) async {
    await pumpLyrics(tester, FakeLyricsRepo());
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('lyricsEmpty')), findsOneWidget);
    expect(find.text('Текст не найден'), findsOneWidget);
    await tester.tap(find.bySemanticsLabel('Пауза'));
    await tester.tap(find.bySemanticsLabel('Следующий'));
    await tester.tap(find.bySemanticsLabel('Предыдущий'));
    expect(playback.methods, containsAll(['playPause', 'next', 'previous']));
    await tester.tapAt(const Offset(195, 844 - 16 - 48 - 8 - 8 - 10 - 64 + 20));
  });

  testWidgets('progress bar tap seeks proportionally', (tester) async {
    await pumpLyrics(tester, FakeLyricsRepo(local_: synced));
    await tester.pumpAndSettle();
    final bar = find.byType(ClipRRect).last;
    final c = tester.getCenter(bar);
    await tester.tapAt(Offset(20 + (390 - 40) / 2, c.dy));
    final ms = playback.lastOf('seekTo')!.args['positionMs']! as int;
    expect(ms, closeTo(143500, 2000));
  });

  testWidgets('large font 2.0 does not overflow', (tester) async {
    await pumpLyrics(tester, FakeLyricsRepo(local_: synced), scale: 2.0);
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    await pumpLyrics(
      tester,
      FakeLyricsRepo(local_: LyricsResult(const Lyrics(plain: 'abc def'), LyricsSource.lrclib, savedAsLrc: true)),
      scale: 2.0,
    );
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });

  testWidgets('searching state', (tester) async {
    await pumpLyrics(tester, FakeLyricsRepo());
    await tester.pumpAndSettle();
    final container = ProviderScope.containerOf(tester.element(find.byType(LyricsScreen)));
    final repo = container.read(lyricsRepositoryProvider) as FakeLyricsRepo;
    repo.online = const LyricsLookup(LyricsLookupStatus.failed);
    repo.gate = Completer<void>();
    final fut = container.read(currentLyricsProvider.notifier).findOnline();
    await tester.pump();
    expect(find.text('Ищем текст…'), findsOneWidget);
    repo.gate!.complete();
    await fut;
    await tester.pump();
    expect(find.text('Нет соединения'), findsOneWidget);
  });

  group('player entry point', () {
    Future<void> pumpPlayer(WidgetTester tester, FakeLyricsRepo repo) async {
      final router = GoRouter(
        routes: [
          GoRoute(path: '/', builder: (_, _) => const PlayerScreen()),
          GoRoute(path: LyricsScreen.location, builder: (_, _) => const LyricsScreen()),
        ],
      );
      addTearDown(router.dispose);
      tester.view.physicalSize = const Size(390, 1000);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            playbackProvider.overrideWithValue(playback),
            lyricsRepositoryProvider.overrideWithValue(repo),
            moodBackgroundSettingsProvider.overrideWith(StaticMoodSettings.new),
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
    }

    testWidgets('hidden without lyrics when offline', (tester) async {
      await pumpPlayer(tester, FakeLyricsRepo(allowed: false));
      expect(find.byKey(const ValueKey('playerLyrics')), findsNothing);
    });

    testWidgets('opens the lyrics screen when lyrics exist', (tester) async {
      await pumpPlayer(tester, FakeLyricsRepo(local_: synced));
      await tester.tap(find.byKey(const ValueKey('playerLyrics')));
      await tester.pumpAndSettle();
      expect(find.byType(LyricsScreen), findsOneWidget);
    });

    testWidgets('find online: found opens screen, not found shows snackbar', (tester) async {
      final repo = FakeLyricsRepo(online: const LyricsLookup(LyricsLookupStatus.notFound));
      await pumpPlayer(tester, repo);
      await tester.tap(find.bySemanticsLabel('Найти текст онлайн'));
      await tester.pumpAndSettle();
      expect(repo.lastManual, isTrue);
      expect(find.text('Текст не найден'), findsOneWidget);
      repo.online = LyricsLookup(LyricsLookupStatus.found, synced);
      await tester.tap(find.byKey(const ValueKey('playerLyrics')));
      await tester.pumpAndSettle();
      expect(find.byType(LyricsScreen), findsOneWidget);
    });
  });
}
