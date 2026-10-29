import 'package:flutter/material.dart' hide RepeatMode;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:oxwald_core/oxwald_core.dart';

import '../../../domain/providers.dart';
import '../../../l10n/l10n.dart';
import '../../../ui/theme/app_theme.dart';
import '../../../ui/widgets/app_bottom_sheet.dart';
import '../../../ui/widgets/section_header.dart';
import '../player_format.dart';
import '../player_providers.dart';
import '../widgets/sheet_controls.dart';

/// Play modes sheet (§6.1, screen 11): three independent axes — source
/// (normal / wave), order (in order / shuffle), repeat (off / all / one) —
/// each with an explanation; «Повтор: один» wins over the others.
class PlayModesSheet extends ConsumerWidget {
  const PlayModesSheet({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = context.tokens;
    final l10n = context.l10n;
    final facade = ref.read(playbackProvider);
    final snap = ref.watch(playbackSnapshotProvider).value ?? const PlaybackSnapshot();
    final wave = snap.source == QueueSourceMode.recommendations;
    final listening = ref.watch(listeningContextProvider);
    final fresh = ref.watch(waveFreshShareProvider);
    final hintStyle = AppTypography.caption.copyWith(color: t.textSecondary);

    Widget axis(String title, Widget control, String hint) => Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SectionHeader(
          title: title,
          padding: const EdgeInsets.only(bottom: AppSpacing.s6),
        ),
        control,
        const SizedBox(height: AppSpacing.s6),
        Text(hint, style: hintStyle),
        const SizedBox(height: AppSpacing.s14),
      ],
    );

    return AppBottomSheet(
      title: l10n.modesTitle,
      gap: AppSpacing.s14,
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            axis(
              l10n.modesSource,
              SheetSegmentedControl<QueueSourceMode>(
                semanticLabel: l10n.modesSource,
                options: [
                  SegmentOption(QueueSourceMode.normal, l10n.modesNormalQueue),
                  SegmentOption(QueueSourceMode.recommendations, l10n.modesWave),
                ],
                accentValues: const {QueueSourceMode.recommendations},
                selected: snap.source,
                onChanged: facade.setSourceMode,
              ),
              wave ? l10n.playerModesSourceWaveHint : l10n.playerModesSourceNormalHint,
            ),
            axis(
              l10n.modesOrder,
              SheetSegmentedControl<QueueOrder>(
                semanticLabel: l10n.modesOrder,
                options: [
                  SegmentOption(QueueOrder.sequential, l10n.modesInOrder),
                  SegmentOption(QueueOrder.shuffle, l10n.modesShuffle),
                ],
                selected: snap.order,
                onChanged: facade.setOrder,
              ),
              snap.order == QueueOrder.shuffle ? l10n.playerModesOrderShuffleHint : l10n.playerModesOrderInOrderHint,
            ),
            axis(
              l10n.modesRepeat,
              SheetSegmentedControl<RepeatMode>(
                semanticLabel: l10n.modesRepeat,
                options: [
                  SegmentOption(RepeatMode.off, l10n.modesRepeatOff),
                  SegmentOption(RepeatMode.all, l10n.modesRepeatAll),
                  SegmentOption(RepeatMode.one, l10n.modesRepeatOne),
                ],
                selected: snap.repeat,
                onChanged: facade.setRepeat,
              ),
              switch (snap.repeat) {
                RepeatMode.off => l10n.playerModesRepeatOffHint,
                RepeatMode.all => l10n.playerModesRepeatAllHint,
                RepeatMode.one => l10n.playerModesRepeatOneHint,
              },
            ),
            if (snap.repeat == RepeatMode.one) ...[
              DecoratedBox(
                key: const ValueKey('repeatOnePriority'),
                decoration: BoxDecoration(color: t.warnCard, borderRadius: AppRadii.all(AppRadii.r12)),
                child: Padding(
                  padding: const EdgeInsets.all(AppSpacing.s12),
                  child: Text(l10n.playerModesRepeatOnePriority, style: hintStyle.copyWith(color: t.warnText)),
                ),
              ),
              const SizedBox(height: AppSpacing.s14),
            ],
            if (wave)
              _WaveCard(seeds: facade.queue.state.seeds.length, factors: listening?.factors(l10n), fresh: fresh),
          ],
        ),
      ),
    );
  }
}

class _WaveCard extends StatelessWidget {
  const _WaveCard({required this.seeds, this.factors, this.fresh});

  final int seeds;
  final String? factors;
  final double? fresh;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final l10n = context.l10n;
    final caption = AppTypography.caption.copyWith(color: t.textOnGradient, height: 1.5);
    final freshShare = fresh?.clamp(0.0, 1.0);
    return DecoratedBox(
      key: const ValueKey('waveCard'),
      decoration: BoxDecoration(color: t.accentCard, borderRadius: AppRadii.all(AppRadii.r16)),
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.s14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(l10n.modesWaveSeeds, style: AppTypography.cardTitle.copyWith(color: t.textPrimary)),
            if (seeds > 0) Text(l10n.playerWaveSource(seeds), style: caption),
            if (factors != null && factors!.isNotEmpty) ...[
              const SizedBox(height: AppSpacing.s8),
              Text(l10n.modesWaveContext(factors!), style: caption),
            ],
            if (freshShare != null) ...[
              const SizedBox(height: AppSpacing.s10),
              Wrap(
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: AppSpacing.s10,
                runSpacing: AppSpacing.s6,
                children: [
                  SizedBox(
                    width: 170,
                    height: 8,
                    child: ClipRRect(
                      borderRadius: AppRadii.all(AppRadii.r4),
                      child: Row(
                        children: [
                          Expanded(
                            flex: (1000 * (1 - freshShare)).round(),
                            child: ColoredBox(color: t.accent),
                          ),
                          Expanded(
                            flex: (1000 * freshShare).round(),
                            child: ColoredBox(color: t.amber),
                          ),
                        ],
                      ),
                    ),
                  ),
                  Text(
                    l10n.modesBalance((100 * (1 - freshShare)).round(), (100 * freshShare).round()),
                    style: AppTypography.small.copyWith(color: t.textOnGradient),
                  ),
                ],
              ),
            ],
            const SizedBox(height: AppSpacing.s8),
            Text(
              l10n.modesBalanceFootnote,
              style: AppTypography.small.copyWith(color: t.textSecondary).withWeight(400),
            ),
          ],
        ),
      ),
    );
  }
}
