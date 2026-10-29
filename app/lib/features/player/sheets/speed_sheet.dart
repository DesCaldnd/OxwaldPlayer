import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:oxwald_player/oxwald_player.dart';

import '../../../domain/providers.dart';
import '../../../l10n/l10n.dart';
import '../../../ui/theme/app_theme.dart';
import '../../../ui/widgets/app_bottom_sheet.dart';
import '../../../ui/widgets/setting_row.dart';
import '../player_format.dart';
import '../player_providers.dart';
import '../widgets/sheet_controls.dart';

/// Playback speed sheet (§5.2, screen 09): big value, ±0.05, slider
/// 0.25–3.0, presets, «Сохранять тон».
class SpeedSheet extends ConsumerStatefulWidget {
  const SpeedSheet({super.key});

  @override
  ConsumerState<SpeedSheet> createState() => _SpeedSheetState();
}

class _SpeedSheetState extends ConsumerState<SpeedSheet> {
  /// Slider value while dragging (committed on release).
  double? _drag;

  static const int _divisions = 55; // (3.0 − 0.25) / 0.05

  void _set(double speed) => ref.read(playbackProvider).setSpeed(PlaybackSpeed.normalize(speed));

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final l10n = context.l10n;
    final snap = ref.watch(playbackSnapshotProvider).value ?? const PlaybackSnapshot();
    final speed = PlaybackSpeed.normalize(_drag ?? snap.speed);
    final step = l10n.decimalCompact(PlaybackSpeed.step);
    return AppBottomSheet(
      gap: AppSpacing.s18,
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Semantics(
              header: true,
              child: Text(
                l10n.speedTitle,
                textAlign: TextAlign.center,
                style: AppTypography.sectionTitle.copyWith(color: t.textSecondary),
              ),
            ),
            const SizedBox(height: AppSpacing.s18),
            Row(
              children: [
                RoundStepButton(
                  icon: Icons.remove_rounded,
                  semanticLabel: l10n.speedSlower(step),
                  onPressed: PlaybackSpeed.canDecrement(speed) ? () => _set(PlaybackSpeed.decrement(speed)) : null,
                ),
                Expanded(
                  child: Text(
                    l10n.speedLabel(speed),
                    key: const ValueKey('speedValue'),
                    textAlign: TextAlign.center,
                    style: AppTypography.numericXL.copyWith(color: t.textPrimary),
                  ),
                ),
                RoundStepButton(
                  icon: Icons.add_rounded,
                  semanticLabel: l10n.speedFaster(step),
                  onPressed: PlaybackSpeed.canIncrement(speed) ? () => _set(PlaybackSpeed.increment(speed)) : null,
                ),
              ],
            ),
            const SizedBox(height: AppSpacing.s18),
            TickSlider(
              value: speed,
              min: PlaybackSpeed.min,
              max: PlaybackSpeed.max,
              divisions: _divisions,
              ticks: [
                for (final v in const [0.25, 1.0, 2.0, 3.0]) l10n.speedCompact(v),
              ],
              semanticFormatter: l10n.speedLabel,
              onChanged: (v) => setState(() => _drag = PlaybackSpeed.normalize(v)),
              onChangeEnd: (v) {
                setState(() => _drag = null);
                _set(v);
              },
            ),
            const SizedBox(height: AppSpacing.s18),
            PresetGrid(
              items: [
                for (final p in PlaybackSpeed.presets)
                  PresetItem(
                    label: p == PlaybackSpeed.normal ? l10n.speedNormal : l10n.speedCompact(p),
                    selected: p == speed,
                    onTap: () => _set(p),
                  ),
              ],
            ),
            const SizedBox(height: AppSpacing.s10),
            SwitchRow(
              title: l10n.speedKeepPitch,
              caption: l10n.speedKeepPitchCaption,
              value: snap.keepPitch,
              thumbOnColor: t.sheet,
              onChanged: (v) => ref.read(playbackProvider).setKeepPitch(v),
            ),
            const SizedBox(height: AppSpacing.s10),
            Text(l10n.speedFootnote, style: AppTypography.caption.copyWith(color: t.textTertiary)),
          ],
        ),
      ),
    );
  }
}
