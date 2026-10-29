import 'package:flutter/material.dart';

import '../../l10n/l10n.dart';
import '../../ui/theme/app_theme.dart';
import '../../ui/widgets/app_icon_button.dart';
import '../../ui/widgets/app_switch.dart';

/// PushedAppBar of the queue (07/08): close ⌄ · «Очередь» 20/700 · ⋮.
class QueueAppBar extends StatelessWidget {
  const QueueAppBar({super.key, required this.onBack, required this.onMore});

  final VoidCallback onBack;
  final VoidCallback onMore;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final l10n = context.l10n;
    return Padding(
      padding: const EdgeInsets.fromLTRB(AppSpacing.s8, AppSpacing.s8, AppSpacing.s8, 0),
      child: Row(
        children: [
          AppIconButton(icon: Icons.expand_more, semanticLabel: l10n.queueBackToPlayer, onPressed: onBack),
          const SizedBox(width: AppSpacing.s4),
          Expanded(
            child: Semantics(
              header: true,
              child: Text(l10n.queueTitle, style: AppTypography.screenTitle.copyWith(color: t.textPrimary)),
            ),
          ),
          AppIconButton(icon: Icons.more_vert, semanticLabel: l10n.queueMore, onPressed: onMore),
        ],
      ),
    );
  }
}

/// Multiselect bar: cancel · «Выбрано: N» · remove / to start / to end /
/// to playlist.
class QueueSelectionBar extends StatelessWidget {
  const QueueSelectionBar({
    super.key,
    required this.count,
    required this.onCancel,
    required this.onRemove,
    required this.onMoveToStart,
    required this.onMoveToEnd,
    required this.onAddToPlaylist,
  });

  final int count;
  final VoidCallback onCancel;
  final VoidCallback onRemove;
  final VoidCallback onMoveToStart;
  final VoidCallback onMoveToEnd;
  final VoidCallback onAddToPlaylist;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final l10n = context.l10n;
    return Padding(
      padding: const EdgeInsets.fromLTRB(AppSpacing.s8, AppSpacing.s8, AppSpacing.s8, 0),
      child: Row(
        children: [
          AppIconButton(icon: Icons.close, semanticLabel: l10n.selectionCancel, onPressed: onCancel),
          const SizedBox(width: AppSpacing.s4),
          Expanded(
            child: Semantics(
              liveRegion: true,
              child: Text(
                l10n.selectionCount(count),
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: AppTypography.appBarTitle.copyWith(color: t.textPrimary),
              ),
            ),
          ),
          AppIconButton(icon: Icons.delete_outline, semanticLabel: l10n.queueDelete, onPressed: onRemove),
          AppIconButton(icon: Icons.vertical_align_top, semanticLabel: l10n.queueMoveToStart, onPressed: onMoveToStart),
          AppIconButton(icon: Icons.vertical_align_bottom, semanticLabel: l10n.queueMoveToEnd, onPressed: onMoveToEnd),
          AppIconButton(
            icon: Icons.playlist_add,
            semanticLabel: l10n.selectionAddToPlaylist,
            onPressed: onAddToPlaylist,
          ),
        ],
      ),
    );
  }
}

/// 44h (or [height]) r12 flat button with centred label.
class QueueFlatButton extends StatelessWidget {
  const QueueFlatButton({
    super.key,
    required this.label,
    required this.onTap,
    this.accent = false,
    this.height = AppSizes.hitTarget,
  });

  final String label;
  final VoidCallback? onTap;

  /// Accent tint (`accentTint` / `accentOnTint`, 600) instead of `queueChip`.
  final bool accent;
  final double height;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final enabled = onTap != null;
    final fg = accent ? t.accentOnTint : (enabled ? t.textPrimary : t.textTertiary);
    return Semantics(
      button: true,
      enabled: enabled,
      child: Material(
        color: accent ? t.accentTint : t.queueChip,
        borderRadius: AppRadii.all(AppRadii.r12),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: ConstrainedBox(
            constraints: BoxConstraints(minHeight: height),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: AppSpacing.s10, vertical: AppSpacing.s6),
              child: Center(
                widthFactor: 1,
                child: Text(
                  label,
                  textAlign: TextAlign.center,
                  style: (accent ? AppTypography.metaStrong : AppTypography.meta).copyWith(color: fg, fontSize: 13.5),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Bottom bar of 07: «Очистить следующие» · «В плейлист».
class QueueBottomBar extends StatelessWidget {
  const QueueBottomBar({super.key, required this.onClear, required this.onSave});

  final VoidCallback? onClear;
  final VoidCallback? onSave;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final l10n = context.l10n;
    return DecoratedBox(
      decoration: BoxDecoration(
        border: Border(top: BorderSide(color: t.queueChip)),
      ),
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(AppSpacing.gutter, AppSpacing.s10, AppSpacing.gutter, AppSpacing.s28),
          child: Row(
            children: [
              Expanded(
                child: QueueFlatButton(label: l10n.queueClearNext, onTap: onClear),
              ),
              const SizedBox(width: AppSpacing.s10),
              Expanded(
                child: QueueFlatButton(label: l10n.queueToPlaylist, onTap: onSave),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// EmptyStateCard of 08: «Дальше — сюрприз».
class QueueSurpriseCard extends StatelessWidget {
  const QueueSurpriseCard({super.key, required this.body, required this.onShowOnce, this.onReshuffle});

  final String body;
  final VoidCallback onShowOnce;
  final VoidCallback? onReshuffle;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final l10n = context.l10n;
    return CustomPaint(
      painter: _DashedRRectPainter(color: t.queueCardBorder, radius: AppRadii.r20),
      child: Container(
        decoration: BoxDecoration(color: t.queueCard, borderRadius: AppRadii.all(AppRadii.r20)),
        padding: const EdgeInsets.fromLTRB(AppSpacing.s20, AppSpacing.s28, AppSpacing.s20, AppSpacing.s28),
        child: Column(
          children: [
            Container(
              width: 56,
              height: 56,
              decoration: BoxDecoration(color: t.accentTint, shape: BoxShape.circle),
              child: Icon(Icons.visibility_off_outlined, color: t.accentOnTint, size: AppSizes.iconL),
            ),
            const SizedBox(height: AppSpacing.s16),
            Semantics(
              header: true,
              child: Text(
                l10n.queueSurpriseTitle,
                textAlign: TextAlign.center,
                style: AppTypography.sheetTitle.copyWith(color: t.textPrimary),
              ),
            ),
            const SizedBox(height: AppSpacing.s8),
            Text(
              body,
              textAlign: TextAlign.center,
              style: AppTypography.caption.copyWith(color: t.textSecondary, fontSize: 13.5),
            ),
            const SizedBox(height: AppSpacing.s18),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: QueueFlatButton(label: l10n.queueShowOnce, onTap: onShowOnce, accent: true, height: 40),
                ),
                if (onReshuffle != null) ...[
                  const SizedBox(width: AppSpacing.s8),
                  Expanded(
                    child: QueueFlatButton(label: l10n.queueReshuffle, onTap: onReshuffle, height: 40),
                  ),
                ],
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _DashedRRectPainter extends CustomPainter {
  _DashedRRectPainter({required this.color, required this.radius});

  final Color color;
  final double radius;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1;
    final rrect = RRect.fromRectAndRadius((Offset.zero & size).deflate(0.5), Radius.circular(radius));
    final path = Path()..addRRect(rrect);
    const dash = 5.0;
    const gap = 4.0;
    for (final metric in path.computeMetrics()) {
      var d = 0.0;
      while (d < metric.length) {
        canvas.drawPath(metric.extractPath(d, d + dash), paint);
        d += dash + gap;
      }
    }
  }

  @override
  bool shouldRepaint(_DashedRRectPainter old) => old.color != color || old.radius != radius;
}

/// SwitchRow card «Скрывать перемешанную очередь» (08).
class QueueHideSwitchCard extends StatelessWidget {
  const QueueHideSwitchCard({super.key, required this.value, required this.onChanged});

  final bool value;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final l10n = context.l10n;
    return Container(
      decoration: BoxDecoration(color: t.queueCard, borderRadius: AppRadii.all(AppRadii.r14)),
      padding: const EdgeInsets.all(AppSpacing.s14),
      child: Row(
        children: [
          Expanded(
            child: ExcludeSemantics(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(l10n.queueHideShuffled, style: AppTypography.cardTitle.copyWith(color: t.textPrimary)),
                  const SizedBox(height: AppSpacing.s2),
                  Text(l10n.queueHideShuffledCaption, style: AppTypography.caption.copyWith(color: t.textSecondary)),
                ],
              ),
            ),
          ),
          const SizedBox(width: AppSpacing.s12),
          AppSwitch(
            value: value,
            onChanged: onChanged,
            thumbOnColor: t.queueCard,
            semanticLabel: '${l10n.queueHideShuffled}. ${l10n.queueHideShuffledCaption}',
          ),
        ],
      ),
    );
  }
}

/// Swipe under-layer: «Удалить» on `swipeDelete` (right) or «Играть далее»
/// on `accentTint` (left).
class QueueSwipeBackground extends StatelessWidget {
  const QueueSwipeBackground({super.key, required this.remove});

  /// Remove (swipe left) vs play next (swipe right).
  final bool remove;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final l10n = context.l10n;
    return Container(
      decoration: BoxDecoration(color: remove ? t.swipeDelete : t.accentTint, borderRadius: AppRadii.all(AppRadii.r12)),
      padding: const EdgeInsets.symmetric(horizontal: AppSpacing.s18),
      alignment: remove ? Alignment.centerRight : Alignment.centerLeft,
      child: Text(
        remove ? l10n.queueDelete : l10n.queuePlayNext,
        style: AppTypography.metaStrong.copyWith(color: remove ? t.textPrimary : t.accentOnTint),
      ),
    );
  }
}
