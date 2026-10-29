import 'package:flutter/material.dart';
import 'package:oxwald_core/oxwald_core.dart';

import '../../l10n/l10n.dart';
import '../../ui/theme/app_theme.dart';
import '../../ui/widgets/app_bottom_sheet.dart';
import '../../ui/widgets/app_switch.dart';

/// Actions of the per-row track menu.
enum QueueTrackAction { playNext, moveToEnd, remove, openArtist, openAlbum, similar }

/// Actions of the ⋮ «Ещё» menu.
enum QueueMoreAction { reshuffle, clearUpcoming, saveAsPlaylist, toggleHidden }

/// Opens the track menu of a queue row; resolves to the picked action.
Future<QueueTrackAction?> showQueueTrackMenu(BuildContext context, {required String title, String? subtitle, Track? track}) =>
    showAppBottomSheet<QueueTrackAction>(
      context: context,
      builder: (context) {
        final l10n = context.l10n;
        final t = context.tokens;
        Widget row(IconData icon, String label, QueueTrackAction action) => QueueSheetRow(
          icon: icon,
          label: label,
          onTap: () => Navigator.of(context).pop(action),
        );
        return AppBottomSheet(
          gap: AppSpacing.s14,
          child: SingleChildScrollView(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              mainAxisSize: MainAxisSize.min,
              children: [
                Semantics(
                  header: true,
                  child: Text(title, style: AppTypography.sheetTitle.copyWith(color: t.textPrimary)),
                ),
                if (subtitle != null) ...[
                  const SizedBox(height: AppSpacing.s2),
                  Text(subtitle, style: AppTypography.meta.copyWith(color: t.textSecondary)),
                ],
                const SizedBox(height: AppSpacing.s8),
                row(Icons.playlist_play, l10n.queuePlayNext, QueueTrackAction.playNext),
                row(Icons.vertical_align_bottom, l10n.queueMoveToEnd, QueueTrackAction.moveToEnd),
                row(Icons.remove_circle_outline, l10n.queueRemove, QueueTrackAction.remove),
                if (track != null && track.displayArtist.isNotEmpty)
                  row(Icons.person_outline, l10n.musicMenuGoToArtist, QueueTrackAction.openArtist),
                if (track != null && track.album.isNotEmpty)
                  row(Icons.album_outlined, l10n.musicMenuGoToAlbum, QueueTrackAction.openAlbum),
                row(Icons.auto_awesome_outlined, l10n.queueSimilar, QueueTrackAction.similar),
              ],
            ),
          ),
        );
      },
    );

/// Opens the «Ещё» menu.
Future<QueueMoreAction?> showQueueMoreMenu(
  BuildContext context, {
  required bool canReshuffle,
  required bool canClear,
  required bool hidden,
}) => showAppBottomSheet<QueueMoreAction>(
  context: context,
  builder: (context) {
    final l10n = context.l10n;
    final t = context.tokens;
    void pick(QueueMoreAction a) => Navigator.of(context).pop(a);
    return AppBottomSheet(
      title: l10n.queueTitle,
      gap: AppSpacing.s14,
      child: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            if (canReshuffle)
              QueueSheetRow(
                icon: Icons.shuffle,
                label: l10n.queueReshuffle,
                onTap: () => pick(QueueMoreAction.reshuffle),
              ),
            if (canClear)
              QueueSheetRow(
                icon: Icons.clear_all,
                label: l10n.queueClearNext,
                onTap: () => pick(QueueMoreAction.clearUpcoming),
              ),
            QueueSheetRow(
              icon: Icons.playlist_add,
              label: l10n.queueSaveAsPlaylist,
              onTap: () => pick(QueueMoreAction.saveAsPlaylist),
            ),
            MergeSemantics(
              child: InkWell(
                onTap: () => pick(QueueMoreAction.toggleHidden),
                borderRadius: AppRadii.all(AppRadii.r12),
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: AppSpacing.s4),
                  child: Row(
                    children: [
                      Icon(Icons.visibility_off_outlined, size: AppSizes.iconM, color: t.textSecondary),
                      const SizedBox(width: AppSpacing.s14),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(l10n.queueHideShuffled, style: AppTypography.body.copyWith(color: t.textPrimary)),
                            Text(
                              l10n.queueHideShuffledCaption,
                              style: AppTypography.caption.copyWith(color: t.textSecondary),
                            ),
                          ],
                        ),
                      ),
                      AppSwitch(
                        value: hidden,
                        thumbOnColor: t.sheet,
                        onChanged: (_) => pick(QueueMoreAction.toggleHidden),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  },
);

/// 48h sheet row: icon 22 + label (body 15).
class QueueSheetRow extends StatelessWidget {
  const QueueSheetRow({super.key, required this.icon, required this.label, required this.onTap});

  final IconData icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return Semantics(
      button: true,
      child: InkWell(
        onTap: onTap,
        borderRadius: AppRadii.all(AppRadii.r12),
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: AppSizes.settingRow),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: AppSpacing.s6),
            child: Row(
              children: [
                Icon(icon, size: AppSizes.iconM, color: t.textSecondary),
                const SizedBox(width: AppSpacing.s14),
                Expanded(child: Text(label, style: AppTypography.body.copyWith(color: t.textPrimary))),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
