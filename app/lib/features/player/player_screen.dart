import 'dart:math';

import 'package:flutter/material.dart' hide RepeatMode;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:oxwald_core/oxwald_core.dart';
import 'package:oxwald_player/oxwald_player.dart';

import '../../domain/lyrics.dart' show LyricsLookupStatus;
import '../../domain/providers.dart';
import '../../l10n/l10n.dart';
import '../lyrics/lyrics_providers.dart';
import '../lyrics/lyrics_screen.dart';
import '../../ui/theme/app_theme.dart';
import '../../ui/widgets/app_icon_button.dart';
import '../../ui/widgets/pills.dart';
import 'background/mood_providers.dart';
import 'player_format.dart';
import 'player_providers.dart';
import 'sheets/player_sheets.dart';
import 'widgets/control_dock.dart';
import 'widgets/mood_background.dart';
import 'widgets/swipeable_cover.dart';
import 'widgets/transport_controls.dart';
import 'widgets/waveform_seek_bar.dart';

/// Full-screen music player (§5.1, screen 06) at `/player`.
///
/// Reads [playbackSnapshotProvider]; every control goes through
/// [PlaybackFacade]. Swipe down (overscroll at the top) closes it.
class PlayerScreen extends ConsumerStatefulWidget {
  const PlayerScreen({super.key, this.onOpenArtist, this.onOpenQueue, this.onShakeToExtendChanged});

  /// Title tap (artist page is not built yet — stub).
  final ValueChanged<Track>? onOpenArtist;

  /// «очередь» in the dock; defaults to pushing [queueLocation] when routed.
  final VoidCallback? onOpenQueue;

  /// Forwarded to the sleep timer sheet's shake switch.
  final ValueChanged<bool>? onShakeToExtendChanged;

  /// Queue screen location (route may not exist yet).
  static const String queueLocation = '/queue';

  /// Downward overscroll that closes the player.
  static const double closeDistance = 100;

  @override
  ConsumerState<PlayerScreen> createState() => _PlayerScreenState();
}

class _PlayerScreenState extends ConsumerState<PlayerScreen> {
  double _pull = 0;
  bool _closing = false;

  PlaybackFacade get _facade => ref.read(playbackProvider);

  void _close() {
    if (_closing) return;
    _closing = true;
    Navigator.of(context).maybePop();
  }

  bool _onScroll(ScrollNotification n) {
    if (n is ScrollStartNotification) _pull = 0;
    if (n is OverscrollNotification && n.overscroll < 0) {
      _pull -= n.overscroll;
      if (_pull >= PlayerScreen.closeDistance) _close();
    }
    return false;
  }

  void _openQueue() {
    if (widget.onOpenQueue != null) return widget.onOpenQueue!();
    final router = GoRouter.maybeOf(context);
    if (router == null) return;
    if (router.configuration.findMatch(Uri.parse(PlayerScreen.queueLocation)).isEmpty) return;
    router.push<void>(PlayerScreen.queueLocation);
  }

  Future<void> _openMenu() async {
    final action = await showPlayerMenu(context);
    if (!mounted || action == null) return;
    switch (action) {
      case PlayerMenuAction.modes:
        await showPlayModesSheet(context);
      case PlayerMenuAction.speed:
        await showSpeedSheet(context);
      case PlayerMenuAction.timer:
        await _openTimer();
    }
  }

  /// Lyrics button: opens screen 13 when lyrics exist, else «Найти текст онлайн» when a lookup is allowed.
  Widget? _lyricsEntry(AppLocalizations l10n) {
    final lookup = ref.watch(currentLyricsProvider);
    if (lookup.isLoading) return null;
    final has = lookup.value?.result != null;
    if (!has && !(ref.watch(lyricsOnlineAllowedProvider).value ?? false)) return null;
    return AppIconButton(
      key: const ValueKey('playerLyrics'),
      icon: has ? Icons.lyrics_outlined : Icons.search_rounded,
      semanticLabel: has ? l10n.lyricsOpen : l10n.lyricsFindOnline,
      onPressed: () async {
        if (!has) {
          final found = await ref.read(currentLyricsProvider.notifier).findOnline();
          if (!mounted) return;
          if (found?.result == null) {
            ScaffoldMessenger.maybeOf(context)?.showSnackBar(
              SnackBar(
                content: Text(found?.status == LyricsLookupStatus.failed ? l10n.lyricsOffline : l10n.lyricsNotFound),
              ),
            );
            return;
          }
        }
        if (!mounted) return;
        await GoRouter.maybeOf(context)?.push<void>(LyricsScreen.location);
      },
    );
  }

  Future<void> _openTimer() => showSleepTimerSheet(context, onShakeToExtendChanged: widget.onShakeToExtendChanged);

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final snap = ref.watch(playbackSnapshotProvider).value;
    final track = snap?.current;
    final settings = ref.watch(moodBackgroundSettingsProvider);
    return Scaffold(
      backgroundColor: t.bgPlayer,
      body: MoodBackground(
        palette: ref.watch(currentMoodPaletteProvider),
        intensity: settings.intensity,
        animate: settings.enabled,
        child: SafeArea(
          child: NotificationListener<ScrollNotification>(
            onNotification: _onScroll,
            child: CustomScrollView(
              physics: const AlwaysScrollableScrollPhysics(parent: ClampingScrollPhysics()),
              slivers: [
                SliverFillRemaining(
                  hasScrollBody: false,
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(
                      AppSpacing.gutter,
                      AppSpacing.s8,
                      AppSpacing.gutter,
                      AppSpacing.bottomSafe,
                    ),
                    child: snap == null || track == null ? _empty(context) : _body(context, snap, track),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _collapseButton(BuildContext context) => AppIconButton(
    icon: Icons.keyboard_arrow_down_rounded,
    semanticLabel: context.l10n.playerCollapse,
    onPressed: _close,
  );

  Widget _empty(BuildContext context) {
    final t = context.tokens;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Align(alignment: AlignmentDirectional.centerStart, child: _collapseButton(context)),
        const Spacer(),
        Text(
          context.l10n.miniPlayerNothing,
          textAlign: TextAlign.center,
          style: AppTypography.sectionTitle.copyWith(color: t.textSecondary),
        ),
        const Spacer(),
      ],
    );
  }

  Widget _body(BuildContext context, PlaybackSnapshot s, Track track) {
    final t = context.tokens;
    final l10n = context.l10n;
    final facade = _facade;
    final size = MediaQuery.sizeOf(context);
    final coverSize = max(120.0, min(310.0, min(size.width - 2 * AppSpacing.gutter, size.height * 0.42)));
    final chips = ref.watch(listeningContextProvider)?.chips(l10n) ?? const <String>[];
    final mood = ref.watch(currentMoodLabelProvider);
    final timer = ref.watch(sleepTimerStateProvider).value ?? facade.sleepTimer.state;
    final duration = s.durationMs > 0 ? s.durationMs : track.durationMs;
    final (overline, sourceLine) = _sourceLabel(s, facade.queue.state, l10n);
    final wave = s.source == QueueSourceMode.recommendations;
    final hint = switch (s.sourceHint) {
      SourceHint.newForYou => l10n.commonNewForYou,
      SourceHint.longNotHeard => l10n.playerLongNotHeard,
      null => null,
    };

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Header: collapse · source · menu.
        Row(
          children: [
            _collapseButton(context),
            Expanded(
              child: Semantics(
                header: true,
                child: Column(
                  children: [
                    if (overline != null)
                      Text(
                        overline,
                        textAlign: TextAlign.center,
                        style: AppTypography.badge.copyWith(color: t.textPlayerSecondary, letterSpacing: 0.6),
                      ),
                    if (sourceLine != null)
                      Text(
                        sourceLine,
                        textAlign: TextAlign.center,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: AppTypography.meta.copyWith(color: t.textPrimary).withWeight(600),
                      ),
                  ],
                ),
              ),
            ),
            ?_lyricsEntry(l10n),
            AppIconButton(icon: Icons.more_horiz_rounded, semanticLabel: l10n.playerTrackMenu, onPressed: _openMenu),
          ],
        ),
        if (chips.isNotEmpty) ...[
          const SizedBox(height: AppSpacing.s6),
          Wrap(
            key: const ValueKey('playerContextChips'),
            alignment: WrapAlignment.center,
            spacing: AppSpacing.s6,
            runSpacing: AppSpacing.s6,
            children: [for (final c in chips) _ContextChip(label: c)],
          ),
        ],
        const SizedBox(height: AppSpacing.s22),
        Center(
          child: SwipeableCover(
            trackKey: track.id,
            size: coverSize,
            seed: '${track.id}',
            coverRef: track.coverRef,
            audioPath: track.path,
            onNext: facade.next,
            onPrevious: facade.previous,
          ),
        ),
        const SizedBox(height: AppSpacing.s24),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Semantics(
                    button: true,
                    hint: l10n.playerOpenArtist,
                    child: GestureDetector(
                      key: const ValueKey('playerTitle'),
                      onTap: () => widget.onOpenArtist?.call(track),
                      child: Text(
                        track.title,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: AppTypography.playerTitle.copyWith(color: t.textPrimary),
                      ),
                    ),
                  ),
                  if (track.displayArtist.isNotEmpty) ...[
                    const SizedBox(height: AppSpacing.s2),
                    Text(
                      track.displayArtist,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppTypography.body.copyWith(color: t.textPlayerSecondary),
                    ),
                  ],
                ],
              ),
            ),
            Semantics(
              selected: s.rating == Rating.dislike,
              child: AppIconButton(
                icon: s.rating == Rating.dislike ? Icons.thumb_down_alt_rounded : Icons.thumb_down_alt_outlined,
                semanticLabel: l10n.playerDislike,
                iconSize: AppSizes.iconM,
                color: t.textPlayerSecondary,
                onPressed: () => facade.rateCurrent(s.rating.toggle(Rating.dislike)),
              ),
            ),
            Semantics(
              selected: s.rating == Rating.like,
              child: AppIconButton(
                icon: s.rating == Rating.like ? Icons.favorite_rounded : Icons.favorite_border_rounded,
                semanticLabel: l10n.playerLike,
                iconSize: AppSizes.iconM,
                color: s.rating == Rating.like ? t.like : t.textPlayerSecondary,
                onPressed: () => facade.rateCurrent(s.rating.toggle(Rating.like)),
              ),
            ),
          ],
        ),
        if (hint != null || mood != null) ...[
          const SizedBox(height: AppSpacing.s8),
          Wrap(
            spacing: AppSpacing.s6,
            runSpacing: AppSpacing.s6,
            children: [
              if (hint != null)
                AppBadge(
                  label: hint,
                  variant: s.sourceHint == SourceHint.newForYou ? AppBadgeVariant.newItem : AppBadgeVariant.glass,
                ),
              if (mood != null) AppBadge(label: mood, variant: AppBadgeVariant.mood),
            ],
          ),
        ],
        const SizedBox(height: AppSpacing.s18),
        WaveformSeekBar(seed: track.id, positionMs: s.positionMs, durationMs: duration, onSeek: facade.seekTo),
        const SizedBox(height: AppSpacing.s14),
        TransportControls(
          playing: s.playing,
          shuffle: s.order == QueueOrder.shuffle,
          repeat: s.repeat,
          onPlayPause: facade.playPause,
          onPrevious: facade.previous,
          onNext: facade.next,
          onToggleShuffle: () =>
              facade.setOrder(s.order == QueueOrder.shuffle ? QueueOrder.sequential : QueueOrder.shuffle),
          onCycleRepeat: () => facade.setRepeat(nextRepeatMode(s.repeat)),
          onOpenModes: () => showPlayModesSheet(context),
        ),
        const Spacer(),
        const SizedBox(height: AppSpacing.s18),
        ControlDock(
          items: [
            ControlDockItem(
              label: l10n.playerDockSpeed,
              value: l10n.speedLabel(s.speed),
              onTap: () => showSpeedSheet(context),
            ),
            ControlDockItem(
              label: l10n.playerDockTimer,
              value: _timerValue(timer, l10n),
              icon: Icons.bedtime_outlined,
              highlighted: timer.active,
              onTap: _openTimer,
            ),
            ControlDockItem(
              label: l10n.playerDockWave,
              icon: Icons.auto_awesome_outlined,
              highlighted: wave,
              onTap: () => facade.setSourceMode(wave ? QueueSourceMode.normal : QueueSourceMode.recommendations),
            ),
            ControlDockItem(label: l10n.playerDockQueue, icon: Icons.queue_music_rounded, onTap: _openQueue),
          ],
        ),
      ],
    );
  }

  static (String?, String?) _sourceLabel(PlaybackSnapshot s, QueueState q, AppLocalizations l10n) {
    if (s.source == QueueSourceMode.recommendations) {
      return (l10n.playerWaveOverline, q.seeds.isEmpty ? null : l10n.playerWaveSource(q.seeds.length));
    }
    final label = q.sourceLabel;
    return label == null || label.isEmpty ? (null, null) : (l10n.playerPlayingFrom, label);
  }

  /// Dock value of the timer cell; null shows the moon icon.
  static String? _timerValue(SleepTimerState timer, AppLocalizations l10n) {
    if (!timer.active) return null;
    final remaining = timer.remaining;
    if (remaining != null) return formatDuration(remaining.inMilliseconds);
    if (timer.mode is SleepAtEndOfTrack) return l10n.playerDockTimerEnd;
    return l10n.playerDockTimerTracks(timer.tracksRemaining ?? 0);
  }
}

/// 26h `glass` pill with 12px text (DESIGN #37).
class _ContextChip extends StatelessWidget {
  const _ContextChip({required this.label});

  final String label;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return Container(
      constraints: const BoxConstraints(minHeight: 26),
      padding: const EdgeInsets.symmetric(horizontal: AppSpacing.s10, vertical: AppSpacing.s4),
      decoration: BoxDecoration(color: t.glass, borderRadius: AppRadii.pill),
      child: Text(label, style: AppTypography.small.copyWith(color: t.textGlassChip)),
    );
  }
}
