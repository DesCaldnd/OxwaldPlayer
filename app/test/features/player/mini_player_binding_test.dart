import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:oxwald_app/domain/providers.dart';
import 'package:oxwald_app/features/player/mini_player_binding.dart';
import 'package:oxwald_app/l10n/l10n.dart';
import 'package:oxwald_app/state/now_playing.dart';
import 'package:oxwald_app/ui/theme/app_theme.dart';
import 'package:oxwald_app/ui/widgets/mini_player.dart';
import 'package:oxwald_player/oxwald_player.dart';

import '../../helpers.dart';
import 'player_test_utils.dart';

QueueView _queue({required bool hidden, bool manualNext = false}) {
  final q = QueueController()..setQueue([for (var i = 1; i <= 4; i++) QueueTrack(i)]);
  if (manualNext) q.playNext([const QueueTrack(9)]);
  q.setHidden(hidden);
  return q.view;
}

void main() {
  late AppLocalizations ru;
  setUpAll(() async => ru = await loadL10n('ru'));

  group('miniPlayerViewModelFrom', () {
    test('null without a track', () {
      expect(miniPlayerViewModelFrom(const PlaybackSnapshot(), ru), isNull);
    });

    test('title, artist · hint, progress, playing', () {
      final vm = miniPlayerViewModelFrom(playingSnapshot(), ru, nextTitle: 'Высота')!;
      expect(vm.title, 'Пепел над городом');
      expect(vm.subtitle, 'Северный Свет · Новое для вас');
      expect(vm.isPlaying, isTrue);
      expect(vm.progress, closeTo(107 / 287, 1e-9));
      expect(vm.coverSeed, '7');
      expect(vm.nextTitle, 'Высота');
      expect(vm.hideNextTrack, isFalse);
    });

    test('subtitle variants and duration fallback', () {
      final noArtist = demoTrack(artist: '');
      expect(
        miniPlayerViewModelFrom(PlaybackSnapshot(current: noArtist, sourceHint: SourceHint.longNotHeard), ru)!.subtitle,
        'Давно не слушали',
      );
      expect(miniPlayerViewModelFrom(PlaybackSnapshot(current: noArtist), ru)!.subtitle, isNull);
      final s = PlaybackSnapshot(current: demoTrack(), positionMs: 287000 * 2);
      final vm = miniPlayerViewModelFrom(s, ru)!;
      expect(vm.subtitle, 'Северный Свет');
      expect(vm.progress, 1.0);
      final zero = PlaybackSnapshot(current: demoTrack().copyWith(durationMs: 0));
      expect(miniPlayerViewModelFrom(zero, ru)!.progress, 0);
    });

    test('concealed queue hides the next track unless it is manual', () {
      PlaybackSnapshot snap(QueueView q) => PlaybackSnapshot(current: demoTrack(), queue: q);
      final hidden = miniPlayerViewModelFrom(snap(_queue(hidden: true)), ru, nextTitle: 'Secret')!;
      expect(hidden.hideNextTrack, isTrue);
      expect(hidden.nextTitle, isNull);
      final manual = miniPlayerViewModelFrom(snap(_queue(hidden: true, manualNext: true)), ru, nextTitle: 'Mine')!;
      expect(manual.hideNextTrack, isFalse);
      expect(manual.nextTitle, 'Mine');
      expect(miniPlayerViewModelFrom(snap(_queue(hidden: false)), ru)!.hideNextTrack, isFalse);
    });
  });

  group('provider', () {
    test('derives from playback snapshots', () async {
      final playback = TestPlayback(initial: playingSnapshot());
      final c = ProviderContainer(overrides: [playbackProvider.overrideWithValue(playback)]);
      addTearDown(c.dispose);
      final sub = c.listen(miniPlayerViewModelProvider(ru), (_, _) {});
      await Future<void>.delayed(Duration.zero);
      expect(sub.read()!.title, 'Пепел над городом');
      playback.update(current: demoTrack(id: 8, title: 'Высота'));
      await Future<void>.delayed(Duration.zero);
      expect(sub.read()!.title, 'Высота');
      playback.emit(const PlaybackSnapshot());
      await Future<void>.delayed(Duration.zero);
      expect(sub.read(), isNull);
    });

    test('falls back to nowPlayingProvider while no facade is bound', () async {
      final c = ProviderContainer();
      addTearDown(c.dispose);
      final sub = c.listen(miniPlayerViewModelProvider(ru), (_, _) {});
      await Future<void>.delayed(Duration.zero);
      expect(sub.read(), isNull);
      c.read(nowPlayingProvider.notifier).show(const MiniPlayerViewModel(title: 'Manual'));
      await Future<void>.delayed(Duration.zero);
      expect(sub.read()!.title, 'Manual');
    });
  });

  testWidgets('actions go to the facade when bound, else to nowPlaying', (tester) async {
    final playback = TestPlayback(initial: playingSnapshot());
    late WidgetRef bound;
    await pumpWithPlayback(
      tester,
      playback,
      Consumer(
        builder: (context, ref, _) {
          bound = ref;
          ref.watch(miniPlayerViewModelProvider(context.l10n));
          return const SizedBox();
        },
      ),
    );
    miniPlayerPlayPause(bound);
    miniPlayerNext(bound);
    expect(playback.methods, ['playPause', 'next']);

    late WidgetRef unbound;
    final container = ProviderContainer();
    addTearDown(container.dispose);
    container.read(nowPlayingProvider.notifier).show(const MiniPlayerViewModel(title: 'Manual', isPlaying: true));
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(
          theme: buildDarkTheme(),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: Consumer(
            builder: (context, ref, _) {
              unbound = ref;
              ref.watch(miniPlayerViewModelProvider(context.l10n));
              return const SizedBox();
            },
          ),
        ),
      ),
    );
    await tester.pump();
    miniPlayerPlayPause(unbound);
    miniPlayerNext(unbound);
    expect(container.read(nowPlayingProvider)!.isPlaying, isFalse);
  });
}
