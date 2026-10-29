import 'package:flutter/material.dart';
import 'package:oxwald_library/oxwald_library.dart';

import '../../domain/books.dart';
import '../../l10n/l10n.dart';
import '../../ui/theme/app_theme.dart';
import '../../ui/widgets/cover_art.dart';
import '../../ui/widgets/track_cover.dart';
import '../player/player_format.dart';
import 'books_format.dart';

/// Amber progress bar (r = h/2) on a neutral track.
class AmberProgressBar extends StatelessWidget {
  const AmberProgressBar({super.key, required this.fraction, this.height = 4, this.trackColor});

  final double fraction;
  final double height;
  final Color? trackColor;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return ClipRRect(
      borderRadius: AppRadii.all(height / 2),
      child: SizedBox(
        height: height,
        child: Stack(
          fit: StackFit.expand,
          children: [
            ColoredBox(color: trackColor ?? t.track),
            FractionallySizedBox(
              alignment: AlignmentDirectional.centerStart,
              widthFactor: fraction.clamp(0.0, 1.0),
              child: ColoredBox(color: t.amber),
            ),
          ],
        ),
      ),
    );
  }
}

/// «ПРОДОЛЖИТЬ» card (DESIGN #48): cover, title, chapter, whole-book progress, remaining at speed, play.
class ContinueBookCard extends StatelessWidget {
  const ContinueBookCard({super.key, required this.item, this.onOpen, this.onPlay});

  final BookListItem item;
  final VoidCallback? onOpen;
  final VoidCallback? onPlay;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final l10n = context.l10n;
    final book = item.book;
    final p = BookProgress.of(book);
    return Semantics(
      container: true,
      label: '${l10n.booksContinue}: ${book.title}. ${l10n.bookProgressLine(p)}',
      child: Material(
        borderRadius: AppRadii.all(AppRadii.r20),
        clipBehavior: Clip.antiAlias,
        color: Colors.transparent,
        child: Ink(
          decoration: BoxDecoration(gradient: LinearGradient(colors: [t.bookCard, t.surface1])),
          child: InkWell(
            key: const ValueKey('continueBookCard'),
            onTap: onOpen,
            child: Padding(
              padding: const EdgeInsets.all(AppSpacing.s16),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  TrackCover(
                    size: 96,
                    radius: AppRadii.r12,
                    seed: 'book-${book.id}',
                    coverRef: book.cover,
                    audioPath: item.coverAudioPath ?? '',
                  ),
                  const SizedBox(width: AppSpacing.s14),
                  Expanded(
                    child: ExcludeSemantics(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(l10n.booksContinue, style: AppTypography.badge.copyWith(color: t.bookOverline)),
                          const SizedBox(height: AppSpacing.s6),
                          Text(
                            book.title,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: AppTypography.cardTitleL.copyWith(color: t.textPrimary),
                          ),
                          if (item.chapterCount > 0) ...[
                            const SizedBox(height: AppSpacing.s4),
                            Text(
                              l10n.booksChapterOf(book.chapterIdx + 1, item.chapterCount),
                              style: AppTypography.meta.copyWith(color: t.bookTextSecondary),
                            ),
                          ],
                          const SizedBox(height: AppSpacing.s10),
                          Row(
                            children: [
                              Expanded(child: AmberProgressBar(fraction: p.fraction, height: 6)),
                              const SizedBox(width: AppSpacing.s8),
                              Text(
                                l10n.commonPercent(p.percent),
                                key: const ValueKey('continuePercent'),
                                style: AppTypography.metaStrong.copyWith(color: t.textPrimary).withWeight(700),
                              ),
                            ],
                          ),
                          const SizedBox(height: AppSpacing.s6),
                          Text(
                            l10n.bookRemainingCaption(p),
                            key: const ValueKey('continueRemaining'),
                            style: AppTypography.small.copyWith(color: t.bookTextSecondary),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(width: AppSpacing.s8),
                  Material(
                    color: t.amber,
                    shape: const CircleBorder(),
                    clipBehavior: Clip.antiAlias,
                    child: InkWell(
                      key: const ValueKey('continuePlay'),
                      onTap: onPlay,
                      child: SizedBox.square(
                        dimension: AppSizes.hitTarget,
                        child: Icon(Icons.play_arrow_rounded, color: t.bgBook, semanticLabel: l10n.commonPlay),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Book row (DESIGN #49): 56 cover, title, duration · remaining, amber progress + %.
class BookTile extends StatelessWidget {
  const BookTile({super.key, required this.item, this.onTap, this.onLongPress});

  final BookListItem item;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final l10n = context.l10n;
    final book = item.book;
    final p = BookProgress.of(book);
    final subtitle = l10n.bookTileSubtitle(item);
    return Semantics(
      button: true,
      label:
          '${book.title}${book.author.isEmpty ? '' : ', ${book.author}'}. $subtitle. ${l10n.commonPercent(p.percent)}',
      onLongPressHint: l10n.booksActions,
      child: InkWell(
        key: ValueKey('bookTile-${book.id}'),
        onTap: onTap,
        onLongPress: onLongPress,
        borderRadius: AppRadii.all(AppRadii.r12),
        child: ExcludeSemantics(
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: AppSpacing.s10),
            child: Row(
              children: [
                TrackCover(
                  size: 56,
                  radius: AppRadii.r10,
                  seed: 'book-${book.id}',
                  coverRef: book.cover,
                  audioPath: item.coverAudioPath ?? '',
                ),
                const SizedBox(width: AppSpacing.s12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        book.title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: AppTypography.listTitleStrong.copyWith(color: t.textPrimary),
                      ),
                      const SizedBox(height: AppSpacing.s2),
                      Text(
                        subtitle,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: AppTypography.caption.copyWith(color: t.textSecondary),
                      ),
                      const SizedBox(height: AppSpacing.s6),
                      Row(
                        children: [
                          Expanded(child: AmberProgressBar(fraction: p.fraction)),
                          const SizedBox(width: AppSpacing.s8),
                          Text(
                            l10n.commonPercent(p.percent),
                            style: AppTypography.small.copyWith(color: t.textSecondaryStrong),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Neutral note card (DESIGN #50).
class HintCard extends StatelessWidget {
  const HintCard({super.key, required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return DecoratedBox(
      decoration: BoxDecoration(color: t.surfaceInset, borderRadius: AppRadii.all(AppRadii.r12)),
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.s12),
        child: Text(text, style: AppTypography.caption.copyWith(color: t.textSecondary)),
      ),
    );
  }
}
