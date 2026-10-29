import 'package:flutter/material.dart';

import '../../ui/theme/app_theme.dart';
import '../../ui/widgets/widgets.dart';
import 'stats_charts.dart';

/// True when the text scale is large enough that side-by-side layouts should stack.
bool statsLargeText(BuildContext context) => MediaQuery.textScalerOf(context).scale(14) > 20;

/// `surface1` r16 card with an optional 13 `textSecondary` title.
class StatsCard extends StatelessWidget {
  const StatsCard({super.key, this.title, required this.child, this.color, this.trailing});

  final String? title;
  final Widget child;
  final Color? color;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(AppSpacing.s14, AppSpacing.s12, AppSpacing.s14, AppSpacing.s12),
      decoration: BoxDecoration(color: color ?? t.surface1, borderRadius: AppRadii.all(AppRadii.r16)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          if (title != null) ...[
            Row(
              children: [
                Expanded(
                  child: Semantics(
                    header: true,
                    child: Text(title!, style: AppTypography.meta.copyWith(color: t.textSecondary)),
                  ),
                ),
                ?trailing,
              ],
            ),
            const SizedBox(height: AppSpacing.s8),
          ],
          child,
        ],
      ),
    );
  }
}

/// StatTile (42): value 22/700 + label 12.
class StatTile extends StatelessWidget {
  const StatTile({super.key, required this.value, required this.label});

  final String value;
  final String label;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return MergeSemantics(
      child: Container(
        padding: const EdgeInsets.all(AppSpacing.s12),
        decoration: BoxDecoration(color: t.surface1, borderRadius: AppRadii.all(AppRadii.r14)),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Text(value, style: AppTypography.playerTitle.copyWith(color: t.textPrimary)),
            ),
            const SizedBox(height: AppSpacing.s2),
            Text(label, style: AppTypography.small.copyWith(color: t.textSecondary)),
          ],
        ),
      ),
    );
  }
}

/// Three tiles in a row (gap 8); stacked when the text is large.
class StatTileRow extends StatelessWidget {
  const StatTileRow({super.key, required this.tiles});

  final List<StatTile> tiles;

  @override
  Widget build(BuildContext context) {
    if (statsLargeText(context)) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (var i = 0; i < tiles.length; i++) ...[if (i > 0) const SizedBox(height: AppSpacing.s8), tiles[i]],
        ],
      );
    }
    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (var i = 0; i < tiles.length; i++) ...[
            if (i > 0) const SizedBox(width: AppSpacing.s8),
            Expanded(child: tiles[i]),
          ],
        ],
      ),
    );
  }
}

/// BarChartCard (43): title, selected-bar readout, bars and first/last axis labels.
class BarChartCard extends StatefulWidget {
  const BarChartCard({
    super.key,
    required this.title,
    required this.values,
    required this.labels,
    required this.valueLabel,
    required this.semanticsLabel,
    required this.color,
    this.recentCount = 0,
    this.gap = 3,
    this.emptyText,
  });

  final String title;
  final List<double> values;

  /// One label per bar (used for the axis ends and the selected readout).
  final List<String> labels;

  /// Formats a bar value for the readout («45 мин»).
  final String Function(double) valueLabel;
  final String semanticsLabel;
  final Color color;
  final int recentCount;
  final double gap;

  /// Shown instead of bars when all values are 0.
  final String? emptyText;

  @override
  State<BarChartCard> createState() => _BarChartCardState();
}

class _BarChartCardState extends State<BarChartCard> {
  int? _selected;

  @override
  void didUpdateWidget(BarChartCard old) {
    super.didUpdateWidget(old);
    if (old.values.length != widget.values.length) _selected = null;
  }

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final empty = widget.values.every((v) => v <= 0);
    final axis = AppTypography.dockLabel.copyWith(color: t.textTertiary);
    final sel = _selected;
    return StatsCard(
      title: widget.title,
      trailing: sel == null || empty
          ? null
          : Text(
              '${widget.labels[sel]} · ${widget.valueLabel(widget.values[sel])}',
              key: const ValueKey('barReadout'),
              style: AppTypography.small.copyWith(color: t.textPrimary),
            ),
      child: empty && widget.emptyText != null
          ? Padding(
              padding: const EdgeInsets.symmetric(vertical: AppSpacing.s20),
              child: Center(
                child: Text(
                  widget.emptyText!,
                  textAlign: TextAlign.center,
                  style: AppTypography.meta.copyWith(color: t.textTertiary),
                ),
              ),
            )
          : Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                StatsBarChart(
                  values: widget.values,
                  color: widget.color,
                  recentCount: widget.recentCount,
                  gap: widget.gap,
                  selected: sel,
                  semanticsLabel: widget.semanticsLabel,
                  onSelect: (i) => setState(() => _selected = _selected == i ? null : i),
                ),
                if (widget.labels.isNotEmpty) ...[
                  const SizedBox(height: AppSpacing.s6),
                  ExcludeSemantics(
                    child: Row(
                      children: [
                        Flexible(
                          child: Text(widget.labels.first, style: axis, overflow: TextOverflow.ellipsis),
                        ),
                        const Spacer(),
                        if (widget.labels.length > 1)
                          Flexible(
                            child: Text(widget.labels.last, style: axis, overflow: TextOverflow.ellipsis),
                          ),
                      ],
                    ),
                  ),
                ],
              ],
            ),
    );
  }
}

/// NavCard (46): title 15/600 + caption, trailing chevron (rotates when expanded).
class StatsNavCard extends StatelessWidget {
  const StatsNavCard({
    super.key,
    required this.title,
    required this.caption,
    this.warn = false,
    this.expanded = false,
    this.onTap,
  });

  final String title;
  final String caption;
  final bool warn;
  final bool expanded;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return Semantics(
      button: true,
      expanded: expanded,
      child: Material(
        color: warn ? t.warnCard : t.surface1,
        borderRadius: AppRadii.all(AppRadii.r16),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(AppSpacing.s14, AppSpacing.s12, AppSpacing.s10, AppSpacing.s12),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(title, style: AppTypography.listTitleStrong.copyWith(color: t.textPrimary)),
                      const SizedBox(height: AppSpacing.s2),
                      Text(caption, style: AppTypography.caption.copyWith(color: warn ? t.warnText : t.textSecondary)),
                    ],
                  ),
                ),
                AnimatedRotation(
                  turns: expanded ? 0.25 : 0,
                  duration: const Duration(milliseconds: 150),
                  child: Icon(Icons.chevron_right_rounded, color: t.textPrimary, size: AppSizes.iconL),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// A compact track row with an optional play and delete button.
class StatsTrackRow extends StatelessWidget {
  const StatsTrackRow({
    super.key,
    required this.title,
    required this.subtitle,
    required this.coverSeed,
    this.coverRef,
    this.audioPath,
    this.onTap,
    this.onPlay,
    this.playLabel,
    this.onDelete,
    this.deleteLabel,
  });

  final String title;
  final String subtitle;
  final String coverSeed;
  final String? coverRef;
  final String? audioPath;
  final VoidCallback? onTap;
  final VoidCallback? onPlay;
  final String? playLabel;
  final VoidCallback? onDelete;
  final String? deleteLabel;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return InkWell(
      onTap: onTap,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: AppSizes.trackRowCompact),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: AppSpacing.s4),
          child: Row(
            children: [
              audioPath == null
                  ? CoverArt(seed: coverSeed)
                  : TrackCover(seed: coverSeed, coverRef: coverRef, audioPath: audioPath!),
              const SizedBox(width: AppSpacing.rowGap),
              Expanded(
                child: MergeSemantics(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: AppTypography.listTitle.copyWith(color: t.textPrimary),
                      ),
                      if (subtitle.isNotEmpty)
                        Text(
                          subtitle,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: AppTypography.meta.copyWith(color: t.textSecondary),
                        ),
                    ],
                  ),
                ),
              ),
              if (onPlay != null)
                AppIconButton(icon: Icons.play_arrow_rounded, semanticLabel: playLabel ?? '', onPressed: onPlay),
              if (onDelete != null)
                AppIconButton(
                  icon: Icons.delete_outline_rounded,
                  semanticLabel: deleteLabel ?? '',
                  color: t.danger,
                  onPressed: onDelete,
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Library-share bar with a percentage.
class StatsShareRow extends StatelessWidget {
  const StatsShareRow({super.key, required this.ratio, required this.caption, required this.percentText});

  final double ratio;
  final String caption;
  final String percentText;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return MergeSemantics(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(caption, style: AppTypography.meta.copyWith(color: t.textSecondaryStrong)),
              ),
              Text(percentText, style: AppTypography.metaStrong.copyWith(color: t.textPrimary)),
            ],
          ),
          const SizedBox(height: AppSpacing.s8),
          ShareBar(ratio: ratio, color: t.accent, trackColor: t.track),
        ],
      ),
    );
  }
}

/// PushedAppBar (2): back 44×44 · title 16–18/600.
class StatsAppBar extends StatelessWidget {
  const StatsAppBar({super.key, required this.title, required this.backLabel, this.onBack});

  final String title;
  final String backLabel;
  final VoidCallback? onBack;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final top = MediaQuery.paddingOf(context).top + AppSpacing.s4;
    return Padding(
      padding: EdgeInsets.fromLTRB(
        AppSpacing.s8,
        top < AppSpacing.pushedHeaderTop ? AppSpacing.pushedHeaderTop : top,
        AppSpacing.s8,
        0,
      ),
      child: Row(
        children: [
          AppIconButton(
            icon: Icons.arrow_back_ios_new_rounded,
            iconSize: AppSizes.iconXS,
            semanticLabel: backLabel,
            onPressed: onBack ?? () => Navigator.of(context).maybePop(),
          ),
          const SizedBox(width: AppSpacing.s4),
          Expanded(
            child: Semantics(
              header: true,
              child: Text(title, style: AppTypography.sectionTitle.copyWith(color: t.textPrimary)),
            ),
          ),
        ],
      ),
    );
  }
}
