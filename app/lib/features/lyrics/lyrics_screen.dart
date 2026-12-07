import 'package:flutter/material.dart' hide RepeatMode;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../domain/lyrics.dart';
import '../../domain/providers.dart';
import '../../l10n/l10n.dart';
import '../../ui/theme/app_theme.dart';
import '../../ui/widgets/app_icon_button.dart';
import '../../ui/widgets/cover_art.dart';
import '../../ui/widgets/track_cover.dart';
import '../../ui/widgets/pills.dart';
import '../player/player_providers.dart';
import 'logic/lrc.dart';
import 'lyrics_providers.dart';

/// Lyrics (§5.5, screen 13) at [location]: synced lines auto-scroll and seek on tap; plain text scrolls.
class LyricsScreen extends ConsumerWidget {
  const LyricsScreen({super.key});

  static const String location = '/lyrics';

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = context.tokens;
    final l10n = context.l10n;
    final snap = ref.watch(playbackSnapshotProvider).value;
    final track = snap?.current;
    final lookup = ref.watch(currentLyricsProvider);
    final result = lookup.value?.result;
    final facade = ref.read(playbackProvider);

    void close() => Navigator.of(context).maybePop();

    Widget content;
    if (lookup.isLoading) {
      content = Center(
        child: Text(l10n.lyricsSearching, style: AppTypography.body.copyWith(color: t.textSecondary)),
      );
    } else if (result == null) {
      final failed = lookup.value?.status == LyricsLookupStatus.failed;
      content = Center(
        child: Text(
          failed ? l10n.lyricsOffline : l10n.lyricsNotFound,
          key: const ValueKey('lyricsEmpty'),
          style: AppTypography.body.copyWith(color: t.textSecondary),
        ),
      );
    } else if (result.lyrics.isSynced) {
      content = SyncedLyricsView(
        lines: result.lyrics.synced!,
        positionMs: snap?.positionMs ?? 0,
        onSeek: facade.seekTo,
      );
    } else {
      content = PlainLyricsView(text: result.lyrics.displayText);
    }

    final duration = (snap?.durationMs ?? 0) > 0 ? snap!.durationMs : (track?.durationMs ?? 0);
    return Scaffold(
      backgroundColor: t.bgLyrics,
      body: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(AppSpacing.s8, AppSpacing.s8, AppSpacing.gutter, AppSpacing.s8),
              child: Row(
                children: [
                  AppIconButton(
                    icon: Icons.keyboard_arrow_down_rounded,
                    semanticLabel: l10n.lyricsCollapse,
                    onPressed: close,
                  ),
                  if (track == null)
                    const CoverArt(size: 44, radius: 10, seed: '0')
                  else
                    TrackCover(
                      size: 44,
                      radius: 10,
                      seed: '${track.id}',
                      coverRef: track.coverRef,
                      audioPath: track.path,
                    ),
                  const SizedBox(width: AppSpacing.s12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          track?.title ?? '',
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: AppTypography.listTitleStrong.copyWith(color: t.textPrimary),
                        ),
                        if (track != null && track.displayArtist.isNotEmpty)
                          Text(
                            track.displayArtist,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: AppTypography.meta.copyWith(color: t.textPlayerSecondary),
                          ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            Expanded(child: content),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: AppSpacing.gutter),
              child: Column(
                children: [
                  if (result != null)
                    Wrap(
                      alignment: WrapAlignment.spaceBetween,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      spacing: AppSpacing.s8,
                      runSpacing: AppSpacing.s6,
                      children: [
                        AppBadge(label: _sourceLabel(result, l10n), variant: AppBadgeVariant.glass),
                        if (result.lyrics.isSynced)
                          Text(l10n.lyricsTapHint, style: AppTypography.small.copyWith(color: t.textPlayerSecondary)),
                      ],
                    ),
                  const SizedBox(height: AppSpacing.s8),
                  _ProgressBar(positionMs: snap?.positionMs ?? 0, durationMs: duration, onSeek: facade.seekTo),
                  const SizedBox(height: AppSpacing.s8),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      AppIconButton(
                        icon: Icons.skip_previous_rounded,
                        semanticLabel: l10n.playerPrevious,
                        iconSize: 32,
                        width: 48,
                        height: 48,
                        onPressed: facade.previous,
                      ),
                      const SizedBox(width: AppSpacing.s24),
                      GestureDetector(
                        onTap: facade.playPause,
                        child: Semantics(
                          button: true,
                          label: (snap?.playing ?? false) ? l10n.playerPause : l10n.playerPlay,
                          child: Container(
                            width: 64,
                            height: 64,
                            decoration: BoxDecoration(color: t.textPrimary, shape: BoxShape.circle),
                            child: Icon(
                              (snap?.playing ?? false) ? Icons.pause_rounded : Icons.play_arrow_rounded,
                              color: t.bgLyrics,
                              size: 36,
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: AppSpacing.s24),
                      AppIconButton(
                        icon: Icons.skip_next_rounded,
                        semanticLabel: l10n.playerNext,
                        iconSize: 32,
                        width: 48,
                        height: 48,
                        onPressed: facade.next,
                      ),
                    ],
                  ),
                  const SizedBox(height: AppSpacing.s16),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  static String _sourceLabel(LyricsResult r, AppLocalizations l10n) => switch (r.source) {
    LyricsSource.embedded => l10n.lyricsSourceEmbedded,
    LyricsSource.sidecar => l10n.lyricsSourceFile,
    LyricsSource.lrclib => r.savedAsLrc ? l10n.lyricsSavedAs('LRCLIB') : 'LRCLIB',
  };
}

class _ProgressBar extends StatelessWidget {
  const _ProgressBar({required this.positionMs, required this.durationMs, required this.onSeek});

  final int positionMs;
  final int durationMs;
  final ValueChanged<int> onSeek;

  @override
  Widget build(BuildContext context) {
    final fraction = durationMs <= 0 ? 0.0 : (positionMs / durationMs).clamp(0.0, 1.0);
    return LayoutBuilder(
      builder: (context, c) => GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTapUp: durationMs <= 0 ? null : (d) => onSeek((d.localPosition.dx / c.maxWidth * durationMs).round()),
        child: SizedBox(
          height: 20,
          child: Center(
            child: ClipRRect(
              borderRadius: BorderRadius.circular(2),
              child: SizedBox(
                height: 4,
                child: Stack(
                  children: [
                    Positioned.fill(child: ColoredBox(color: Colors.white.withValues(alpha: 0.18))),
                    FractionallySizedBox(
                      widthFactor: fraction,
                      child: ColoredBox(color: context.tokens.textPrimary),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Scrollable time-synced lines; the current line is highlighted and kept in view.
class SyncedLyricsView extends StatefulWidget {
  const SyncedLyricsView({super.key, required this.lines, required this.positionMs, required this.onSeek});

  final List<LyricLine> lines;
  final int positionMs;
  final ValueChanged<int> onSeek;

  @override
  State<SyncedLyricsView> createState() => _SyncedLyricsViewState();
}

class _SyncedLyricsViewState extends State<SyncedLyricsView> {
  late List<GlobalKey> _keys = _makeKeys();
  int _current = -2;

  List<GlobalKey> _makeKeys() => List.generate(widget.lines.length, (_) => GlobalKey());

  @override
  void initState() {
    super.initState();
    _current = currentLineIndex(widget.lines, widget.positionMs);
    _scrollSoon(jump: true);
  }

  @override
  void didUpdateWidget(SyncedLyricsView old) {
    super.didUpdateWidget(old);
    if (!identical(old.lines, widget.lines)) {
      _keys = _makeKeys();
      _current = -2;
    }
    final idx = currentLineIndex(widget.lines, widget.positionMs);
    if (idx != _current) {
      final first = _current == -2;
      _current = idx;
      _scrollSoon(jump: first);
    }
  }

  void _scrollSoon({bool jump = false}) {
    if (_current < 0) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || _current < 0 || _current >= _keys.length) return;
      final ctx = _keys[_current].currentContext;
      if (ctx == null) return;
      final reduce = MediaQuery.maybeDisableAnimationsOf(context) ?? false;
      Scrollable.ensureVisible(
        ctx,
        alignment: 0.3,
        duration: jump || reduce ? Duration.zero : const Duration(milliseconds: 400),
        curve: Curves.easeOutCubic,
      );
    });
  }

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return SingleChildScrollView(
      key: const ValueKey('lyricsSynced'),
      padding: const EdgeInsets.fromLTRB(AppSpacing.gutter, AppSpacing.s16, AppSpacing.gutter, 120),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (var i = 0; i < widget.lines.length; i++)
            GestureDetector(
              key: _keys[i],
              behavior: HitTestBehavior.opaque,
              onTap: () => widget.onSeek(widget.lines[i].timeMs),
              child: Padding(
                padding: const EdgeInsets.only(bottom: 18),
                child: AnimatedDefaultTextStyle(
                  duration: const Duration(milliseconds: 250),
                  style: AppTypography.lyricLine.copyWith(
                    color: i == _current ? t.textPrimary : t.textPrimary.withValues(alpha: i < _current ? 0.35 : 0.5),
                  ),
                  child: Semantics(
                    selected: i == _current,
                    child: Text(widget.lines[i].text.isEmpty ? '♪' : widget.lines[i].text),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// Unsynced lyrics: scrollable text.
class PlainLyricsView extends StatelessWidget {
  const PlainLyricsView({super.key, required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      key: const ValueKey('lyricsPlain'),
      padding: EdgeInsets.fromLTRB(AppSpacing.gutter, AppSpacing.s16, AppSpacing.gutter, context.contentBottomPadding),
      child: SizedBox(
        width: double.infinity,
        child: Text(text, style: AppTypography.body.copyWith(color: context.tokens.textPrimary, height: 1.5)),
      ),
    );
  }
}
