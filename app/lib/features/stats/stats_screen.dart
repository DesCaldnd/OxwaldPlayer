import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:oxwald_core/oxwald_core.dart';

import '../../domain/providers.dart';
import '../../domain/stats.dart';
import '../../l10n/l10n.dart';
import '../../ui/theme/app_theme.dart';
import '../../ui/widgets/widgets.dart';
import 'stats_charts.dart';
import 'stats_format.dart';
import 'stats_providers.dart';
import 'stats_widgets.dart';
import 'track_stats_screen.dart';

/// «Забытые любимые»: listened a lot but not for this many days (matches oxwald_stats default).
const int forgottenFavoriteDays = 90;

/// Plays [trackIds] starting at [index].
typedef StatsPlayCallback = Future<void> Function(List<int> trackIds, int index);

/// Statistics screen (§9.3, screen 17).
///
/// As a pushed route (`/stats`) it shows a back button; as a tab root (no route to pop) it shows the
/// «Я» header with the optional transfer / settings actions.
class StatsScreen extends ConsumerStatefulWidget {
  const StatsScreen({
    super.key,
    this.onPlay,
    this.onDelete,
    this.onOpenTrack,
    this.onOpenTransfer,
    this.onOpenSettings,
  });

  static const String location = '/stats';

  /// Defaults to [PlaybackFacade.playTracks].
  final StatsPlayCallback? onPlay;

  /// Deletes a never-opened track; defaults to a confirmation + [LibraryRepository.deleteFiles].
  final Future<void> Function(Track track)? onDelete;

  /// Opens the track info; defaults to pushing [TrackStatsScreen.location].
  final ValueChanged<int>? onOpenTrack;
  final VoidCallback? onOpenTransfer;
  final VoidCallback? onOpenSettings;

  @override
  ConsumerState<StatsScreen> createState() => _StatsScreenState();
}

enum _TopTab { tracks, artists, albums, folders }

class _StatsScreenState extends ConsumerState<StatsScreen> {
  _TopTab _tab = _TopTab.artists;
  int _neverShown = 0;
  bool _forgottenOpen = false;

  static const _page = 10;

  Future<void> _play(List<int> ids, int index) async {
    if (widget.onPlay != null) return widget.onPlay!(ids, index);
    await ref.read(playbackProvider).playTracks(ids, startIndex: index);
  }

  void _openTrack(int id) {
    if (widget.onOpenTrack != null) return widget.onOpenTrack!(id);
    GoRouter.maybeOf(context)?.push<void>(TrackStatsScreen.location(id));
  }

  Future<void> _delete(Track track) async {
    if (widget.onDelete != null) {
      await widget.onDelete!(track);
    } else {
      final l10n = context.l10n;
      final ok = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: Text(l10n.musicDeleteConfirmTitle(1)),
          content: Text(l10n.musicDeleteConfirmBody),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(l10n.commonCancel)),
            TextButton(onPressed: () => Navigator.pop(ctx, true), child: Text(l10n.commonDelete)),
          ],
        ),
      );
      if (ok != true) return;
      await ref.read(libraryRepositoryProvider).deleteFiles([track.id]);
    }
    if (mounted) ref.invalidate(userStatsProvider);
  }

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final l10n = context.l10n;
    final sel = ref.watch(statsSelectionProvider);
    final async = ref.watch(userStatsProvider(sel));
    final repo = ref.watch(statsRepositoryProvider);
    final locale = Localizations.localeOf(context).toLanguageTag();
    final dates = StatsDates(repo.timeZone, locale);
    final pushed = ModalRoute.of(context)?.canPop ?? false;

    return Scaffold(
      backgroundColor: t.bg,
      body: ListView(
        key: const PageStorageKey<String>('stats'),
        padding: EdgeInsets.only(bottom: context.contentBottomOf(AppSpacing.s28)),
        children: [
          if (pushed)
            StatsAppBar(title: l10n.statsScreenTitle, backLabel: l10n.commonBack)
          else
            TabRootHeader(
              title: l10n.statsTitle,
              actions: [
                if (widget.onOpenTransfer != null)
                  AppIconButton(
                    icon: Icons.swap_horiz_rounded,
                    semanticLabel: l10n.statsTransfer,
                    onPressed: widget.onOpenTransfer,
                  ),
                if (widget.onOpenSettings != null)
                  AppIconButton(
                    icon: Icons.settings_outlined,
                    semanticLabel: l10n.statsSettings,
                    onPressed: widget.onOpenSettings,
                  ),
              ],
            ),
          _PeriodChips(selection: sel),
          _PeriodNavigator(selection: sel, range: async.value?.range, dates: dates),
          ...switch (async) {
            AsyncData(:final value) => _blocks(context, value, sel, dates, locale),
            AsyncError() => [
              Padding(
                padding: const EdgeInsets.all(AppSpacing.s32),
                child: Column(
                  children: [
                    Text(
                      l10n.statsLoadError,
                      textAlign: TextAlign.center,
                      style: AppTypography.body.copyWith(color: t.textSecondary),
                    ),
                    const SizedBox(height: AppSpacing.s12),
                    TextButton(onPressed: () => ref.invalidate(userStatsProvider(sel)), child: Text(l10n.statsRetry)),
                  ],
                ),
              ),
            ],
            _ => const [
              Padding(
                padding: EdgeInsets.all(AppSpacing.s32),
                child: Center(child: CircularProgressIndicator()),
              ),
            ],
          },
        ],
      ),
    );
  }

  List<Widget> _blocks(BuildContext context, UserStats s, StatsSelection sel, StatsDates dates, String locale) {
    final l10n = context.l10n;
    final t = context.tokens;
    final empty = s.totalListenedMs == 0 && s.listens == 0;
    Widget pad(Widget child, {double top = AppSpacing.s12}) =>
        Padding(padding: EdgeInsets.fromLTRB(AppSpacing.gutter, top, AppSpacing.gutter, 0), child: child);

    return [
      pad(
        StatTileRow(
          tiles: [
            StatTile(value: formatListened(s.totalListenedMs, l10n), label: l10n.statsListenedLabel),
            StatTile(value: formatCount(s.listens, locale), label: l10n.statsPlaysLabel(s.listens)),
            StatTile(value: formatCount(s.uniqueTracks, locale), label: l10n.statsUniqueTracksLabel(s.uniqueTracks)),
          ],
        ),
      ),
      if (empty)
        pad(
          StatsCard(
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: AppSpacing.s16),
              child: Center(
                child: Text(
                  l10n.statsPeriodEmpty,
                  key: const ValueKey('statsPeriodEmpty'),
                  textAlign: TextAlign.center,
                  style: AppTypography.meta.copyWith(color: t.textTertiary),
                ),
              ),
            ),
          ),
        )
      else ...[
        pad(_chart(context, s, sel, dates, locale)),
        pad(_MoodMapCard(points: s.moodMap)),
        pad(_topsCard(context, s)),
        pad(_HeatmapCard(heatmap: s.heatmap, dates: dates)),
      ],
      pad(
        StatsCard(
          title: l10n.statsLibraryShareTitle,
          child: StatsShareRow(
            ratio: s.libraryShare.ratio,
            caption: l10n.statsLibraryShareCaption(s.libraryShare.listened, l10n.commonTracks(s.libraryShare.total)),
            percentText: l10n.commonPercent(percentOf(s.libraryShare.ratio)),
          ),
        ),
      ),
      if (s.audiobooks.listenedMs > 0 || s.audiobooks.finishedCount > 0) pad(_audiobooks(context, s, locale)),
      pad(_neverOpened(context, s)),
      pad(_forgotten(context, s, dates)),
    ];
  }

  Widget _chart(BuildContext context, UserStats s, StatsSelection sel, StatsDates dates, String locale) {
    final l10n = context.l10n;
    final g = s.granularity;
    final values = [for (final b in s.chart) bucketValue(b, g)];
    final labels = [for (final b in s.chart) dates.bucket(b.startMs, g)];
    final title = g == ChartGranularity.day ? l10n.statsMinutesPerDay : l10n.statsHoursPerMonth;
    String valueLabel(double v) =>
        g == ChartGranularity.day ? l10n.commonDurationM(v.round()) : formatHours(v, locale, l10n);
    var peak = 0;
    for (var i = 1; i < values.length; i++) {
      if (values[i] > values[peak]) peak = i;
    }
    final semantics = values.isEmpty
        ? title
        : l10n.statsChartSemantics(
            title,
            formatListened(s.totalListenedMs, l10n),
            valueLabel(values[peak]),
            labels[peak],
          );
    return BarChartCard(
      key: const ValueKey('statsChart'),
      title: title,
      values: values,
      labels: labels,
      valueLabel: valueLabel,
      semanticsLabel: semantics,
      color: context.tokens.accent,
      recentCount: g == ChartGranularity.day && sel.shift == 0 ? math.min(4, values.length) : 0,
      gap: g == ChartGranularity.day ? 3 : 6,
      emptyText: l10n.statsPeriodEmpty,
    );
  }

  Widget _topsCard(BuildContext context, UserStats s) {
    final l10n = context.l10n;
    final t = context.tokens;
    final rows = <({String name, int ms, int? trackId})>[
      ...switch (_tab) {
        _TopTab.tracks => [
          for (final e in s.topTracks)
            (
              name: e.key.artist.isEmpty ? e.key.title : l10n.commonMetaJoin(e.key.title, e.key.artist),
              ms: e.listenedMs,
              trackId: e.key.id,
            ),
        ],
        _TopTab.artists => [
          for (final e in s.topArtists)
            (name: e.key.isEmpty ? l10n.musicUnknownArtist : e.key, ms: e.listenedMs, trackId: null),
        ],
        _TopTab.albums => [
          for (final e in s.topAlbums)
            (
              name: e.key.album.isEmpty
                  ? l10n.musicUnknownAlbum
                  : (e.key.artist.isEmpty ? e.key.album : l10n.commonMetaJoin(e.key.album, e.key.artist)),
              ms: e.listenedMs,
              trackId: null,
            ),
        ],
        _TopTab.folders => [for (final e in s.topFolders) (name: _folderName(e.key), ms: e.listenedMs, trackId: null)],
      },
    ].take(5).toList();

    final tabs = [
      (_TopTab.tracks, l10n.statsTopTracksTab),
      (_TopTab.artists, l10n.statsTopArtistsTab),
      (_TopTab.albums, l10n.statsTopAlbumsTab),
      (_TopTab.folders, l10n.statsTopFoldersTab),
    ];
    return StatsCard(
      key: const ValueKey('statsTops'),
      title: l10n.statsTops,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: AppSpacing.s6,
            runSpacing: AppSpacing.s6,
            children: [
              for (final (tab, label) in tabs)
                AppPill(
                  key: ValueKey('statsTopTab-${tab.name}'),
                  label: label,
                  height: 32,
                  variant: tab == _tab ? AppPillVariant.inverted : AppPillVariant.neutral,
                  onTap: () => setState(() => _tab = tab),
                ),
            ],
          ),
          const SizedBox(height: AppSpacing.s10),
          if (rows.isEmpty)
            Text(l10n.statsPeriodEmpty, style: AppTypography.meta.copyWith(color: t.textTertiary))
          else
            for (var i = 0; i < rows.length; i++)
              _RankedRow(
                rank: i + 1,
                name: rows[i].name,
                value: formatListened(rows[i].ms, l10n),
                onTap: rows[i].trackId == null ? null : () => _openTrack(rows[i].trackId!),
              ),
        ],
      ),
    );
  }

  static String _folderName(String path) {
    final parts = path.split('/').where((p) => p.isNotEmpty).toList();
    return parts.isEmpty ? path : parts.last;
  }

  Widget _audiobooks(BuildContext context, UserStats s, String locale) {
    final l10n = context.l10n;
    final t = context.tokens;
    final finished = s.audiobooks.finished;
    return StatsCard(
      key: const ValueKey('statsAudiobooks'),
      title: l10n.statsAudiobooks,
      color: t.bookCard,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: AppSpacing.s24,
            runSpacing: AppSpacing.s8,
            children: [
              _InlineStat(value: formatHours(s.audiobooks.hours, locale, l10n), label: l10n.statsListenedLabel),
              _InlineStat(
                value: formatCount(s.audiobooks.finishedCount, locale),
                label: l10n.statsBooksFinishedLabel(s.audiobooks.finishedCount),
              ),
            ],
          ),
          if (finished.isNotEmpty) ...[
            const SizedBox(height: AppSpacing.s6),
            Text(
              finished.map((b) => b.title).join(' · '),
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: AppTypography.caption.copyWith(color: t.bookTextSecondary),
            ),
          ],
        ],
      ),
    );
  }

  Widget _neverOpened(BuildContext context, UserStats s) {
    final l10n = context.l10n;
    final list = s.neverOpened;
    final open = _neverShown > 0;
    final shown = list.take(_neverShown).toList();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        StatsNavCard(
          key: const ValueKey('statsNeverOpened'),
          warn: true,
          title: l10n.statsNeverOpened,
          caption: list.isEmpty
              ? l10n.statsNeverOpenedEmpty
              : l10n.statsNeverOpenedCaption(l10n.commonTracks(list.length), percentOf(s.neverOpenedShare.ratio)),
          expanded: open,
          onTap: list.isEmpty ? null : () => setState(() => _neverShown = open ? 0 : _page),
        ),
        if (open) ...[
          for (final tr in shown)
            StatsTrackRow(
              key: ValueKey('never-${tr.id}'),
              title: tr.title,
              subtitle: tr.artist,
              coverSeed: tr.album.isNotEmpty ? tr.album : tr.title,
              coverRef: tr.coverRef,
              audioPath: tr.path,
              onPlay: () => _play([tr.id], 0),
              playLabel: l10n.statsPlayTrack(tr.title),
              onDelete: () => _delete(tr),
              deleteLabel: l10n.statsDeleteTrack(tr.title),
            ),
          if (list.length > shown.length)
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton(
                key: const ValueKey('statsNeverMore'),
                onPressed: () => setState(() => _neverShown += _page),
                child: Text(l10n.statsShowMore),
              ),
            ),
        ],
      ],
    );
  }

  Widget _forgotten(BuildContext context, UserStats s, StatsDates dates) {
    final l10n = context.l10n;
    final list = s.forgottenFavorites;
    final now = ref.read(statsClockProvider)();
    final ids = [for (final f in list) f.track.id];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        StatsNavCard(
          key: const ValueKey('statsForgotten'),
          title: l10n.statsForgottenFavorites,
          caption: list.isEmpty
              ? l10n.statsForgottenEmpty
              : l10n.statsForgottenCaption(l10n.commonTracks(list.length), forgottenFavoriteDays),
          expanded: _forgottenOpen,
          onTap: list.isEmpty ? null : () => setState(() => _forgottenOpen = !_forgottenOpen),
        ),
        if (_forgottenOpen)
          for (var i = 0; i < list.length; i++)
            StatsTrackRow(
              key: ValueKey('forgotten-${list[i].track.id}'),
              title: list[i].track.title,
              subtitle: [
                if (list[i].track.artist.isNotEmpty) list[i].track.artist,
                l10n.statsListensCount(list[i].listens),
                dates.relative(list[i].lastListenMs, now, l10n),
              ].join(' · '),
              coverSeed: list[i].track.album.isNotEmpty ? list[i].track.album : list[i].track.title,
              coverRef: list[i].track.coverRef,
              audioPath: list[i].track.path,
              onTap: () => _openTrack(list[i].track.id),
              onPlay: () => _play(ids, i),
              playLabel: l10n.statsPlayTrack(list[i].track.title),
            ),
      ],
    );
  }
}

class _PeriodChips extends ConsumerWidget {
  const _PeriodChips({required this.selection});

  final StatsSelection selection;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final labels = {
      StatsPeriod.week: l10n.statsWeek,
      StatsPeriod.month: l10n.statsMonth,
      StatsPeriod.year: l10n.statsYear,
      StatsPeriod.allTime: l10n.statsAllTime,
    };
    return Padding(
      padding: const EdgeInsets.fromLTRB(AppSpacing.gutter, AppSpacing.s14, AppSpacing.gutter, 0),
      child: Wrap(
        spacing: AppSpacing.chipGap,
        runSpacing: AppSpacing.chipGap,
        children: [
          for (final p in StatsPeriod.values)
            AppPill(
              key: ValueKey('statsPeriod-${p.name}'),
              label: labels[p]!,
              height: 32,
              variant: p == selection.period ? AppPillVariant.inverted : AppPillVariant.neutral,
              onTap: () => ref.read(statsSelectionProvider.notifier).select(p),
            ),
        ],
      ),
    );
  }
}

class _PeriodNavigator extends ConsumerWidget {
  const _PeriodNavigator({required this.selection, required this.range, required this.dates});

  final StatsSelection selection;
  final PeriodRange? range;
  final StatsDates dates;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (selection.period == StatsPeriod.allTime) return const SizedBox(height: AppSpacing.s4);
    final l10n = context.l10n;
    final t = context.tokens;
    final r = range;
    final label = r == null || r.startMs == null || r.endMs == null
        ? ''
        : selection.period == StatsPeriod.week
        ? l10n.statsRange(dates.dayMonth(r.startMs!), dates.dayMonth(r.endMs! - 1))
        : selection.period == StatsPeriod.month
        ? dates.monthYear(r.startMs!)
        : '${dates.wall(r.startMs!).year}';
    final notifier = ref.read(statsSelectionProvider.notifier);
    return Padding(
      padding: const EdgeInsets.fromLTRB(AppSpacing.s8, AppSpacing.s4, AppSpacing.s8, 0),
      child: Row(
        children: [
          AppIconButton(
            key: const ValueKey('statsPrev'),
            icon: Icons.chevron_left_rounded,
            semanticLabel: l10n.statsPreviousPeriod,
            onPressed: notifier.previous,
          ),
          Expanded(
            child: Text(
              label,
              key: const ValueKey('statsRangeLabel'),
              textAlign: TextAlign.center,
              style: AppTypography.metaStrong.copyWith(color: t.textSecondaryStrong),
            ),
          ),
          AppIconButton(
            key: const ValueKey('statsNext'),
            icon: Icons.chevron_right_rounded,
            semanticLabel: l10n.statsNextPeriod,
            onPressed: selection.canGoForward ? notifier.next : null,
          ),
        ],
      ),
    );
  }
}

/// RankedListCard row (45): bold rank · name · value `textTertiary`.
class _RankedRow extends StatelessWidget {
  const _RankedRow({required this.rank, required this.name, required this.value, this.onTap});

  final int rank;
  final String name;
  final String value;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final base = AppTypography.rowLabel.copyWith(fontSize: 13.5, color: t.textPrimary);
    return Semantics(
      label: context.l10n.statsTopRowSemantics(rank, name, value),
      button: onTap != null,
      container: true,
      excludeSemantics: true,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: AppSpacing.s4),
          child: Text.rich(
            TextSpan(
              children: [
                TextSpan(
                  text: '$rank ',
                  style: base.copyWith(fontWeight: FontWeight.w700),
                ),
                TextSpan(text: name),
                TextSpan(
                  text: ' · $value',
                  style: base.copyWith(color: t.textTertiary),
                ),
              ],
            ),
            style: base,
          ),
        ),
      ),
    );
  }
}

class _InlineStat extends StatelessWidget {
  const _InlineStat({required this.value, required this.label});

  final String value;
  final String label;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return MergeSemantics(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(value, style: AppTypography.playerTitle.copyWith(color: t.textPrimary)),
          Text(label, style: AppTypography.small.copyWith(color: t.bookTextSecondary)),
        ],
      ),
    );
  }
}

/// MoodMapCard (44) at full width.
class _MoodMapCard extends StatelessWidget {
  const _MoodMapCard({required this.points});

  final List<MoodPoint> points;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final t = context.tokens;
    final shown = points.take(60).toList();
    final maxMs = shown.fold<int>(0, (a, p) => math.max(a, p.listenedMs));
    final byArea = <MoodArea, int>{};
    for (final p in points) {
      final a = moodAreaOf(p.valence, p.arousal);
      byArea[a] = (byArea[a] ?? 0) + p.listenedMs;
    }
    final top = byArea.entries.fold<MapEntry<MoodArea, int>?>(null, (b, e) => b == null || e.value > b.value ? e : b);
    return StatsCard(
      key: const ValueKey('statsMoodMap'),
      title: l10n.statsMoodMap,
      child: points.isEmpty
          ? Padding(
              padding: const EdgeInsets.symmetric(vertical: AppSpacing.s12),
              child: Text(l10n.statsMoodEmpty, style: AppTypography.meta.copyWith(color: t.textTertiary)),
            )
          : MoodMiniMap(
              height: 140,
              semanticsLabel: l10n.statsMoodSemantics(l10n.commonTracks(points.length), moodAreaLabel(top!.key, l10n)),
              dots: [
                for (final p in shown)
                  MoodDot(p.valence, p.arousal, maxMs == 0 ? 0 : p.listenedMs / maxMs, moodAreaColor(context, p)),
              ],
            ),
    );
  }
}

/// Dot colour by quadrant (position stays the primary encoding).
Color moodAreaColor(BuildContext context, MoodPoint p) => moodColorOf(context, moodAreaOf(p.valence, p.arousal));

Color moodColorOf(BuildContext context, MoodArea a) {
  final t = context.tokens;
  return switch (a) {
    MoodArea.energeticBright => t.amber,
    MoodArea.energeticDark => t.like,
    MoodArea.calmBright => t.teal,
    MoodArea.calmDark => t.accent,
  };
}

/// Gradient quadrant with a cross, corner labels and dots (used on 17 and 18).
class MoodMiniMap extends StatelessWidget {
  const MoodMiniMap({super.key, required this.dots, required this.semanticsLabel, this.height = 110});

  final List<MoodDot> dots;
  final String semanticsLabel;
  final double height;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final l10n = context.l10n;
    final corner = AppTypography.micro.copyWith(color: t.textOnGradient, fontWeight: FontWeight.w400);
    return Semantics(
      label: semanticsLabel,
      image: true,
      container: true,
      excludeSemantics: true,
      child: ClipRRect(
        borderRadius: AppRadii.all(AppRadii.r10),
        child: Container(
          height: height,
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [t.accentCardInner, t.surfaceInset],
            ),
          ),
          child: Stack(
            fit: StackFit.expand,
            children: [
              CustomPaint(
                painter: MoodMapPainter(
                  dots: dots,
                  crossColor: t.textPrimary.withValues(alpha: 0.12),
                  ringColor: t.surface1,
                ),
              ),
              Positioned(left: 6, top: 4, child: Text(l10n.statsMoodEnergetic, style: corner)),
              Positioned(right: 6, bottom: 4, child: Text(l10n.statsMoodBright, style: corner)),
            ],
          ),
        ),
      ),
    );
  }
}

/// 7×24 activity heatmap with weekday and hour labels.
class _HeatmapCard extends StatelessWidget {
  const _HeatmapCard({required this.heatmap, required this.dates});

  final ActivityHeatmap heatmap;
  final StatsDates dates;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final t = context.tokens;
    final label = AppTypography.micro.copyWith(color: t.textTertiary, fontWeight: FontWeight.w400);
    final rowH = math.max(12.0, MediaQuery.textScalerOf(context).scale(10.5) * 1.3);
    const gap = 2.0;
    final labelW = MediaQuery.textScalerOf(context).scale(10.5) * 2.2;
    var best = 0;
    for (var i = 1; i < heatmap.cells.length; i++) {
      if (heatmap.cells[i] > heatmap.cells[best]) best = i;
    }
    return StatsCard(
      key: const ValueKey('statsHeatmap'),
      title: l10n.statsActivity,
      child: Semantics(
        label: l10n.statsActivitySemantics(dates.weekday(best ~/ 24), best % 24),
        image: true,
        container: true,
        excludeSemantics: true,
        child: Column(
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SizedBox(
                  width: labelW,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      for (var d = 0; d < 7; d++)
                        Container(
                          height: rowH,
                          margin: EdgeInsets.only(bottom: d < 6 ? gap : 0),
                          alignment: Alignment.centerLeft,
                          child: Text(dates.weekday(d), maxLines: 1, style: label.copyWith(height: 1)),
                        ),
                    ],
                  ),
                ),
                const SizedBox(width: AppSpacing.s6),
                Expanded(
                  child: CustomPaint(
                    size: Size.fromHeight(rowH * 7 + gap * 6),
                    painter: HeatmapPainter(cells: heatmap.cells, color: t.accent, emptyColor: t.track, gap: gap),
                  ),
                ),
              ],
            ),
            const SizedBox(height: AppSpacing.s4),
            Row(
              children: [
                const SizedBox(width: AppSpacing.s6),
                SizedBox(width: labelW),
                for (final h in const [0, 6, 12, 18]) Expanded(child: Text('$h', style: label)),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
