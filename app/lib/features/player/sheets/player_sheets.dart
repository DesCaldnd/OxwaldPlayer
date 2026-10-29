import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../../l10n/l10n.dart';
import '../../../ui/theme/app_theme.dart';
import '../../../ui/widgets/app_bottom_sheet.dart';
import 'play_modes_sheet.dart';
import 'sleep_timer_sheet.dart';
import 'speed_sheet.dart';

export 'play_modes_sheet.dart';
export 'sleep_timer_sheet.dart';
export 'speed_sheet.dart';

/// Opens the speed sheet (09).
Future<void> showSpeedSheet(BuildContext context) =>
    showAppBottomSheet<void>(context: context, builder: (_) => const SpeedSheet());

/// Opens the sleep timer sheet (10).
Future<void> showSleepTimerSheet(BuildContext context, {ValueChanged<bool>? onShakeToExtendChanged}) =>
    showAppBottomSheet<void>(
      context: context,
      builder: (_) => SleepTimerSheet(onShakeToExtendChanged: onShakeToExtendChanged),
    );

/// Opens the play modes sheet (11).
Future<void> showPlayModesSheet(BuildContext context) =>
    showAppBottomSheet<void>(context: context, builder: (_) => const PlayModesSheet());

/// Entries of the player ⋯ menu.
enum PlayerMenuAction { modes, speed, timer }

/// Player ⋯ menu: a small sheet linking to the three mode sheets.
Future<PlayerMenuAction?> showPlayerMenu(BuildContext context) {
  final outer = context;
  return showAppBottomSheet<PlayerMenuAction>(
    context: context,
    builder: (context) {
      final t = context.tokens;
      final l10n = context.l10n;
      Widget item(PlayerMenuAction a, IconData icon, String label) => ListTile(
        leading: Icon(icon, color: t.textPrimary),
        title: Text(label, style: AppTypography.body.copyWith(color: t.textPrimary)),
        onTap: () => Navigator.of(context).pop(a),
      );
      return AppBottomSheet(
        title: l10n.playerTrackMenu,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            item(PlayerMenuAction.modes, Icons.tune_rounded, l10n.modesTitle),
            item(PlayerMenuAction.speed, Icons.speed_rounded, l10n.speedTitle),
            item(PlayerMenuAction.timer, Icons.bedtime_outlined, l10n.timerTitle),
            ListTile(
              key: const ValueKey('playerMenuEqualizer'),
              leading: Icon(Icons.equalizer_rounded, color: t.textPrimary),
              title: Text(l10n.eqTitle, style: AppTypography.body.copyWith(color: t.textPrimary)),
              onTap: () {
                Navigator.of(context).pop();
                GoRouter.maybeOf(outer)?.push<void>('/equalizer');
              },
            ),
          ],
        ),
      );
    },
  );
}
