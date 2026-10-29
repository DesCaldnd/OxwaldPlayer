import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:oxwald_core/oxwald_core.dart';

import '../../domain/library_repository.dart';
import '../../l10n/l10n.dart';
import '../../ui/theme/app_theme.dart';
import '../../ui/widgets/widgets.dart';
import 'music_format.dart';
import 'music_providers.dart';

/// Navigation hooks the music screen cannot fulfil itself (wired by the app
/// shell / other features). `null` = no-op.
class MusicCallbacks {
  const MusicCallbacks({
    this.onAddToPlaylist,
    this.onEditTags,
    this.onOpenArtist,
    this.onOpenAlbum,
    this.onOpenAnalysis,
  });

  /// «В плейлист» for the given track ids.
  final void Function(List<int> trackIds)? onAddToPlaylist;

  /// «Теги» (tag editor) for the given track ids.
  final void Function(List<int> trackIds)? onEditTags;

  /// «Перейти к исполнителю».
  final void Function(String artist)? onOpenArtist;

  /// «Перейти к альбому».
  final void Function(String album, String artist)? onOpenAlbum;

  /// Tap on the thin analysis progress line: settings, analysis row.
  final VoidCallback? onOpenAnalysis;
}

/// Asks to confirm deleting [count] files. Resolves to true on «Удалить».
Future<bool> confirmDeleteFiles(BuildContext context, int count) async {
  final l10n = context.l10n;
  final t = context.tokens;
  final result = await showDialog<bool>(
    context: context,
    barrierColor: t.scrim,
    builder: (context) => AlertDialog(
      backgroundColor: t.sheet,
      title: Text(l10n.musicDeleteConfirmTitle(count), style: AppTypography.sheetTitle.copyWith(color: t.textPrimary)),
      content: Text(l10n.musicDeleteConfirmBody, style: AppTypography.caption.copyWith(color: t.textSecondary)),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(false),
          child: Text(l10n.commonCancel, style: AppTypography.button.copyWith(color: t.textPrimary)),
        ),
        TextButton(
          onPressed: () => Navigator.of(context).pop(true),
          child: Text(l10n.commonDelete, style: AppTypography.button.copyWith(color: t.danger)),
        ),
      ],
    ),
  );
  return result ?? false;
}

/// Opens the per-track actions sheet.
Future<void> showTrackActionsSheet(
  BuildContext context, {
  required TrackListItem item,
  MusicCallbacks callbacks = const MusicCallbacks(),
}) => showAppBottomSheet<void>(
  context: context,
  builder: (_) => TrackActionsSheet(item: item, callbacks: callbacks),
);

/// «Действия с треком»: play next, add to end, playlist, artist/album,
/// like, hide, delete file.
class TrackActionsSheet extends ConsumerWidget {
  const TrackActionsSheet({super.key, required this.item, this.callbacks = const MusicCallbacks()});

  final TrackListItem item;
  final MusicCallbacks callbacks;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final t = context.tokens;
    final track = item.track;
    final actions = ref.read(musicActionsProvider);
    final ids = [track.id];
    final liked = item.rating == Rating.like;

    void run(void Function() action) {
      Navigator.of(context).pop();
      action();
    }

    return AppBottomSheet(
      gap: AppSpacing.s14,
      child: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            Semantics(
              header: true,
              child: Text(track.title, style: AppTypography.sheetTitle.copyWith(color: t.textPrimary)),
            ),
            const SizedBox(height: AppSpacing.s2),
            Text(musicTrackSubtitle(l10n, item), style: AppTypography.meta.copyWith(color: t.textSecondary)),
            const SizedBox(height: AppSpacing.s8),
            SheetActionRow(
              icon: Icons.playlist_play,
              label: l10n.musicMenuPlayNext,
              onTap: () => run(() => actions.playNext(ids)),
            ),
            SheetActionRow(
              icon: Icons.playlist_add,
              label: l10n.musicMenuAddToEnd,
              onTap: () => run(() => actions.addToEnd(ids)),
            ),
            SheetActionRow(
              icon: Icons.library_add_outlined,
              label: l10n.musicMenuAddToPlaylist,
              onTap: () => run(() => callbacks.onAddToPlaylist?.call(ids)),
            ),
            if (track.displayArtist.isNotEmpty)
              SheetActionRow(
                icon: Icons.person_outline,
                label: l10n.musicMenuGoToArtist,
                onTap: () => run(() => callbacks.onOpenArtist?.call(track.displayArtist)),
              ),
            if (track.album.isNotEmpty)
              SheetActionRow(
                icon: Icons.album_outlined,
                label: l10n.musicMenuGoToAlbum,
                onTap: () => run(() => callbacks.onOpenAlbum?.call(track.album, track.displayArtist)),
              ),
            SheetActionRow(
              icon: liked ? Icons.favorite : Icons.favorite_border,
              iconColor: liked ? t.like : null,
              label: liked ? l10n.musicMenuUnlike : l10n.musicMenuLike,
              onTap: () => run(() => actions.setRating(ids, liked ? Rating.none : Rating.like)),
            ),
            SheetActionRow(
              icon: track.hidden ? Icons.visibility_outlined : Icons.visibility_off_outlined,
              label: track.hidden ? l10n.musicMenuUnhide : l10n.musicMenuHide,
              onTap: () => run(() => actions.setHidden(ids, !track.hidden)),
            ),
            SheetActionRow(
              icon: Icons.delete_outline,
              iconColor: t.danger,
              labelColor: t.danger,
              label: l10n.musicMenuDeleteFile,
              onTap: () async {
                final navigator = Navigator.of(context);
                if (await confirmDeleteFiles(context, 1)) {
                  navigator.pop();
                  await actions.deleteFiles(ids);
                }
              },
            ),
          ],
        ),
      ),
    );
  }
}

/// 48h sheet row: icon 22 + label (body 15).
class SheetActionRow extends StatelessWidget {
  const SheetActionRow({
    super.key,
    required this.icon,
    required this.label,
    required this.onTap,
    this.iconColor,
    this.labelColor,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final Color? iconColor;
  final Color? labelColor;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return Semantics(
      button: true,
      child: InkWell(
        onTap: onTap,
        borderRadius: AppRadii.all(AppRadii.r12),
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: AppSizes.settingRow),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: AppSpacing.s6),
            child: Row(
              children: [
                Icon(icon, size: AppSizes.iconM, color: iconColor ?? t.textSecondary),
                const SizedBox(width: AppSpacing.s14),
                Expanded(
                  child: Text(label, style: AppTypography.body.copyWith(color: labelColor ?? t.textPrimary)),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Opens the sort & filter sheet.
Future<void> showSortFilterSheet(BuildContext context) =>
    showAppBottomSheet<void>(context: context, builder: (_) => const SortFilterSheet());

/// «Сортировка и фильтр»: sort key, direction and quick filter; changes
/// apply immediately.
class SortFilterSheet extends ConsumerWidget {
  const SortFilterSheet({super.key});

  static String sortLabel(AppLocalizations l10n, TrackSort sort) => switch (sort) {
    TrackSort.title => l10n.musicSortByTitle,
    TrackSort.artist => l10n.musicSortByArtist,
    TrackSort.dateAdded => l10n.musicSortByDateAdded,
    TrackSort.plays => l10n.musicSortByPlays,
    TrackSort.duration => l10n.musicSortByDuration,
    TrackSort.rating => l10n.musicSortByRating,
  };

  static String filterLabel(AppLocalizations l10n, TrackFilterKind filter) => switch (filter) {
    TrackFilterKind.all => l10n.musicFilterAll,
    TrackFilterKind.neverPlayed => l10n.musicFilterNeverPlayed,
    TrackFilterKind.liked => l10n.musicFilterLiked,
    TrackFilterKind.hidden => l10n.musicFilterHidden,
  };

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final query = ref.watch(musicQueryProvider);
    final notifier = ref.read(musicQueryProvider.notifier);

    Widget pill(String label, bool selected, VoidCallback onTap) => AppPill(
      label: label,
      variant: selected ? AppPillVariant.inverted : AppPillVariant.neutral,
      neutralColor: context.tokens.sheetTile,
      onTap: onTap,
    );

    Widget wrap(List<Widget> children) =>
        Wrap(spacing: AppSpacing.chipGap, runSpacing: AppSpacing.chipGap, children: children);

    return AppBottomSheet(
      title: l10n.musicSortSheetTitle,
      gap: AppSpacing.s14,
      child: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            SectionHeader(
              title: l10n.musicSortSection,
              padding: const EdgeInsets.only(bottom: AppSpacing.s8),
            ),
            wrap([
              for (final sort in TrackSort.values)
                pill(sortLabel(l10n, sort), query.sort == sort, () => notifier.setSort(sort)),
            ]),
            const SizedBox(height: AppSpacing.s12),
            wrap([
              pill(l10n.musicSortAscending, !query.descending, () => notifier.setDescending(false)),
              pill(l10n.musicSortDescending, query.descending, () => notifier.setDescending(true)),
            ]),
            SectionHeader(title: l10n.musicFilterSection),
            wrap([
              for (final filter in TrackFilterKind.values)
                pill(filterLabel(l10n, filter), query.filter == filter, () => notifier.setFilter(filter)),
            ]),
          ],
        ),
      ),
    );
  }
}
