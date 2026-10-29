import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../l10n/l10n.dart';
import '../../ui/theme/app_theme.dart';
import '../../ui/widgets/widgets.dart';
import 'music_format.dart';
import 'music_grouping_providers.dart';
import 'music_header.dart';
import 'music_providers.dart';
import 'music_sheets.dart';

/// Compact header of the music tab root (replaces the big «Музыка» title + summary card):
///
/// * row 1: grouping chips (Все / Папки / Исполнители / Альбомы) + search and sort / layout buttons;
/// * row 2 («Все» only): thin «600 треков · 40 ч» line + «Перемешать» / «Волна» icon buttons;
/// * while files wait for analysis: tiny text + a 3 px progress line; a tap opens the analysis settings.
///
/// Its height is [MusicRootHeights.total] for the same [grouping] and [MusicHeaderStatus].
class MusicRootHeader extends ConsumerWidget {
  const MusicRootHeader({
    super.key,
    required this.grouping,
    required this.heights,
    required this.onSearch,
    this.callbacks,
  });

  final MusicGrouping grouping;

  /// Row heights measured by the screen (they also give the sliver extent).
  final MusicRootHeights heights;
  final VoidCallback onSearch;
  final MusicCallbacks? callbacks;

  /// Whether the summary row is part of the header for [grouping] / [status].
  static bool hasSummary(MusicGrouping grouping, MusicHeaderStatus status) =>
      grouping == MusicGrouping.all && status != MusicHeaderStatus.unknown;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final status = ref.watch(musicHeaderStatusProvider);
    final summary = hasSummary(grouping, status);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SizedBox(height: heights.top),
        SizedBox(
          height: heights.chips,
          child: Row(
            children: [
              Expanded(
                child: SegmentChips(
                  semanticLabel: l10n.musicGrouping,
                  labels: [l10n.musicGroupAll, l10n.musicGroupFolders, l10n.musicGroupArtists, l10n.musicGroupAlbums],
                  selectedIndex: grouping.index,
                  onSelected: (i) => ref.read(musicGroupingProvider.notifier).select(MusicGrouping.values[i]),
                  padding: const EdgeInsets.fromLTRB(AppSpacing.s16, AppSpacing.s4, AppSpacing.s4, 0),
                  chipPadding: AppSpacing.s12,
                  gap: AppSpacing.s6,
                ),
              ),
              _headerButton(Icons.search, l10n.commonSearch, onSearch),
              if (grouping == MusicGrouping.all)
                _headerButton(Icons.filter_list, l10n.musicSort, () => showSortFilterSheet(context)),
              if (grouping == MusicGrouping.artists || grouping == MusicGrouping.albums)
                _LayoutToggle(grouping: grouping),
              const SizedBox(width: AppSpacing.s4),
            ],
          ),
        ),
        if (summary)
          SizedBox(height: heights.summary, child: const _SummaryLine())
        else
          const SizedBox(height: MusicRootHeights.gap),
        if (status == MusicHeaderStatus.analyzing)
          SizedBox(
            height: heights.analysis,
            child: _AnalysisStrip(onTap: callbacks?.onOpenAnalysis),
          ),
      ],
    );
  }
}

Widget _headerButton(IconData icon, String label, VoidCallback onPressed, {Color? color}) => AppIconButton(
  icon: icon,
  semanticLabel: label,
  onPressed: onPressed,
  width: 40,
  iconSize: AppSizes.iconM,
  color: color,
);

/// «Вид: сетка или список» for artists / albums.
class _LayoutToggle extends ConsumerWidget {
  const _LayoutToggle({required this.grouping});

  final MusicGrouping grouping;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final provider = grouping == MusicGrouping.artists ? musicArtistLayoutProvider : musicAlbumLayoutProvider;
    final layout = ref.watch(provider);
    return _headerButton(
      layout == MusicLayout.grid ? Icons.view_list_outlined : Icons.grid_view,
      context.l10n.albumsViewToggle,
      () => ref.read(provider.notifier).set(layout == MusicLayout.grid ? MusicLayout.list : MusicLayout.grid),
    );
  }
}

/// «4 830 треков · 312 ч» + «Перемешать» + «Волна». The counts change with every analysed file: only this line
/// rebuilds, never the rows.
class _SummaryLine extends ConsumerWidget {
  const _SummaryLine();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final t = context.tokens;
    final counts = ref.watch(musicCountsProvider).value;
    if (counts == null) return const SizedBox.shrink();
    List<int> ids() => ref.read(musicTracksProvider).value?.ids ?? const [];
    return Padding(
      padding: const EdgeInsets.only(left: AppSpacing.gutter, right: AppSpacing.s8),
      child: Row(
        children: [
          Expanded(
            child: Text(
              musicSummaryText(l10n, counts),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: AppTypography.meta.copyWith(color: t.textSecondary),
            ),
          ),
          AppIconButton(
            icon: Icons.shuffle,
            semanticLabel: l10n.musicShuffle,
            onPressed: () => ref.read(musicActionsProvider).shuffleAll(ids()),
            width: MusicHeaderMetrics.summaryButton,
            height: MusicHeaderMetrics.summaryButton,
            iconSize: AppSizes.iconM,
          ),
          AppIconButton(
            icon: Icons.auto_awesome,
            semanticLabel: l10n.musicWave,
            onPressed: () => ref.read(musicActionsProvider).wave(ids()),
            width: MusicHeaderMetrics.summaryButton,
            height: MusicHeaderMetrics.summaryButton,
            iconSize: AppSizes.iconM,
            color: t.accent,
          ),
        ],
      ),
    );
  }
}

/// «Анализ настроения · на зарядке  3 120 / 4 830» as tiny text over a 3 px progress line; opens the settings.
class _AnalysisStrip extends ConsumerWidget {
  const _AnalysisStrip({required this.onTap});

  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final t = context.tokens;
    final counts = ref.watch(musicCountsProvider).value;
    if (counts == null || counts.tracks == 0) return const SizedBox.shrink();
    final style = AppTypography.micro.copyWith(color: t.textSecondary);
    return Semantics(
      button: true,
      label: l10n.musicAnalysisOpenSettings(counts.analyzed, counts.tracks),
      excludeSemantics: true,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: AppSpacing.gutter),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.end,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      l10n.musicMoodAnalysisCharging,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: style,
                    ),
                  ),
                  const SizedBox(width: AppSpacing.s8),
                  Text(l10n.commonProgressOf(counts.analyzed, counts.tracks), maxLines: 1, style: style),
                ],
              ),
              const SizedBox(height: AppSpacing.s4),
              ClipRRect(
                borderRadius: AppRadii.all(AppRadii.r2),
                child: LinearProgressIndicator(
                  value: counts.analyzed / counts.tracks,
                  minHeight: MusicHeaderMetrics.analysisLine,
                  color: t.accent,
                  backgroundColor: t.track,
                ),
              ),
              const SizedBox(height: AppSpacing.s2),
            ],
          ),
        ),
      ),
    );
  }
}
