import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:oxwald_core/oxwald_core.dart';

import '../../domain/library_repository.dart';
import '../../l10n/l10n.dart';
import '../../ui/theme/app_theme.dart';
import '../../ui/widgets/widgets.dart';
import 'music_grouping_providers.dart';
import 'music_grouping_widgets.dart';
import 'music_header.dart';
import 'music_providers.dart';
import 'music_sheets.dart';

/// «Альбомы · Треки» counter of an artist.
String musicArtistSubtitle(AppLocalizations l10n, ArtistSummary a) =>
    l10n.commonMetaJoin(l10n.commonAlbums(a.albumCount), l10n.commonTracks(a.trackCount));

/// «Исполнители»: list or 2-column grid with album / track counts; sort by
/// name, track count or plays.
class MusicArtistsView extends ConsumerWidget {
  const MusicArtistsView({super.key});

  static String sortLabel(AppLocalizations l10n, ArtistSort sort) => switch (sort) {
    ArtistSort.name => l10n.musicSortOptionName,
    ArtistSort.trackCount => l10n.musicSortOptionCount,
    ArtistSort.plays => l10n.musicSortOptionPlays,
  };

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final artists = ref.watch(musicArtistsProvider);
    final layout = ref.watch(musicArtistLayoutProvider);
    final list = artists.value;
    void open(String name) => ref.read(musicPageStackProvider.notifier).openArtist(name);

    if (list == null) {
      return MusicHeaderedMessage(
        child: artists.hasError ? MusicMessage(l10n.musicLoadError) : const SizedBox.expand(),
      );
    }
    if (list.isEmpty) return MusicHeaderedMessage(child: MusicMessage(l10n.musicEmpty));

    return CustomScrollView(
      key: const PageStorageKey('music-artists'),
      slivers: [
        const MusicHeaderSliver(),
        SliverToBoxAdapter(
          child: MusicCountSortBar<ArtistSort>(
            count: l10n.musicArtistsCount(list.length),
            value: ref.watch(musicArtistSortProvider),
            options: ArtistSort.values,
            labelOf: (s) => sortLabel(l10n, s),
            onChanged: ref.read(musicArtistSortProvider.notifier).set,
            trailing: MusicLayoutToggle(provider: musicArtistLayoutProvider),
          ),
        ),
        const SliverToBoxAdapter(child: SizedBox(height: AppSpacing.s4)),
        if (layout == MusicLayout.list)
          SliverList.builder(
            itemCount: list.length,
            itemBuilder: (context, i) {
              final a = list[i];
              return MusicNavRow(
                key: ValueKey(('artist', a.name)),
                title: musicArtistName(l10n, a.name),
                subtitle: musicArtistSubtitle(l10n, a),
                leading: _ArtistAvatar(name: a.name, size: AppSizes.cover),
                onTap: () => open(a.name),
              );
            },
          )
        else
          SliverPadding(
            padding: const EdgeInsets.symmetric(horizontal: AppSpacing.gutter),
            sliver: SliverLayoutBuilder(
              builder: (context, constraints) {
                final cover = (constraints.crossAxisExtent - MusicAlbumGrid.gap) / 2;
                return SliverGrid.builder(
                  gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                    crossAxisCount: 2,
                    mainAxisSpacing: MusicAlbumGrid.gap,
                    crossAxisSpacing: MusicAlbumGrid.gap,
                    mainAxisExtent: musicAlbumCardExtent(context, cover),
                  ),
                  itemCount: list.length,
                  itemBuilder: (context, i) => _ArtistCard(
                    key: ValueKey(('artist', list[i].name)),
                    artist: list[i],
                    onTap: () => open(list[i].name),
                  ),
                );
              },
            ),
          ),
        SliverToBoxAdapter(child: SizedBox(height: context.contentBottomOf(AppSpacing.s16))),
      ],
    );
  }
}

/// Round gradient avatar seeded by the artist name.
class _ArtistAvatar extends StatelessWidget {
  const _ArtistAvatar({required this.name, required this.size});

  final String name;
  final double size;

  @override
  Widget build(BuildContext context) => CoverArt(size: size, radius: size / 2, seed: 'artist:$name');
}

class _ArtistCard extends StatelessWidget {
  const _ArtistCard({super.key, required this.artist, required this.onTap});

  final ArtistSummary artist;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final l10n = context.l10n;
    final name = musicArtistName(l10n, artist.name);
    final sub = musicArtistSubtitle(l10n, artist);
    return Semantics(
      button: true,
      label: l10n.commonMetaJoin(name, sub),
      excludeSemantics: true,
      child: InkWell(
        onTap: onTap,
        borderRadius: AppRadii.all(AppRadii.r14),
        child: LayoutBuilder(
          builder: (context, constraints) => Column(
            children: [
              _ArtistAvatar(name: artist.name, size: constraints.maxWidth),
              const SizedBox(height: AppSpacing.s8),
              Text(
                name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: AppTypography.button.copyWith(color: t.textPrimary),
              ),
              const SizedBox(height: AppSpacing.s2),
              Text(
                sub,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: AppTypography.small.copyWith(color: t.textSecondary),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Artist page content: play / shuffle, albums grid, all tracks.
class MusicArtistPage extends ConsumerWidget {
  const MusicArtistPage({super.key, required this.artist, this.callbacks = const MusicCallbacks()});

  final String artist;
  final MusicCallbacks callbacks;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final tracks = ref.watch(musicArtistTracksProvider(artist));
    final albums = ref.watch(musicArtistAlbumsProvider(artist)).value ?? const <AlbumSummary>[];
    final list = tracks.value;
    final actions = ref.read(musicGroupingActionsProvider);
    if (list == null) {
      return tracks.hasError ? MusicMessage(l10n.musicLoadError) : const SizedBox.expand();
    }
    final label = musicArtistName(l10n, artist);
    return CustomScrollView(
      key: PageStorageKey(('music-artist', artist)),
      slivers: [
        SliverToBoxAdapter(
          child: MusicPlayButtons(
            playLabel: l10n.commonPlay,
            shuffleLabel: l10n.musicShuffle,
            onPlay: list.ids.isEmpty ? null : () => actions.play(list.ids, 0, PlaySource.artist, label: label),
            onShuffle: list.ids.isEmpty ? null : () => ref.read(musicActionsProvider).shuffleAll(list.ids),
          ),
        ),
        if (albums.isNotEmpty) ...[
          SliverToBoxAdapter(
            child: SectionHeader(
              title: l10n.musicGroupAlbums,
              note: l10n.commonAlbums(albums.length),
              padding: const EdgeInsets.fromLTRB(AppSpacing.gutter, AppSpacing.s16, AppSpacing.gutter, AppSpacing.s8),
            ),
          ),
          MusicAlbumGrid(
            albums: albums,
            showArtist: false,
            onOpen: (a) => ref.read(musicPageStackProvider.notifier).openAlbum(a.title, a.artist),
          ),
        ],
        SliverToBoxAdapter(
          child: SectionHeader(
            title: l10n.musicTracksSection(list.items.length),
            padding: const EdgeInsets.fromLTRB(AppSpacing.gutter, AppSpacing.s16, AppSpacing.gutter, AppSpacing.s6),
          ),
        ),
        if (list.items.isEmpty) SliverToBoxAdapter(child: MusicMessage(l10n.musicEmpty)),
        SliverList.builder(
          itemCount: list.items.length,
          itemBuilder: (context, i) => MusicTrackRow(
            key: ValueKey(list.items[i].track.id),
            item: list.items[i],
            index: i,
            callbacks: callbacks,
            onPlay: (index) => actions.play(list.ids, index, PlaySource.artist, label: label),
          ),
        ),
        SliverToBoxAdapter(child: SizedBox(height: context.contentBottomOf(AppSpacing.s16))),
      ],
    );
  }
}
