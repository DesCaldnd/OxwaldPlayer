import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../domain/library_repository.dart';
import '../../l10n/l10n.dart';
import '../../ui/theme/app_theme.dart';
import '../../ui/widgets/widgets.dart';
import 'music_format.dart';
import 'music_grouping_providers.dart';
import 'music_providers.dart';
import 'music_sheets.dart';

/// Track row of the folder / artist / album lists: plays via [onPlay]
/// (index into the list), long-press / tap-in-selection toggles multiselect,
/// ⋮ opens the shared track menu.
class MusicTrackRow extends ConsumerWidget {
  const MusicTrackRow({
    super.key,
    required this.item,
    required this.index,
    required this.onPlay,
    this.callbacks = const MusicCallbacks(),
    this.compact = false,
    this.subtitle,
    this.padding = const EdgeInsets.symmetric(horizontal: AppSpacing.gutter),
  });

  final TrackListItem item;
  final int index;
  final void Function(int index) onPlay;
  final MusicCallbacks callbacks;
  final bool compact;

  /// Overrides the default «Исполнитель · 3:41» subtitle.
  final String? subtitle;

  /// Row padding (the all-tracks list leaves room for the alphabet index).
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final track = item.track;
    final id = track.id;
    // Narrow selects: playback ticks, other rows' selection and current-track changes elsewhere leave this row alone.
    final selecting = ref.watch(musicSelectionProvider.select((s) => s.isNotEmpty));
    final selected = ref.watch(musicSelectionProvider.select((s) => s.contains(id)));
    final playing = ref.watch(musicCurrentTrackIdProvider.select((current) => current == id));
    return TrackTile(
      title: track.title,
      subtitle: subtitle ?? musicTrackSubtitle(context.l10n, item),
      coverSeed: track.album.isNotEmpty ? track.album : track.title,
      coverRef: track.coverRef,
      audioPath: track.path,
      isPlaying: playing,
      compact: compact,
      padding: padding,
      selectionMode: selecting,
      selected: selected,
      trailing: selecting ? TrackTileTrailing.none : TrackTileTrailing.menu,
      onTap: selecting ? () => ref.read(musicSelectionProvider.notifier).toggle(id) : () => onPlay(index),
      onLongPress: () => ref.read(musicSelectionProvider.notifier).toggle(id),
      onMenu: () => showTrackActionsSheet(context, item: item, callbacks: callbacks),
    );
  }
}

/// PushedAppBar of artist / album pages: back · title (+ subtitle).
class MusicPageHeader extends StatelessWidget {
  const MusicPageHeader({super.key, required this.title, required this.onBack, this.subtitle});

  final String title;
  final String? subtitle;
  final VoidCallback onBack;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final top = math.max(AppSpacing.pushedHeaderTop, MediaQuery.paddingOf(context).top + AppSpacing.s8);
    return Padding(
      padding: EdgeInsets.fromLTRB(AppSpacing.s8, top, AppSpacing.s8, AppSpacing.s4),
      child: Row(
        children: [
          AppIconButton(icon: Icons.arrow_back, semanticLabel: context.l10n.commonBack, onPressed: onBack),
          const SizedBox(width: AppSpacing.s4),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Semantics(
                  header: true,
                  child: Text(
                    title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppTypography.appBarTitle.copyWith(color: t.textPrimary),
                  ),
                ),
                if (subtitle != null)
                  Text(
                    subtitle!,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: AppTypography.small.copyWith(color: t.textSecondary),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Two 40h r12 buttons, flex 1:1: primary-light play + secondary shuffle.
class MusicPlayButtons extends StatelessWidget {
  const MusicPlayButtons({
    super.key,
    required this.playLabel,
    required this.shuffleLabel,
    required this.onPlay,
    required this.onShuffle,
    this.padding = const EdgeInsets.fromLTRB(AppSpacing.gutter, AppSpacing.s14, AppSpacing.gutter, AppSpacing.s4),
  });

  final String playLabel;
  final String shuffleLabel;
  final VoidCallback? onPlay;
  final VoidCallback? onShuffle;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return Padding(
      padding: padding,
      child: IntrinsicHeight(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(
              child: _Button(
                icon: Icons.play_arrow_rounded,
                label: playLabel,
                background: t.textPrimary,
                foreground: t.textOnLight,
                strong: true,
                onTap: onPlay,
              ),
            ),
            const SizedBox(width: AppSpacing.s10),
            Expanded(
              child: _Button(
                icon: Icons.shuffle,
                label: shuffleLabel,
                background: t.surface2,
                foreground: t.textPrimary,
                onTap: onShuffle,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Button extends StatelessWidget {
  const _Button({
    required this.icon,
    required this.label,
    required this.background,
    required this.foreground,
    required this.onTap,
    this.strong = false,
  });

  final IconData icon;
  final String label;
  final Color background;
  final Color foreground;
  final VoidCallback? onTap;
  final bool strong;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    enabled: onTap != null,
    child: Material(
      color: background,
      borderRadius: AppRadii.all(AppRadii.r12),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 40),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: AppSpacing.s8, vertical: AppSpacing.s6),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(icon, size: AppSizes.iconXS, color: foreground),
                const SizedBox(width: AppSpacing.s6),
                Flexible(
                  child: Text(
                    label,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    textAlign: TextAlign.center,
                    style: (strong ? AppTypography.button : AppTypography.chip).copyWith(color: foreground),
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

/// A checkable entry of the sort menu.
class MusicMenuToggle {
  const MusicMenuToggle({required this.label, required this.value, required this.onChanged});

  final String label;
  final bool value;
  final ValueChanged<bool> onChanged;
}

/// Count text + «По году ▾» sort dropdown (ListSummaryBar, albums variant).
class MusicCountSortBar<T> extends StatelessWidget {
  const MusicCountSortBar({
    super.key,
    required this.count,
    required this.value,
    required this.options,
    required this.labelOf,
    required this.onChanged,
    this.padding = const EdgeInsets.fromLTRB(AppSpacing.gutter, AppSpacing.s10, AppSpacing.s8, 0),
    this.toggle,
    this.trailing,
  });

  /// Left text («386 альбомов»).
  final String count;
  final T value;
  final List<T> options;
  final String Function(T option) labelOf;
  final ValueChanged<T> onChanged;
  final EdgeInsetsGeometry padding;

  /// Button next to the sort dropdown (artists / albums: grid or list).
  final Widget? trailing;

  /// Extra checkable item below the sort options of the menu (folders: «Деревом»).
  final MusicMenuToggle? toggle;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final l10n = context.l10n;
    return Padding(
      padding: padding,
      child: Wrap(
        alignment: WrapAlignment.spaceBetween,
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: AppSpacing.s8,
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(vertical: AppSpacing.s8),
            child: Text(count, style: AppTypography.meta.copyWith(color: t.textSecondary)),
          ),
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              ?trailing,
              Flexible(
                child: PopupMenuButton<T>(
                  tooltip: l10n.musicSort,
                  initialValue: value,
                  color: t.sheet,
                  onSelected: onChanged,
                  itemBuilder: (context) => [
                    for (final o in options)
                      PopupMenuItem<T>(
                        value: o,
                        child: Text(
                          labelOf(o),
                          style: AppTypography.body.copyWith(color: o == value ? t.accent : t.textPrimary),
                        ),
                      ),
                    if (toggle case final toggle?) ...[
                      const PopupMenuDivider(),
                      CheckedPopupMenuItem<T>(
                        checked: toggle.value,
                        onTap: () => toggle.onChanged(!toggle.value),
                        child: Text(toggle.label, style: AppTypography.body.copyWith(color: t.textPrimary)),
                      ),
                    ],
                  ],
                  child: Semantics(
                    button: true,
                    label: l10n.musicSort,
                    value: labelOf(value),
                    excludeSemantics: true,
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(minHeight: AppSizes.hitTarget),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: AppSpacing.s12),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Flexible(
                              child: Text(
                                labelOf(value),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: AppTypography.meta.copyWith(color: t.textPrimary),
                              ),
                            ),
                            const SizedBox(width: AppSpacing.s4),
                            Icon(Icons.keyboard_arrow_down, size: AppSizes.iconXS, color: t.textPrimary),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// «Вид: сетка или список» for the artists / albums bar.
class MusicLayoutToggle extends ConsumerWidget {
  const MusicLayoutToggle({super.key, required this.provider});

  final NotifierProvider<MusicOptionNotifier<MusicLayout>, MusicLayout> provider;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final layout = ref.watch(provider);
    return AppIconButton(
      icon: layout == MusicLayout.grid ? Icons.view_list_outlined : Icons.grid_view,
      semanticLabel: context.l10n.albumsViewToggle,
      iconSize: AppSizes.iconM,
      onPressed: () =>
          ref.read(provider.notifier).set(layout == MusicLayout.grid ? MusicLayout.list : MusicLayout.grid),
    );
  }
}

/// Centered secondary-text message (empty / error states).
class MusicMessage extends StatelessWidget {
  const MusicMessage(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.all(AppSpacing.s32),
    child: Text(
      text,
      textAlign: TextAlign.center,
      style: AppTypography.body.copyWith(color: context.tokens.textSecondary),
    ),
  );
}

/// Height of one text line of [style] under the current text scale.
double musicLineHeight(BuildContext context, TextStyle style) {
  final painter = TextPainter(
    text: TextSpan(text: 'Ag', style: DefaultTextStyle.of(context).style.merge(style)),
    textDirection: TextDirection.ltr,
    textScaler: MediaQuery.textScalerOf(context),
    maxLines: 1,
  )..layout();
  final h = painter.height;
  painter.dispose();
  return h;
}

/// Main-axis extent of an [MusicAlbumCard] whose cover is [coverSize].
double musicAlbumCardExtent(BuildContext context, double coverSize) =>
    (coverSize +
            AppSpacing.s8 +
            musicLineHeight(context, AppTypography.button) +
            AppSpacing.s2 +
            musicLineHeight(context, AppTypography.small) +
            AppSpacing.s2)
        .ceilToDouble();

/// Display name for an empty artist tag.
String musicArtistName(AppLocalizations l10n, String artist) => artist.isEmpty ? l10n.musicUnknownArtist : artist;

/// Display name for an empty album tag.
String musicAlbumName(AppLocalizations l10n, String album) => album.isEmpty ? l10n.musicUnknownAlbum : album;

/// Gradient seed of an album cover (§3.3: by coverSeedTrackId).
String musicAlbumSeed(AlbumSummary album) => album.coverSeedTrackId?.toString() ?? '${album.title}|${album.artist}';

/// Album subtitle «Исполнитель · 2024».
String musicAlbumSubtitle(AppLocalizations l10n, AlbumSummary album, {bool showArtist = true}) {
  final parts = [if (showArtist) musicArtistName(l10n, album.artist), if (album.year != null) '${album.year}'];
  if (parts.isEmpty) return l10n.commonTracks(album.trackCount);
  return parts.reduce(l10n.commonMetaJoin);
}

/// AlbumGridCard: square cover r14, title 14/600, subtitle 12.
class MusicAlbumCard extends StatelessWidget {
  const MusicAlbumCard({super.key, required this.album, required this.onTap, this.showArtist = true});

  final AlbumSummary album;
  final VoidCallback onTap;
  final bool showArtist;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final l10n = context.l10n;
    final title = musicAlbumName(l10n, album.title);
    final subtitle = musicAlbumSubtitle(l10n, album, showArtist: showArtist);
    return Semantics(
      button: true,
      label: l10n.commonMetaJoin(title, subtitle),
      excludeSemantics: true,
      child: InkWell(
        onTap: onTap,
        borderRadius: AppRadii.all(AppRadii.r14),
        child: LayoutBuilder(
          builder: (context, constraints) => Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              TrackCover(
                size: constraints.maxWidth,
                radius: AppRadii.r14,
                seed: musicAlbumSeed(album),
                coverRef: album.coverRef,
                audioPath: album.coverPath ?? '',
              ),
              const SizedBox(height: AppSpacing.s8),
              Text(
                title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: AppTypography.button.copyWith(color: t.textPrimary),
              ),
              const SizedBox(height: AppSpacing.s2),
              Text(
                subtitle,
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

/// 2-column grid of [MusicAlbumCard]s as a sliver.
class MusicAlbumGrid extends StatelessWidget {
  const MusicAlbumGrid({super.key, required this.albums, required this.onOpen, this.showArtist = true});

  final List<AlbumSummary> albums;
  final ValueChanged<AlbumSummary> onOpen;
  final bool showArtist;

  static const double gap = AppSpacing.s16;

  @override
  Widget build(BuildContext context) => SliverPadding(
    padding: const EdgeInsets.symmetric(horizontal: AppSpacing.gutter),
    sliver: SliverLayoutBuilder(
      builder: (context, constraints) {
        final cover = (constraints.crossAxisExtent - gap) / 2;
        return SliverGrid.builder(
          gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: 2,
            mainAxisSpacing: gap,
            crossAxisSpacing: gap,
            mainAxisExtent: musicAlbumCardExtent(context, cover),
          ),
          itemCount: albums.length,
          itemBuilder: (context, i) => MusicAlbumCard(
            key: ValueKey(('album', albums[i].title, albums[i].artist)),
            album: albums[i],
            showArtist: showArtist,
            onTap: () => onOpen(albums[i]),
          ),
        );
      },
    ),
  );
}

/// List row with a leading square cover: title + subtitle + chevron (album
/// list mode, artist list).
class MusicNavRow extends StatelessWidget {
  const MusicNavRow({
    super.key,
    required this.title,
    required this.subtitle,
    required this.leading,
    required this.onTap,
  });

  final String title;
  final String subtitle;
  final Widget leading;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return Semantics(
      button: true,
      label: context.l10n.commonMetaJoin(title, subtitle),
      excludeSemantics: true,
      child: InkWell(
        onTap: onTap,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: AppSizes.trackRow),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: AppSpacing.gutter, vertical: AppSpacing.s6),
            child: Row(
              children: [
                leading,
                const SizedBox(width: AppSpacing.rowGap),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: AppTypography.listTitle.copyWith(color: t.textPrimary),
                      ),
                      const SizedBox(height: AppSpacing.s2),
                      Text(
                        subtitle,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: AppTypography.meta.copyWith(color: t.textSecondary),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: AppSpacing.s8),
                Icon(Icons.chevron_right, size: AppSizes.iconM, color: t.textSecondary),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
