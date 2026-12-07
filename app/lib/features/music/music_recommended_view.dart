import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show HapticFeedback;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:oxwald_core/oxwald_core.dart';
import 'package:oxwald_reco/oxwald_reco.dart' show RecoHint;

import '../../domain/library_repository.dart';
import '../../l10n/l10n.dart';
import '../../ui/theme/app_theme.dart';
import '../../ui/widgets/widgets.dart';
import 'music_grouping_widgets.dart';
import 'music_header.dart';
import 'music_providers.dart';
import 'music_recommended_providers.dart';
import 'music_sheets.dart';

/// YouTube Music-inspired default «Рекомендованное» tab of the Music screen.
///
/// Features pull-to-refresh rotation, context hero card with one-tap «Волна»,
/// dynamic mood filter chips, a 4-row horizontal paging Quick Picks grid,
/// curated context mix cards, and a compact rediscover list.
class MusicRecommendedView extends ConsumerStatefulWidget {
  const MusicRecommendedView({super.key, this.callbacks = const MusicCallbacks()});

  final MusicCallbacks callbacks;

  @override
  ConsumerState<MusicRecommendedView> createState() => _MusicRecommendedViewState();
}

class _MusicRecommendedViewState extends ConsumerState<MusicRecommendedView> {
  final _quickPicksController = PageController(viewportFraction: 0.88);

  @override
  void dispose() {
    _quickPicksController.dispose();
    super.dispose();
  }

  Future<void> _handleRefresh() async {
    HapticFeedback.lightImpact().ignore();
    final shown = ref.read(recommendedFeedProvider).value?.quickPickIds ?? const <int>[];
    ref.invalidate(recommendedContextProvider);
    ref.read(recommendedRefreshProvider.notifier).refresh(shown);
    if (_quickPicksController.hasClients) {
      _quickPicksController.jumpToPage(0);
    }
    await Future<void>.delayed(const Duration(milliseconds: 220));
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final t = context.tokens;
    final feedAsync = ref.watch(recommendedFeedProvider);
    final headerExtent = MusicHeaderScope.extentOf(context);
    final language = Localizations.localeOf(context).languageCode;

    final List<Widget> slivers;
    final feed = feedAsync.value;
    if (feed == null) {
      slivers = [
        const MusicHeaderSliver(),
        SliverFillRemaining(
          hasScrollBody: false,
          child: feedAsync.hasError ? _RecommendedMessage(l10n.musicLoadError) : const SizedBox.shrink(),
        ),
      ];
    } else if (feed.isEmpty) {
      slivers = [
        const MusicHeaderSliver(),
        SliverFillRemaining(
          hasScrollBody: false,
          child: _RecommendedMessage(l10n.musicEmpty),
        ),
      ];
    } else {
      final allIds = ref.read(recommendedAllTracksProvider).value?.map((e) => e.track.id).toList() ?? feed.quickPickIds;
      final activeMoodChip = feed.selectedMood == null
          ? null
          : feed.moods.where((m) => m.id == feed.selectedMood).firstOrNull;
      final quickPicksTitle = activeMoodChip == null ? l10n.musicRecQuickPicksTitle : activeMoodChip.label(language);

      slivers = [
        const MusicHeaderSliver(),
        SliverToBoxAdapter(
          child: _ContextHeroCard(
            context: feed.context,
            onStartWave: () => ref.read(musicActionsProvider).wave(allIds),
          ),
        ),
        if (feed.moods.isNotEmpty)
          SliverToBoxAdapter(
            child: _MoodFilterStrip(
              moods: feed.moods,
              selectedMood: feed.selectedMood,
              language: language,
              onSelectForYou: () => ref.read(recommendedMoodProvider.notifier).clear(),
              onToggleMood: (id) {
                ref.read(recommendedMoodProvider.notifier).toggle(id);
                if (_quickPicksController.hasClients) {
                  _quickPicksController.jumpToPage(0);
                }
              },
            ),
          ),
        if (feed.quickPicks.isNotEmpty)
          SliverToBoxAdapter(
            child: _QuickPicksSection(
              title: quickPicksTitle,
              subtitle: l10n.musicRecQuickPicksSubtitle,
              tracks: feed.quickPicks,
              language: language,
              controller: _quickPicksController,
              callbacks: widget.callbacks,
              onPlayAll: () => ref.read(musicActionsProvider).playMix(feed.quickPickIds, label: quickPicksTitle),
              onTapTrack: (trackId) => ref.read(musicActionsProvider).playWithWave(trackId),
            ),
          ),
        if (feed.mixes.isNotEmpty)
          SliverToBoxAdapter(
            child: _MixesCarousel(
              mixes: feed.mixes,
              language: language,
              onPlayMix: (mix, title) => ref.read(musicActionsProvider).playMix(mix.trackIds, label: title),
            ),
          ),
        if (feed.rediscoverTracks.isNotEmpty) ...[
          SliverToBoxAdapter(
            child: _SectionTitleRow(
              title: feed.rediscoverIsLongNotHeard ? l10n.musicRecMixLongNotHeardTitle : l10n.musicRecMixFreshTitle,
              actionLabel: l10n.musicRecPlayAll,
              onAction: () {
                final title = feed.rediscoverIsLongNotHeard
                    ? l10n.musicRecMixLongNotHeardTitle
                    : l10n.musicRecMixFreshTitle;
                final ids = [for (final item in feed.rediscoverTracks) item.track.id];
                ref.read(musicActionsProvider).playMix(ids, label: title);
              },
            ),
          ),
          SliverList.builder(
            itemCount: feed.rediscoverTracks.length,
            itemBuilder: (context, i) {
              final item = feed.rediscoverTracks[i];
              final ids = [for (final e in feed.rediscoverTracks) e.track.id];
              return MusicTrackRow(
                key: ValueKey('rec-rediscover-${item.track.id}'),
                item: item,
                index: i,
                compact: true,
                callbacks: widget.callbacks,
                onPlay: (index) => ref.read(musicActionsProvider).playMix(ids, startIndex: index),
              );
            },
          ),
        ],
        SliverToBoxAdapter(
          child: SizedBox(height: context.contentBottomOf(AppSpacing.s24)),
        ),
      ];
    }

    return ColoredBox(
      color: t.bg,
      child: RefreshIndicator(
        color: t.accent,
        backgroundColor: t.surface2,
        edgeOffset: headerExtent,
        onRefresh: _handleRefresh,
        child: CustomScrollView(
          key: const PageStorageKey('music-recommended'),
          physics: const AlwaysScrollableScrollPhysics(),
          slivers: slivers,
        ),
      ),
    );
  }
}

/// Formats a human-friendly localized greeting for [ctx] (e.g. «Добрый вечер · В наушниках»).
String formatContextGreeting(AppLocalizations l10n, ListeningContext ctx) {
  final timeGreeting = switch (ctx.dayPart) {
    DayPart.morning => l10n.musicRecGreetingMorning,
    DayPart.day => l10n.musicRecGreetingDay,
    DayPart.evening => l10n.musicRecGreetingEvening,
    DayPart.night => l10n.musicRecGreetingNight,
  };
  final outputLabel = switch (ctx.output) {
    AudioOutput.headphones => l10n.playerOutputHeadphones,
    AudioOutput.bluetoothSpeaker => l10n.playerOutputBluetoothSpeaker,
    AudioOutput.car => l10n.playerOutputCar,
    AudioOutput.speaker => l10n.playerOutputSpeaker,
    AudioOutput.unknown => null,
  };
  final placeLabel = switch (ctx.place) {
    Place.home => l10n.playerPlaceHome,
    Place.work => l10n.playerPlaceWork,
    Place.onTheRoad => l10n.playerPlaceOnTheRoad,
    Place.otherCity => l10n.playerPlaceOtherCity,
    Place.abroad => l10n.playerPlaceAbroad,
    Place.other || Place.unknown => null,
  };
  final detail = outputLabel ?? placeLabel ?? l10n.musicRecContextForMood;
  return l10n.commonMetaJoin(timeGreeting, detail);
}

class _ContextHeroCard extends StatelessWidget {
  const _ContextHeroCard({
    required this.context,
    required this.onStartWave,
  });

  final ListeningContext context;
  final VoidCallback onStartWave;

  @override
  Widget build(BuildContext buildContext) {
    final l10n = buildContext.l10n;
    final t = buildContext.tokens;
    final greeting = formatContextGreeting(l10n, context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(AppSpacing.gutter, AppSpacing.s8, AppSpacing.gutter, AppSpacing.s12),
      child: DecoratedBox(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [t.accentCard, t.surface1],
          ),
          borderRadius: AppRadii.all(AppRadii.r16),
          border: Border.all(color: t.outline),
        ),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: AppSpacing.s16, vertical: AppSpacing.s14),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      greeting,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: AppTypography.cardTitleL.copyWith(color: t.textPrimary),
                    ),
                    const SizedBox(height: AppSpacing.s2),
                    Text(
                      l10n.musicRecHeroSubtitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppTypography.meta.copyWith(color: t.textSecondary),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: AppSpacing.s12),
              Flexible(
                child: AppPill(
                  label: l10n.musicWave,
                  icon: Icons.auto_awesome,
                  variant: AppPillVariant.accent,
                  onTap: onStartWave,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _MoodFilterStrip extends StatelessWidget {
  const _MoodFilterStrip({
    required this.moods,
    required this.selectedMood,
    required this.language,
    required this.onSelectForYou,
    required this.onToggleMood,
  });

  final List<RecommendedMoodChip> moods;
  final String? selectedMood;
  final String language;
  final VoidCallback onSelectForYou;
  final ValueChanged<String> onToggleMood;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final textScale = MediaQuery.textScalerOf(context).scale(1.0).clamp(1.0, 2.2);
    return SizedBox(
      height: (AppSizes.filterChipHeight * math.max(1.0, textScale) + AppSpacing.s6).ceilToDouble(),
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: AppSpacing.gutter),
        itemCount: moods.length + 1,
        separatorBuilder: (_, _) => const SizedBox(width: AppSpacing.chipGap),
        itemBuilder: (context, index) {
          if (index == 0) {
            final active = selectedMood == null;
            return Center(
              child: AppPill(
                label: l10n.musicRecMoodForYou,
                variant: active ? AppPillVariant.inverted : AppPillVariant.neutral,
                selected: active,
                onTap: onSelectForYou,
              ),
            );
          }
          final mood = moods[index - 1];
          final active = selectedMood == mood.id;
          return Center(
            child: AppPill(
              label: mood.label(language),
              variant: active ? AppPillVariant.inverted : AppPillVariant.neutral,
              selected: active,
              onTap: () => onToggleMood(mood.id),
            ),
          );
        },
      ),
    );
  }
}

class _SectionTitleRow extends StatelessWidget {
  const _SectionTitleRow({
    required this.title,
    this.subtitle,
    this.actionLabel,
    this.onAction,
  });

  final String title;
  final String? subtitle;
  final String? actionLabel;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return Padding(
      padding: const EdgeInsets.fromLTRB(AppSpacing.gutter, AppSpacing.s18, AppSpacing.gutter, AppSpacing.s10),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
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
                    style: AppTypography.sectionTitle.copyWith(color: t.textPrimary),
                  ),
                ),
                if (subtitle != null) ...[
                  const SizedBox(height: AppSpacing.s2),
                  Text(
                    subtitle!,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppTypography.small.copyWith(color: t.textSecondary),
                  ),
                ],
              ],
            ),
          ),
          if (actionLabel != null && onAction != null) ...[
            const SizedBox(width: AppSpacing.s10),
            Flexible(
              child: AppPill(
                label: actionLabel!,
                height: 32,
                variant: AppPillVariant.neutral,
                onTap: onAction,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _QuickPicksSection extends StatelessWidget {
  const _QuickPicksSection({
    required this.title,
    required this.subtitle,
    required this.tracks,
    required this.language,
    required this.controller,
    required this.callbacks,
    required this.onPlayAll,
    required this.onTapTrack,
  });

  static const int _rowsPerColumn = 4;

  final String title;
  final String subtitle;
  final List<RecommendedTrack> tracks;
  final String language;
  final PageController controller;
  final MusicCallbacks callbacks;
  final VoidCallback onPlayAll;
  final ValueChanged<int> onTapTrack;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final pages = <List<RecommendedTrack>>[];
    for (var i = 0; i < tracks.length; i += _rowsPerColumn) {
      pages.add(tracks.sublist(i, math.min(i + _rowsPerColumn, tracks.length)));
    }
    final rowsInTallest = pages.isEmpty ? 0 : pages.first.length;
    final textScale = MediaQuery.textScalerOf(context).scale(1.0).clamp(1.0, 2.2);
    final rowHeight = (AppSizes.trackRowCompact * math.max(1.0, textScale * 0.85)).ceilToDouble();
    final gridHeight = rowsInTallest * rowHeight;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _SectionTitleRow(
          title: title,
          subtitle: subtitle,
          actionLabel: l10n.musicRecPlayAll,
          onAction: onPlayAll,
        ),
        SizedBox(
          height: gridHeight,
          child: PageView.builder(
            controller: controller,
            padEnds: false,
            itemCount: pages.length,
            itemBuilder: (context, pageIndex) {
              final column = pages[pageIndex];
              return Padding(
                padding: EdgeInsets.only(
                  left: pageIndex == 0 ? AppSpacing.gutter : AppSpacing.s8,
                  right: pageIndex == pages.length - 1 ? AppSpacing.gutter : AppSpacing.s4,
                ),
                child: Column(
                  children: [
                    for (final rec in column)
                      SizedBox(
                        height: rowHeight,
                        child: _QuickPickTile(
                          key: ValueKey('quick-pick-${rec.item.track.id}'),
                          rec: rec,
                          language: language,
                          callbacks: callbacks,
                          onTap: () => onTapTrack(rec.item.track.id),
                        ),
                      ),
                  ],
                ),
              );
            },
          ),
        ),
      ],
    );
  }
}

class _QuickPickTile extends ConsumerWidget {
  const _QuickPickTile({
    super.key,
    required this.rec,
    required this.language,
    required this.callbacks,
    required this.onTap,
  });

  final RecommendedTrack rec;
  final String language;
  final MusicCallbacks callbacks;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final t = context.tokens;
    final item = rec.item;
    final track = item.track;
    final id = track.id;
    final playing = ref.watch(musicCurrentTrackIdProvider.select((current) => current == id));
    final selecting = ref.watch(musicSelectionProvider.select((s) => s.isNotEmpty));
    final selected = ref.watch(musicSelectionProvider.select((s) => s.contains(id)));

    final artist = musicArtistName(l10n, track.displayArtist);
    final tag = switch (rec.hint) {
      RecoHint.newForYou => l10n.commonNewForYou,
      RecoHint.longNotHeard => l10n.playerLongNotHeard,
      RecoHint.none => rec.moodLabel(language),
    };
    final subtitle = tag == null ? artist : l10n.commonMetaJoin(artist, tag);

    return Material(
      color: selected ? t.accentTint : Colors.transparent,
      borderRadius: AppRadii.all(AppRadii.r10),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: selecting ? () => ref.read(musicSelectionProvider.notifier).toggle(id) : onTap,
        onLongPress: () => ref.read(musicSelectionProvider.notifier).toggle(id),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: AppSpacing.s4, vertical: AppSpacing.s4),
          child: Row(
            children: [
              TrackCover(
                coverRef: track.coverRef,
                audioPath: track.path,
                size: AppSizes.cover,
                radius: AppRadii.r8,
                seed: track.album.isNotEmpty ? track.album : track.title,
              ),
              const SizedBox(width: AppSpacing.rowGap),
              Expanded(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      track.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppTypography.listTitle.copyWith(color: playing ? t.accent : t.textPrimary),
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
              if (!selecting)
                AppIconButton(
                  icon: Icons.more_vert,
                  semanticLabel: l10n.commonTrackActions,
                  width: AppSizes.overflowButtonWidth,
                  iconSize: AppSizes.iconS,
                  color: t.textSecondary,
                  onPressed: () => showTrackActionsSheet(context, item: item, callbacks: callbacks),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _MixesCarousel extends StatelessWidget {
  const _MixesCarousel({
    required this.mixes,
    required this.language,
    required this.onPlayMix,
  });

  final List<RecommendedMix> mixes;
  final String language;
  final void Function(RecommendedMix mix, String title) onPlayMix;

  static const double _cardWidth = 156;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final textScale = MediaQuery.textScalerOf(context).scale(1.0).clamp(1.0, 2.2);
    final listHeight = _cardWidth + (66 * textScale).ceilToDouble();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _SectionTitleRow(title: l10n.musicRecMixesTitle),
        SizedBox(
          height: listHeight,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: AppSpacing.gutter),
            itemCount: mixes.length,
            separatorBuilder: (_, _) => const SizedBox(width: AppSpacing.s12),
            itemBuilder: (context, index) {
              final mix = mixes[index];
              final (title, subtitle, icon) = _mixMeta(l10n, mix, language);
              return _MixCard(
                key: ValueKey('rec-mix-${mix.kind.name}-$index'),
                mix: mix,
                title: title,
                subtitle: subtitle,
                icon: icon,
                width: _cardWidth,
                onTap: () => onPlayMix(mix, title),
              );
            },
          ),
        ),
      ],
    );
  }

  (String, String, IconData) _mixMeta(AppLocalizations l10n, RecommendedMix mix, String language) {
    final countText = l10n.commonTracks(mix.tracks.length);
    return switch (mix.kind) {
      RecommendedMixKind.moment => (
          l10n.musicRecMixMomentTitle,
          l10n.commonMetaJoin(countText, l10n.musicRecMixMomentSubtitle),
          Icons.auto_awesome,
        ),
      RecommendedMixKind.longNotHeard => (
          l10n.musicRecMixLongNotHeardTitle,
          l10n.commonMetaJoin(countText, l10n.musicRecMixLongNotHeardSubtitle),
          Icons.history,
        ),
      RecommendedMixKind.fresh => (
          l10n.musicRecMixFreshTitle,
          l10n.commonMetaJoin(countText, l10n.musicRecMixFreshSubtitle),
          Icons.fiber_new_rounded,
        ),
      RecommendedMixKind.mood => (
          l10n.musicRecMixMoodTitle(mix.moodLabel(language) ?? ''),
          l10n.commonMetaJoin(countText, l10n.musicRecMixMoodSubtitle),
          Icons.graphic_eq_rounded,
        ),
    };
  }
}

class _MixCard extends StatelessWidget {
  const _MixCard({
    super.key,
    required this.mix,
    required this.title,
    required this.subtitle,
    required this.icon,
    required this.width,
    required this.onTap,
  });

  final RecommendedMix mix;
  final String title;
  final String subtitle;
  final IconData icon;
  final double width;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final t = context.tokens;
    final accent = t.moodAccents[mix.accentIndex % t.moodAccents.length];

    return Semantics(
      button: true,
      label: l10n.musicRecMixPlayLabel(title),
      child: SizedBox(
        width: width,
        child: Material(
          color: Colors.transparent,
          borderRadius: AppRadii.all(AppRadii.r14),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: onTap,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SizedBox(
                  width: width,
                  height: width,
                  child: ClipRRect(
                    borderRadius: AppRadii.all(AppRadii.r14),
                    child: Stack(
                      fit: StackFit.expand,
                      children: [
                        _MixArtwork(tracks: mix.tracks, size: width),
                        DecoratedBox(
                          decoration: BoxDecoration(
                            gradient: LinearGradient(
                              begin: Alignment.topCenter,
                              end: Alignment.bottomCenter,
                              colors: [
                                Colors.black.withValues(alpha: 0.12),
                                Colors.transparent,
                                Colors.black.withValues(alpha: 0.45),
                              ],
                              stops: const [0.0, 0.45, 1.0],
                            ),
                          ),
                        ),
                        Positioned(
                          top: AppSpacing.s8,
                          left: AppSpacing.s8,
                          child: Container(
                            width: 28,
                            height: 28,
                            decoration: BoxDecoration(
                              color: t.glass,
                              borderRadius: AppRadii.all(AppRadii.r8),
                            ),
                            child: Icon(icon, size: AppSizes.iconXS, color: accent),
                          ),
                        ),
                        Positioned(
                          right: AppSpacing.s8,
                          bottom: AppSpacing.s8,
                          child: Container(
                            width: 36,
                            height: 36,
                            decoration: BoxDecoration(
                              color: t.accent,
                              shape: BoxShape.circle,
                            ),
                            child: Icon(Icons.play_arrow_rounded, size: AppSizes.iconM, color: t.textOnLight),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: AppSpacing.s8),
                Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppTypography.cardTitle.copyWith(color: t.textPrimary),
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
      ),
    );
  }
}

class _MixArtwork extends StatelessWidget {
  const _MixArtwork({required this.tracks, required this.size});

  final List<TrackListItem> tracks;
  final double size;

  @override
  Widget build(BuildContext context) {
    if (tracks.length >= 4) {
      final half = size / 2;
      return Column(
        children: [
          Row(
            children: [
              _cell(tracks[0].track, half),
              _cell(tracks[1].track, half),
            ],
          ),
          Row(
            children: [
              _cell(tracks[2].track, half),
              _cell(tracks[3].track, half),
            ],
          ),
        ],
      );
    }
    final first = tracks.first.track;
    return TrackCover(
      coverRef: first.coverRef,
      audioPath: first.path,
      size: size,
      radius: 0,
      seed: first.album.isNotEmpty ? first.album : first.title,
    );
  }

  Widget _cell(Track track, double cellSize) => TrackCover(
        coverRef: track.coverRef,
        audioPath: track.path,
        size: cellSize,
        radius: 0,
        seed: track.album.isNotEmpty ? track.album : track.title,
      );
}

class _RecommendedMessage extends StatelessWidget {
  const _RecommendedMessage(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.all(AppSpacing.s32),
        child: Align(
          alignment: Alignment.topCenter,
          child: Text(
            text,
            textAlign: TextAlign.center,
            style: AppTypography.body.copyWith(color: context.tokens.textSecondary),
          ),
        ),
      );
}
