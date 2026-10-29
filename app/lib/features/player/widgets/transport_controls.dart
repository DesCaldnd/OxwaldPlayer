import 'package:flutter/material.dart' hide RepeatMode;
import 'package:oxwald_core/oxwald_core.dart';

import '../../../l10n/l10n.dart';
import '../../../ui/theme/app_theme.dart';
import '../../../ui/widgets/app_icon_button.dart';

/// Next repeat mode of the player button: off → all → one → off.
RepeatMode nextRepeatMode(RepeatMode m) => switch (m) {
  RepeatMode.off => RepeatMode.all,
  RepeatMode.all => RepeatMode.one,
  RepeatMode.one => RepeatMode.off,
};

/// Spoken / visible label of a repeat mode («Повтор: все»).
String repeatLabel(RepeatMode m, AppLocalizations l10n) => switch (m) {
  RepeatMode.off => l10n.playerRepeatOff,
  RepeatMode.all => l10n.playerRepeatAll,
  RepeatMode.one => l10n.playerRepeatOne,
};

/// Music transport row: shuffle 44 · prev 52 · play/pause 76 · next 52 ·
/// repeat 44 (DESIGN #35). Long-press on shuffle/repeat → [onOpenModes].
class TransportControls extends StatelessWidget {
  const TransportControls({
    super.key,
    required this.playing,
    required this.shuffle,
    required this.repeat,
    this.onPlayPause,
    this.onPrevious,
    this.onNext,
    this.onToggleShuffle,
    this.onCycleRepeat,
    this.onOpenModes,
  });

  final bool playing;
  final bool shuffle;
  final RepeatMode repeat;
  final VoidCallback? onPlayPause;
  final VoidCallback? onPrevious;
  final VoidCallback? onNext;
  final VoidCallback? onToggleShuffle;
  final VoidCallback? onCycleRepeat;
  final VoidCallback? onOpenModes;

  static const double playSize = 76;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final l10n = context.l10n;
    Color modeColor(bool on) => on ? t.accentLight : t.textPlayerSecondary;
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Semantics(
          selected: shuffle,
          child: GestureDetector(
            onLongPress: onOpenModes,
            child: AppIconButton(
              icon: Icons.shuffle_rounded,
              semanticLabel: l10n.playerShuffle,
              color: modeColor(shuffle),
              onPressed: onToggleShuffle,
            ),
          ),
        ),
        AppIconButton(
          icon: Icons.skip_previous_rounded,
          semanticLabel: l10n.playerPrevious,
          iconSize: 30,
          width: 52,
          height: 52,
          onPressed: onPrevious,
        ),
        SizedBox.square(
          dimension: playSize,
          child: Material(
            color: t.textPrimary,
            shape: const CircleBorder(),
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              key: const ValueKey('playerPlayPause'),
              onTap: onPlayPause,
              child: Icon(
                playing ? Icons.pause_rounded : Icons.play_arrow_rounded,
                size: 34,
                color: t.bgPlayer,
                semanticLabel: playing ? l10n.playerPause : l10n.playerPlay,
              ),
            ),
          ),
        ),
        AppIconButton(
          icon: Icons.skip_next_rounded,
          semanticLabel: l10n.playerNext,
          iconSize: 30,
          width: 52,
          height: 52,
          onPressed: onNext,
        ),
        GestureDetector(
          onLongPress: onOpenModes,
          child: AppIconButton(
            icon: repeat == RepeatMode.one ? Icons.repeat_one_rounded : Icons.repeat_rounded,
            semanticLabel: repeatLabel(repeat, l10n),
            color: modeColor(repeat != RepeatMode.off),
            onPressed: onCycleRepeat,
          ),
        ),
      ],
    );
  }
}
