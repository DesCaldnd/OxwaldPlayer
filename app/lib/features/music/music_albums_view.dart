import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:oxwald_core/oxwald_core.dart';

import '../../domain/cover_image_cache.dart';
import '../../domain/library_repository.dart';
import '../../l10n/l10n.dart';
import '../../ui/theme/app_theme.dart';
import '../../ui/widgets/widgets.dart';
import 'music_grouping_providers.dart';
import 'music_grouping_widgets.dart';
import 'music_header.dart';
import 'music_providers.dart';
import 'music_sheets.dart';

/// Total duration «1 ч 12 мин» / «42 мин».
String musicTotalDuration(AppLocalizations l10n, int ms) {
  final minutes = (ms / Duration.millisecondsPerMinute).round();
  final h = minutes ~/ 60, m = minutes % 60;
  if (h == 0) return l10n.commonDurationM(m);
  if (m == 0) return l10n.commonDurationH(h);
  return l10n.commonDurationHm(h, m);
}

/// «Альбомы» (design 02): count + sort dropdown, 2-column cover grid (or a
/// list); sort by title, year or artist.
class MusicAlbumsView extends ConsumerWidget {
  const MusicAlbumsView({super.key});

  static String sortLabel(AppLocalizations l10n, AlbumSort sort) => switch (sort) {
    AlbumSort.title => l10n.musicSortOptionName,
    AlbumSort.year => l10n.albumsSortByYear,
    AlbumSort.artist => l10n.musicSortOptionArtist,
  };

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final albums = ref.watch(musicAlbumsProvider);
    final layout = ref.watch(musicAlbumLayoutProvider);
    final list = albums.value;
    void open(AlbumSummary a) => ref.read(musicPageStackProvider.notifier).openAlbum(a.title, a.artist);

    if (list == null) {
      return MusicHeaderedMessage(child: albums.hasError ? MusicMessage(l10n.musicLoadError) : const SizedBox.expand());
    }
    if (list.isEmpty) return MusicHeaderedMessage(child: MusicMessage(l10n.musicEmpty));

    return CustomScrollView(
      key: const PageStorageKey('music-albums'),
      slivers: [
        const MusicHeaderSliver(),
        SliverToBoxAdapter(
          child: MusicCountSortBar<AlbumSort>(
            count: l10n.commonAlbums(list.length),
            value: ref.watch(musicAlbumSortProvider),
            options: AlbumSort.values,
            labelOf: (s) => sortLabel(l10n, s),
            onChanged: ref.read(musicAlbumSortProvider.notifier).set,
            trailing: MusicLayoutToggle(provider: musicAlbumLayoutProvider),
          ),
        ),
        const SliverToBoxAdapter(child: SizedBox(height: AppSpacing.s8)),
        if (layout == MusicLayout.grid)
          MusicAlbumGrid(albums: list, onOpen: open)
        else
          SliverList.builder(
            itemCount: list.length,
            itemBuilder: (context, i) {
              final a = list[i];
              return MusicNavRow(
                key: ValueKey(('album', a.title, a.artist)),
                title: musicAlbumName(l10n, a.title),
                subtitle: musicAlbumSubtitle(l10n, a),
                leading: TrackCover(seed: musicAlbumSeed(a), coverRef: a.coverRef, audioPath: a.coverPath ?? ''),
                onTap: () => open(a),
              );
            },
          ),
        SliverToBoxAdapter(child: SizedBox(height: context.contentBottomOf(AppSpacing.s16))),
      ],
    );
  }
}

/// Album page content: cover header (artist, year, tracks · duration),
/// play / shuffle and the tracks in disc / track order.
class MusicAlbumPage extends ConsumerWidget {
  const MusicAlbumPage({super.key, required this.album, required this.artist, this.callbacks = const MusicCallbacks()});

  final String album;
  final String artist;
  final MusicCallbacks callbacks;

  static const double coverSize = 120;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final t = context.tokens;
    final tracks = ref.watch(musicAlbumTracksProvider((album, artist)));
    final list = tracks.value;
    if (list == null) {
      return tracks.hasError ? MusicMessage(l10n.musicLoadError) : const SizedBox.expand();
    }
    final actions = ref.read(musicGroupingActionsProvider);
    final title = musicAlbumName(l10n, album);
    final summary = ref.watch(musicArtistAlbumsProvider(artist)).value?.where((a) => a.title == album).firstOrNull;
    final seed = summary != null
        ? musicAlbumSeed(summary)
        : (list.items.isEmpty ? '$album|$artist' : list.items.first.track.id.toString());
    final cover = (list.items.map((i) => i.track).where((t) => t.coverRef != null)).firstOrNull;
    final year = list.items.map((i) => i.track.year).whereType<int>().firstOrNull;
    final totalMs = list.items.fold<int>(0, (s, i) => s + i.track.durationMs);
    final artistLine = [musicArtistName(l10n, artist), if (year != null) '$year'].reduce(l10n.commonMetaJoin);
    final meta = l10n.commonMetaJoin(l10n.commonTracks(list.items.length), musicTotalDuration(l10n, totalMs));
    final multiDisc = list.items.map((i) => i.track.discNo ?? 1).toSet().length > 1;

    return CustomScrollView(
      key: PageStorageKey(('music-album', album, artist)),
      slivers: [
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(AppSpacing.gutter, AppSpacing.s8, AppSpacing.gutter, 0),
            child: Semantics(
              container: true,
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  TrackCover(
                    size: coverSize,
                    radius: AppRadii.r14,
                    seed: seed,
                    coverRef: cover?.coverRef,
                    audioPath: cover?.path ?? '',
                    resolution: CoverSize.full,
                  ),
                  const SizedBox(width: AppSpacing.s16),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(title, style: AppTypography.sectionTitle.copyWith(color: t.textPrimary)),
                        const SizedBox(height: AppSpacing.s6),
                        Text(artistLine, style: AppTypography.meta.copyWith(color: t.textSecondary)),
                        const SizedBox(height: AppSpacing.s2),
                        Text(meta, style: AppTypography.meta.copyWith(color: t.textSecondary)),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
        SliverToBoxAdapter(
          child: MusicPlayButtons(
            playLabel: l10n.commonPlay,
            shuffleLabel: l10n.musicShuffle,
            onPlay: list.ids.isEmpty ? null : () => actions.play(list.ids, 0, PlaySource.album, label: title),
            onShuffle: list.ids.isEmpty ? null : () => ref.read(musicActionsProvider).shuffleAll(list.ids),
            padding: const EdgeInsets.fromLTRB(AppSpacing.gutter, AppSpacing.s16, AppSpacing.gutter, AppSpacing.s8),
          ),
        ),
        if (list.items.isEmpty) SliverToBoxAdapter(child: MusicMessage(l10n.musicEmpty)),
        SliverList.builder(
          itemCount: list.items.length,
          itemBuilder: (context, i) {
            final item = list.items[i];
            final tr = item.track;
            final no = [if (multiDisc) '${tr.discNo ?? 1}', if (tr.trackNo != null) '${tr.trackNo}'].join('-');
            final sub = [if (no.isNotEmpty) no, formatDuration(tr.durationMs)].reduce(l10n.commonMetaJoin);
            return MusicTrackRow(
              key: ValueKey(tr.id),
              item: item,
              index: i,
              subtitle: sub,
              callbacks: callbacks,
              onPlay: (index) => actions.play(list.ids, index, PlaySource.album, label: title),
            );
          },
        ),
        SliverToBoxAdapter(child: SizedBox(height: context.contentBottomOf(AppSpacing.s16))),
      ],
    );
  }
}
