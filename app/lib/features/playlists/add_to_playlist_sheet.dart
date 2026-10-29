import 'dart:ui' show PathMetric;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../domain/playlists.dart';
import '../../domain/providers.dart';
import '../../l10n/l10n.dart';
import '../../ui/theme/app_theme.dart';
import '../../ui/widgets/app_bottom_sheet.dart';
import 'playlists_providers.dart';
import 'playlists_screen.dart' show guardPlaylistAction;
import 'playlists_widgets.dart';

/// «Добавить в плейлист» sheet (screen 03) for [trackIds]: pick a playlist or create a new one.
///
/// Adding to a playlist that already holds some of the tracks asks «Уже есть 3 из 12, добавить остальные?»
/// (Добавить остальные / Добавить все / Отмена). Completes when the sheet is closed.
Future<void> showAddToPlaylistSheet(BuildContext context, WidgetRef ref, List<int> trackIds) {
  if (trackIds.isEmpty) return Future.value();
  final repo = ref.read(playlistsRepositoryProvider);
  return showAppBottomSheet<void>(
    context: context,
    builder: (_) => AddToPlaylistSheet(repository: repo, trackIds: List.unmodifiable(trackIds)),
  );
}

/// Content of the sheet; use [showAddToPlaylistSheet].
class AddToPlaylistSheet extends ConsumerWidget {
  const AddToPlaylistSheet({super.key, required this.repository, required this.trackIds});

  final PlaylistsRepository repository;
  final List<int> trackIds;

  Future<void> _created(BuildContext context) async {
    final l10n = context.l10n;
    final messenger = ScaffoldMessenger.maybeOf(context);
    final name = await showPlaylistNameDialog(context, title: l10n.playlistsNew, confirmLabel: l10n.playlistsCreate);
    if (name == null || !context.mounted) return;
    final navigator = Navigator.of(context);
    final id = await guardPlaylistAction(context, () => repository.create(name, trackIds: trackIds));
    if (id == null) return;
    messenger?.showSnackBar(SnackBar(content: Text(l10n.playlistsAdded(trackIds.toSet().length))));
    navigator.pop();
  }

  Future<void> _add(BuildContext context, PlaylistSummary playlist) async {
    final l10n = context.l10n;
    final messenger = ScaffoldMessenger.maybeOf(context);
    final navigator = Navigator.of(context);
    var outcome = await guardPlaylistAction(context, () => repository.addTracks(playlist.id, trackIds));
    if (outcome == null || !context.mounted) return;
    if (outcome.needsConfirmation) {
      final policy = await _askDuplicates(context, outcome.check);
      if (policy == null || !context.mounted) return;
      outcome = await guardPlaylistAction(context, () => repository.addTracks(playlist.id, trackIds, policy: policy));
      if (outcome == null) return;
    }
    messenger?.showSnackBar(SnackBar(content: Text(l10n.playlistsAdded(outcome.addedTrackIds.length))));
    navigator.pop();
  }

  Future<PlaylistDuplicatePolicy?> _askDuplicates(BuildContext context, DuplicateCheck check) {
    final l10n = context.l10n;
    return showDialog<PlaylistDuplicatePolicy>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(
          check.allPresent
              ? l10n.playlistsDuplicateAllTitle(check.total)
              : l10n.playlistsDuplicateTitle(check.alreadyIn.length, check.total),
        ),
        actionsOverflowDirection: VerticalDirection.down,
        actions: [
          if (!check.allPresent)
            TextButton(
              key: const ValueKey('duplicateAddRest'),
              onPressed: () => Navigator.of(ctx).pop(PlaylistDuplicatePolicy.skipDuplicates),
              child: Text(l10n.playlistsAddRest),
            ),
          TextButton(
            key: const ValueKey('duplicateAddAll'),
            onPressed: () => Navigator.of(ctx).pop(PlaylistDuplicatePolicy.addAll),
            child: Text(l10n.playlistsAddAll),
          ),
          TextButton(
            key: const ValueKey('duplicateCancel'),
            onPressed: () => Navigator.of(ctx).pop(),
            child: Text(l10n.commonCancel),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = context.tokens;
    final l10n = context.l10n;
    final mine = [
      for (final p in ref.watch(playlistsProvider).value ?? const <PlaylistSummary>[])
        if (!p.isAuto) p,
    ];
    return AppBottomSheet(
      title: l10n.selectionAddToPlaylist,
      child: ListView(
        shrinkWrap: true,
        padding: EdgeInsets.zero,
        children: [
          _NewPlaylistRow(onTap: () => _created(context)),
          for (final p in mine)
            Semantics(
              button: true,
              child: InkWell(
                key: ValueKey('addTo-${p.id}'),
                onTap: () => _add(context, p),
                borderRadius: AppRadii.all(AppRadii.r10),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(minHeight: 56),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: AppSpacing.s6),
                    child: Row(
                      children: [
                        PlaylistCoverView(playlist: p, size: AppSizes.cover),
                        const SizedBox(width: AppSpacing.rowGap),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                p.name,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: AppTypography.listTitleStrong.copyWith(color: t.textPrimary),
                              ),
                              Text(
                                l10n.commonTracks(p.trackCount),
                                style: AppTypography.small.copyWith(color: t.textSecondary),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _NewPlaylistRow extends StatelessWidget {
  const _NewPlaylistRow({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final l10n = context.l10n;
    return Semantics(
      button: true,
      child: InkWell(
        key: const ValueKey('addToNewPlaylist'),
        onTap: onTap,
        borderRadius: AppRadii.all(AppRadii.r10),
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 56),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: AppSpacing.s6),
            child: Row(
              children: [
                ExcludeSemantics(
                  child: CustomPaint(
                    painter: _DashedRRect(color: t.textQuaternary, radius: AppRadii.r10),
                    child: SizedBox.square(
                      dimension: AppSizes.cover,
                      child: Icon(Icons.add, color: t.accent),
                    ),
                  ),
                ),
                const SizedBox(width: AppSpacing.rowGap),
                Expanded(
                  child: Text(
                    l10n.selectionNewPlaylist,
                    style: AppTypography.listTitleStrong.copyWith(color: t.accentLight),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// 1.5px dashed rounded-rect outline.
class _DashedRRect extends CustomPainter {
  const _DashedRRect({required this.color, required this.radius});

  final Color color;
  final double radius;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.5;
    final path = Path()..addRRect(RRect.fromRectAndRadius(Offset.zero & size, Radius.circular(radius)));
    for (final PathMetric m in path.computeMetrics()) {
      for (var d = 0.0; d < m.length; d += 8) {
        canvas.drawPath(m.extractPath(d, d + 4), paint);
      }
    }
  }

  @override
  bool shouldRepaint(_DashedRRect old) => old.color != color || old.radius != radius;
}
