import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:oxwald_core/oxwald_core.dart';
import 'package:oxwald_library/oxwald_library.dart' show BookProgress;
import 'package:oxwald_player/oxwald_player.dart' show SleepAtEndOfTrack, SleepTimerState;

import '../../domain/providers.dart';
import '../../l10n/l10n.dart';
import '../../router/app_routes.dart';
import '../../ui/theme/app_theme.dart';
import '../../ui/widgets/app_icon_button.dart';
import '../../ui/widgets/track_cover.dart';
import '../player/player_format.dart';
import '../player/player_providers.dart';
import '../player/sheets/player_sheets.dart';
import '../player/widgets/control_dock.dart';
import '../player/widgets/fit_screen_body.dart';
import 'book_player_widgets.dart';
import 'book_sheets.dart';
import 'books_format.dart';
import 'books_providers.dart';

/// Audiobook player (§4.2, screen 15) at `/book/:id`: whole-book progress with chapter ticks,
/// chapter seek bar, −15/+30, chapter navigation, speed (per book), sleep timer, chapters and
/// bookmarks. No shuffle / repeat / wave controls: books always play in order.
class BookPlayerScreen extends ConsumerStatefulWidget {
  const BookPlayerScreen({super.key, required this.bookId});

  final int bookId;

  /// Route pattern registered in the app router.
  static const String routePath = '/book/:id';

  static String location(int bookId) => '/book/$bookId';

  /// «Предыдущая глава» restarts the current chapter when more than this has played.
  static const int restartChapterMs = 3000;

  @override
  ConsumerState<BookPlayerScreen> createState() => _BookPlayerScreenState();
}

class _BookPlayerScreenState extends ConsumerState<BookPlayerScreen> {
  BookPlayback get _books => ref.read(bookPlaybackProvider);
  PlaybackFacade get _facade => ref.read(playbackProvider);
  BookView? get _view => ref.read(bookViewProvider(widget.bookId));

  Future<void> _close() async {
    if (!await Navigator.of(context).maybePop() && mounted) {
      GoRouter.maybeOf(context)?.go(AppTab.books.path);
    }
  }

  /// Seeks the loaded book, or starts this book at [absMs].
  Future<void> _seek(int absMs) async {
    final v = _view;
    if (v == null) return;
    final abs = v.timeline.clamp(absMs);
    if (v.active) return _books.seekBook(abs);
    final cp = v.timeline.fromAbsolute(abs);
    await _books.playBook(v.bookId, fromChapter: cp.chapterIdx, positionMs: cp.msInChapter);
  }

  Future<void> _jumpToChapter(int idx) async {
    final v = _view;
    if (v == null) return;
    await _seek(v.timeline.chapterStartMs(idx.clamp(0, v.chapterCount - 1)));
  }

  Future<void> _playPause() async {
    final v = _view;
    if (v == null) return;
    if (v.active) return _facade.playPause();
    await _books.playBook(v.bookId);
  }

  Future<void> _skip(bool forward) async {
    final v = _view;
    if (v == null) return;
    if (v.active) return forward ? _books.skipForward() : _books.skipBack();
    await _seek(v.positionMs + 1000 * (forward ? v.skipForwardSec : -v.skipBackSec));
  }

  Future<void> _previousChapter() async {
    final v = _view;
    if (v == null) return;
    await _seek(_previousChapterMs(v));
  }

  /// Start of the current chapter, or of the previous one right after a chapter start.
  static int _previousChapterMs(BookView v) {
    final inChapter = v.positionMs - v.chapterStartMs;
    final idx = inChapter > BookPlayerScreen.restartChapterMs ? v.chapterIdx : v.chapterIdx - 1;
    return v.timeline.chapterStartMs(idx.clamp(0, v.chapterCount - 1));
  }

  /// Start of the next chapter (end of the book after the last one).
  static int _nextChapterMs(BookView v) =>
      v.chapterIdx + 1 < v.chapterCount ? v.timeline.chapterStartMs(v.chapterIdx + 1) : v.totalMs;

  static BookProgress _progressAt(BookView v, int absMs) =>
      BookProgress(positionMs: absMs, totalMs: v.totalMs, speed: v.speed);

  Future<void> _addBookmark() async {
    final v = _view;
    if (v == null) return;
    final position = v.positionMs;
    final note = await showAddBookmarkDialog(context);
    if (note == null) return;
    await ref.read(booksRepositoryProvider).addBookmark(v.bookId, position, note: note);
  }

  void _openBookmarks() => showBookmarksSheet(context, bookId: widget.bookId, onJump: _seek, onAdd: _addBookmark);

  void _openChapters() => showChaptersSheet(context, bookId: widget.bookId, onJump: _jumpToChapter);

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final item = ref.watch(bookItemProvider(widget.bookId));
    final view = ref.watch(bookViewProvider(widget.bookId));
    return Scaffold(
      backgroundColor: t.bgBook,
      body: SafeArea(
        child: FitScreenBody(
          onClose: _close,
          padding: const EdgeInsets.fromLTRB(
            AppSpacing.gutter,
            AppSpacing.s8,
            AppSpacing.gutter,
            AppSpacing.bottomSafe,
          ),
          builder: (context, fit) => view != null
              ? _body(context, view, fit: fit)
              : _empty(context, loading: !item.hasValue && !item.hasError),
        ),
      ),
    );
  }

  Widget _collapse(BuildContext context) => AppIconButton(
    icon: Icons.keyboard_arrow_down_rounded,
    semanticLabel: context.l10n.playerCollapse,
    onPressed: _close,
  );

  Widget _empty(BuildContext context, {required bool loading}) {
    final t = context.tokens;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Align(alignment: AlignmentDirectional.centerStart, child: _collapse(context)),
        const Spacer(),
        if (!loading)
          Text(
            context.l10n.bookPlayerNotFound,
            textAlign: TextAlign.center,
            style: AppTypography.sectionTitle.copyWith(color: t.textSecondary),
          ),
        const Spacer(),
      ],
    );
  }

  Widget _body(BuildContext context, BookView v, {required bool fit}) {
    final t = context.tokens;
    final l10n = context.l10n;
    final size = MediaQuery.sizeOf(context);
    final coverSize = max(96.0, min(240.0, min(size.width - 2 * AppSpacing.gutter, size.height * 0.3)));
    Widget cover(double side) => TrackCover(
      size: side,
      radius: AppRadii.r18,
      seed: 'book-${v.bookId}',
      coverRef: v.book.cover,
      audioPath: v.item.coverAudioPath ?? '',
      resolution: CoverSize.full,
    );
    final p = v.progress;
    final total = v.totalMs;
    final chapter = v.chapter;
    final chapterPos = v.positionMs - v.chapterStartMs;
    final chapterDur = v.chapterDurationMs;
    final timer = ref.watch(sleepTimerStateProvider).value ?? _facade.sleepTimer.state;
    final secondary = t.bookTextSecondary;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            _collapse(context),
            Expanded(
              child: Semantics(
                header: true,
                child: Text(
                  l10n.bookPlayerOverline,
                  textAlign: TextAlign.center,
                  style: AppTypography.overline.copyWith(color: secondary, letterSpacing: 0.6),
                ),
              ),
            ),
            AppIconButton(
              icon: Icons.bookmark_border_rounded,
              semanticLabel: l10n.bookPlayerBookmarks,
              onPressed: _openBookmarks,
            ),
          ],
        ),
        const SizedBox(height: AppSpacing.s16),
        if (fit)
          // The cover takes whatever height is left, so the page never needs to scroll.
          Expanded(
            child: LayoutBuilder(
              builder: (context, box) => Center(child: cover(max(0.0, min(240.0, min(box.maxWidth, box.maxHeight))))),
            ),
          )
        else
          Center(child: cover(coverSize)),
        const SizedBox(height: AppSpacing.s20),
        Text(
          v.book.title,
          key: const ValueKey('bookTitle'),
          textAlign: TextAlign.center,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: AppTypography.screenTitle.copyWith(color: t.textPrimary),
        ),
        if (v.book.author.isNotEmpty) ...[
          const SizedBox(height: AppSpacing.s2),
          Text(
            v.book.author,
            textAlign: TextAlign.center,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: AppTypography.meta.copyWith(color: secondary),
          ),
        ],
        if (chapter != null) ...[
          const SizedBox(height: AppSpacing.s4),
          Text(
            l10n.bookPlayerChapter(v.chapterIdx + 1, chapter.title),
            key: const ValueKey('bookChapterTitle'),
            textAlign: TextAlign.center,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: AppTypography.chip.copyWith(color: secondary),
          ),
        ],
        const SizedBox(height: AppSpacing.s16),
        // Whole-book card.
        DecoratedBox(
          decoration: BoxDecoration(color: t.bookCard, borderRadius: AppRadii.all(AppRadii.r16)),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(AppSpacing.s14, AppSpacing.s12, AppSpacing.s14, AppSpacing.s12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(l10n.bookPlayerWholeBook, style: AppTypography.meta.copyWith(color: t.textPrimary)),
                          Text(
                            l10n.booksChapterOf(v.chapterIdx + 1, v.chapterCount),
                            key: const ValueKey('bookChapterOf'),
                            style: AppTypography.small.copyWith(color: secondary),
                          ),
                        ],
                      ),
                    ),
                    Text(
                      l10n.commonPercent(p.percent),
                      key: const ValueKey('bookPercent'),
                      style: AppTypography.playerTitle.copyWith(color: t.amber),
                    ),
                  ],
                ),
                const SizedBox(height: AppSpacing.s4),
                BookSeekBar(
                  key: const ValueKey('bookSeekBar'),
                  fraction: p.fraction,
                  ticks: [
                    for (var i = 1; i < v.chapterCount; i++) total <= 0 ? 0 : v.timeline.chapterStartMs(i) / total,
                  ],
                  trackColor: t.glass,
                  semanticLabel: l10n.bookPlayerBookSeek,
                  semanticValue: l10n.bookProgressLine(p),
                  onSeek: (f) => _seek((f * total).round()),
                  increasedValue: l10n.bookProgressLine(_progressAt(v, _nextChapterMs(v))),
                  decreasedValue: l10n.bookProgressLine(_progressAt(v, _previousChapterMs(v))),
                  onIncrease: () => _seek(_nextChapterMs(v)),
                  onDecrease: () => _seek(_previousChapterMs(v)),
                ),
                Wrap(
                  alignment: WrapAlignment.spaceBetween,
                  spacing: AppSpacing.s8,
                  children: [
                    Text(
                      l10n.bookTime(v.positionMs),
                      key: const ValueKey('bookElapsed'),
                      style: AppTypography.small.copyWith(color: secondary),
                    ),
                    Text(
                      l10n.bookPlayerRemaining(p),
                      key: const ValueKey('bookRemaining'),
                      style: AppTypography.small.copyWith(color: secondary),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: AppSpacing.s12),
        BookSeekBar(
          key: const ValueKey('chapterSeekBar'),
          fraction: chapterDur <= 0 ? 0 : chapterPos / chapterDur,
          height: 4,
          thumb: true,
          fillColor: t.textPrimary,
          trackColor: t.glass,
          semanticLabel: l10n.bookPlayerChapterSeek,
          semanticValue: l10n.bookPlayerChapterElapsed(formatDuration(chapterPos)),
          onSeek: (f) => _seek(v.chapterStartMs + (f * chapterDur).round()),
          increasedValue: l10n.bookPlayerChapterElapsed(
            formatDuration((chapterPos + 1000 * v.skipForwardSec).clamp(0, chapterDur)),
          ),
          decreasedValue: l10n.bookPlayerChapterElapsed(
            formatDuration((chapterPos - 1000 * v.skipBackSec).clamp(0, chapterDur)),
          ),
          onIncrease: () => _skip(true),
          onDecrease: () => _skip(false),
        ),
        Row(
          children: [
            Expanded(
              child: Text(
                l10n.bookPlayerChapterElapsed(formatDuration(chapterPos)),
                style: AppTypography.small.copyWith(color: secondary),
              ),
            ),
            Text(l10n.remainingLabel(chapterDur - chapterPos), style: AppTypography.small.copyWith(color: secondary)),
          ],
        ),
        const SizedBox(height: AppSpacing.s14),
        BookTransportControls(
          playing: v.playing,
          skipBackSec: v.skipBackSec,
          skipForwardSec: v.skipForwardSec,
          onPlayPause: _playPause,
          onSkipBack: () => _skip(false),
          onSkipForward: () => _skip(true),
          onPreviousChapter: v.positionMs > 0 ? _previousChapter : null,
          onNextChapter: v.chapterIdx < v.chapterCount - 1 ? () => _jumpToChapter(v.chapterIdx + 1) : null,
        ),
        if (!fit) const Spacer(),
        const SizedBox(height: AppSpacing.s18),
        ControlDock(
          background: t.bookCard,
          items: [
            ControlDockItem(
              label: l10n.bookPlayerDockSpeed,
              value: l10n.speedLabel(v.speed),
              onTap: () => showSpeedSheet(context),
            ),
            ControlDockItem(
              label: l10n.bookPlayerDockTimer,
              value: _timerValue(timer, l10n),
              icon: Icons.bedtime_outlined,
              highlighted: timer.active,
              onTap: () => showSleepTimerSheet(context),
            ),
            ControlDockItem(label: l10n.bookPlayerDockChapters, value: '${v.chapterCount}', onTap: _openChapters),
            ControlDockItem(label: l10n.bookPlayerDockBookmark, value: '+', onTap: _addBookmark),
          ],
        ),
      ],
    );
  }

  /// Dock value of the timer cell; null shows the moon icon. «Конец трека» is the end of the chapter here.
  static String? _timerValue(SleepTimerState timer, AppLocalizations l10n) {
    if (!timer.active) return null;
    final remaining = timer.remaining;
    if (remaining != null) return formatDuration(remaining.inMilliseconds);
    if (timer.mode is SleepAtEndOfTrack) return l10n.bookPlayerEndOfChapter;
    return l10n.playerDockTimerTracks(timer.tracksRemaining ?? 0);
  }
}
