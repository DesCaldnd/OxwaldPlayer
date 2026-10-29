import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:oxwald_core/oxwald_core.dart';

import '../../domain/providers.dart';
import '../../domain/stats.dart';
import '../../l10n/l10n.dart';
import '../../domain/cover_image_cache.dart';
import '../../ui/theme/app_theme.dart';
import '../../ui/widgets/widgets.dart';
import 'stats_charts.dart';
import 'stats_format.dart';
import 'stats_providers.dart';
import 'stats_screen.dart';
import 'stats_widgets.dart';

/// Overall context peakedness above which the profile is called «выраженный».
const double distinctProfilePeakedness = 0.2;

/// Track info / stats (§9.3, screen 18).
class TrackStatsScreen extends ConsumerWidget {
  const TrackStatsScreen({super.key, required this.trackId, this.onPlay, this.onWave});

  static const String routePattern = '/track/:id/stats';
  static String location(int trackId) => '/track/$trackId/stats';

  final int trackId;

  /// Plays similar tracks; defaults to [PlaybackFacade.playTracks].
  final StatsPlayCallback? onPlay;

  /// «Волна от этого трека»; defaults to playing the track as a recommendations source.
  final ValueChanged<int>? onWave;

  Future<void> _play(WidgetRef ref, List<int> ids, int index) async {
    if (onPlay != null) return onPlay!(ids, index);
    await ref.read(playbackProvider).playTracks(ids, startIndex: index);
  }

  Future<void> _wave(WidgetRef ref) async {
    if (onWave != null) return onWave!(trackId);
    await ref.read(playbackProvider).playTracks([trackId], source: PlaySource.recommendations);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = context.tokens;
    final l10n = context.l10n;
    final track = ref.watch(statsTrackProvider(trackId));
    final stats = ref.watch(trackStatsProvider(trackId));
    final repo = ref.watch(statsRepositoryProvider);
    final locale = Localizations.localeOf(context).toLanguageTag();
    final dates = StatsDates(repo.timeZone, locale);

    final Widget body;
    if (track.hasError || stats.hasError) {
      body = _Message(text: l10n.statsLoadError);
    } else if (!track.hasValue || !stats.hasValue) {
      body = const Padding(
        padding: EdgeInsets.all(AppSpacing.s32),
        child: Center(child: CircularProgressIndicator()),
      );
    } else if (track.value == null) {
      body = _Message(text: l10n.trackStatsNotFound);
    } else {
      body = _content(context, ref, track.value!, stats.value!, dates, locale);
    }
    return Scaffold(
      backgroundColor: t.bg,
      body: ListView(
        padding: const EdgeInsets.only(bottom: AppSpacing.s28),
        children: [
          StatsAppBar(title: l10n.trackStatsTitle, backLabel: l10n.commonBack),
          body,
        ],
      ),
    );
  }

  Widget _content(BuildContext context, WidgetRef ref, Track track, TrackStats s, StatsDates dates, String locale) {
    final t = context.tokens;
    final l10n = context.l10n;
    final now = ref.read(statsClockProvider)();
    final meta = [
      if (track.artist.isNotEmpty) track.artist,
      if (track.album.isNotEmpty) track.album,
      if (track.durationMs > 0) formatClock(track.durationMs),
    ].join(' · ');
    final audio = formatAudioMeta(track, locale, l10n);
    final monthly = [for (final b in s.monthly) b.listens.toDouble()];
    final monthLabels = [for (final b in s.monthly) dates.month(b.startMs)];
    var peak = 0;
    for (var i = 1; i < monthly.length; i++) {
      if (monthly[i] > monthly[peak]) peak = i;
    }
    String listens(double v) => l10n.statsListensCount(v.round());
    final completion = s.completionRate;
    final caption = AppTypography.meta.copyWith(color: t.textSecondary);

    Widget pad(Widget child, {double top = AppSpacing.s12}) =>
        Padding(padding: EdgeInsets.fromLTRB(AppSpacing.gutter, top, AppSpacing.gutter, 0), child: child);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        pad(
          top: AppSpacing.s16,
          Row(
            children: [
              TrackCover(
                size: 72,
                radius: AppRadii.r12,
                seed: track.album.isNotEmpty ? track.album : track.title,
                coverRef: track.coverRef,
                audioPath: track.path,
                resolution: CoverSize.full,
              ),
              const SizedBox(width: AppSpacing.s14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(track.title, style: AppTypography.sheetTitle.copyWith(color: t.textPrimary)),
                    if (meta.isNotEmpty)
                      Text(meta, style: AppTypography.rowLabel.copyWith(fontSize: 13.5, color: t.textSecondary)),
                    if (audio.isNotEmpty) Text(audio, style: AppTypography.small.copyWith(color: t.textTertiary)),
                  ],
                ),
              ),
            ],
          ),
        ),
        pad(
          top: AppSpacing.s16,
          StatTileRow(
            tiles: [
              StatTile(value: formatCount(s.listens, locale), label: l10n.trackStatsPlaysLabel(s.listens)),
              StatTile(value: formatListened(s.totalMs, l10n), label: l10n.trackStatsTotalLabel),
              StatTile(value: formatCount(s.quickSkips, locale), label: l10n.trackStatsQuickSkipsLabel(s.quickSkips)),
            ],
          ),
        ),
        pad(
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            spacing: AppSpacing.s12,
            runSpacing: AppSpacing.s4,
            children: [
              Text(
                l10n.trackStatsFirst(s.firstListenMs == null ? l10n.trackStatsNever : dates.full(s.firstListenMs!)),
                style: caption,
              ),
              Text(
                l10n.trackStatsLast(
                  s.lastListenMs == null ? l10n.trackStatsNever : dates.relative(s.lastListenMs!, now, l10n),
                ),
                style: caption,
              ),
            ],
          ),
        ),
        if (completion != null)
          pad(
            StatsShareRow(
              key: const ValueKey('trackCompletion'),
              ratio: completion,
              caption: l10n.trackStatsCompletion(percentOf(completion)),
              percentText: '',
            ),
          ),
        if (monthly.isNotEmpty)
          pad(
            BarChartCard(
              key: const ValueKey('trackMonthly'),
              title: l10n.trackStatsByMonth,
              values: monthly,
              labels: monthLabels,
              valueLabel: listens,
              color: t.accentMuted,
              gap: 6,
              emptyText: l10n.statsPeriodEmpty,
              semanticsLabel: l10n.statsChartSemantics(
                l10n.trackStatsByMonth,
                listens(monthly.fold<double>(0, (a, b) => a + b)),
                listens(monthly[peak]),
                dates.monthYear(s.monthly[peak].startMs),
              ),
            ),
          ),
        pad(_ContextCard(profile: s.context)),
        if (s.mood != null)
          pad(
            StatsCard(
              key: const ValueKey('trackMood'),
              title: l10n.trackStatsMood,
              child: MoodMiniMap(
                semanticsLabel: l10n.trackStatsMoodSemantics(
                  moodAreaLabel(moodAreaOf(s.mood!.valence, s.mood!.arousal), l10n),
                ),
                dots: [
                  MoodDot(
                    s.mood!.valence,
                    s.mood!.arousal,
                    0.4,
                    moodColorOf(context, moodAreaOf(s.mood!.valence, s.mood!.arousal)),
                  ),
                ],
              ),
            ),
          ),
        if (s.similar.isNotEmpty) ...[
          pad(
            top: AppSpacing.s16,
            Semantics(
              header: true,
              child: Text(l10n.trackStatsSimilar, style: AppTypography.cardTitle.copyWith(color: t.textPrimary)),
            ),
          ),
          for (var i = 0; i < s.similar.length; i++)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: AppSpacing.gutter),
              child: StatsTrackRow(
                key: ValueKey('similar-${s.similar[i].id}'),
                title: s.similar[i].title,
                subtitle: s.similar[i].artist,
                coverSeed: s.similar[i].album.isNotEmpty ? s.similar[i].album : s.similar[i].title,
                coverRef: s.similar[i].coverRef,
                audioPath: s.similar[i].path,
                onTap: () => _play(ref, [for (final x in s.similar) x.id], i),
                onPlay: () => _play(ref, [for (final x in s.similar) x.id], i),
                playLabel: l10n.statsPlayTrack(s.similar[i].title),
              ),
            ),
        ],
        pad(
          top: AppSpacing.s16,
          ConstrainedBox(
            constraints: const BoxConstraints(minHeight: AppSizes.hitTarget),
            child: FilledButton.icon(
              key: const ValueKey('trackWave'),
              style: FilledButton.styleFrom(
                backgroundColor: t.surface2,
                foregroundColor: t.textPrimary,
                shape: RoundedRectangleBorder(borderRadius: AppRadii.all(AppRadii.r12)),
                textStyle: AppTypography.button,
              ),
              onPressed: () => _wave(ref),
              icon: const Icon(Icons.auto_awesome_outlined, size: AppSizes.iconXS),
              label: Text(l10n.trackStatsWaveFromTrack),
            ),
          ),
        ),
      ],
    );
  }
}

class _Message extends StatelessWidget {
  const _Message({required this.text});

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

/// ContextBreakdownCard (47): «Когда вы его слушаете» from [ContextProfile.topContexts].
class _ContextCard extends StatelessWidget {
  const _ContextCard({required this.profile});

  final ContextProfile profile;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final l10n = context.l10n;
    final rows = profile.total <= 0 ? const <ContextHighlight>[] : profile.topContexts();
    final large = statsLargeText(context);
    final label = AppTypography.meta.copyWith(color: t.textSecondaryStrong);
    return Container(
      key: const ValueKey('trackContext'),
      padding: const EdgeInsets.all(AppSpacing.s14),
      decoration: BoxDecoration(color: t.accentCard, borderRadius: AppRadii.all(AppRadii.r16)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Semantics(
            header: true,
            child: Text(l10n.trackStatsWhenYouListen, style: AppTypography.cardTitle.copyWith(color: t.textPrimary)),
          ),
          const SizedBox(height: AppSpacing.s10),
          if (rows.isEmpty)
            Text(l10n.trackStatsContextEmpty, style: AppTypography.caption.copyWith(color: t.textSecondary))
          else ...[
            for (final h in rows)
              Builder(
                builder: (context) {
                  final name = contextHighlightLabel(h, l10n);
                  final pct = percentOf(h.share);
                  final bar = ShareBar(ratio: h.share, color: t.accent, trackColor: t.accentCardInner);
                  final pctText = Text(
                    l10n.commonPercent(pct),
                    textAlign: TextAlign.right,
                    style: AppTypography.meta.copyWith(color: t.textSecondary),
                  );
                  return Semantics(
                    label: l10n.trackStatsContextRow(name, pct),
                    container: true,
                    excludeSemantics: true,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: AppSpacing.s4),
                      child: large
                          ? Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  children: [
                                    Expanded(child: Text(name, style: label)),
                                    pctText,
                                  ],
                                ),
                                const SizedBox(height: AppSpacing.s4),
                                bar,
                              ],
                            )
                          : Row(
                              children: [
                                SizedBox(width: 110, child: Text(name, style: label)),
                                const SizedBox(width: AppSpacing.s10),
                                Expanded(child: bar),
                                SizedBox(width: 44, child: pctText),
                              ],
                            ),
                    ),
                  );
                },
              ),
            const SizedBox(height: AppSpacing.s8),
            Text(
              profile.overallPeakedness() >= distinctProfilePeakedness
                  ? l10n.trackStatsProfileStrong
                  : l10n.trackStatsProfileWeak,
              style: AppTypography.caption.copyWith(color: t.textSecondary),
            ),
          ],
        ],
      ),
    );
  }
}
