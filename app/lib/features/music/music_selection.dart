import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../l10n/l10n.dart';
import '../../ui/theme/app_theme.dart';
import '../../ui/widgets/widgets.dart';
import 'music_header.dart';

/// SelectionAppBar (design 03): ✕ · «Выбрано: N» · «Все». Pinned header of the lists: exactly
/// `MusicHeaderMetrics.top + MusicHeaderMetrics.selectionContent` high.
class MusicSelectionAppBar extends StatelessWidget {
  const MusicSelectionAppBar({super.key, required this.count, required this.onCancel, required this.onSelectAll});

  final int count;
  final VoidCallback onCancel;
  final VoidCallback onSelectAll;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final t = context.tokens;
    return ColoredBox(
      color: t.surface1,
      child: Padding(
        padding: EdgeInsets.fromLTRB(AppSpacing.s8, MusicHeaderMetrics.top(context), AppSpacing.s8, AppSpacing.s4),
        child: Row(
          children: [
            AppIconButton(icon: Icons.close, semanticLabel: l10n.selectionCancel, onPressed: onCancel),
            const SizedBox(width: AppSpacing.s4),
            Expanded(
              child: Semantics(
                header: true,
                liveRegion: true,
                child: Text(
                  l10n.selectionCount(count),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppTypography.appBarTitle.copyWith(color: t.textPrimary),
                ),
              ),
            ),
            Semantics(
              button: true,
              label: l10n.selectionSelectAll,
              excludeSemantics: true,
              child: TextButton(
                onPressed: onSelectAll,
                child: Text(l10n.selectionAll, style: AppTypography.metaStrong.copyWith(color: t.accent)),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// One action of [MusicSelectionActions].
class MusicSelectionAction {
  const MusicSelectionAction({required this.icon, required this.label, required this.onTap, this.destructive = false});

  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final bool destructive;
}

/// SheetActionGrid-style panel (68h r14 tiles, 4 per row) docked at the
/// bottom while selecting.
class MusicSelectionActions extends StatelessWidget {
  const MusicSelectionActions({super.key, required this.actions});

  final List<MusicSelectionAction> actions;

  static const int _perRow = 4;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final rows = <List<MusicSelectionAction>>[
      for (var i = 0; i < actions.length; i += _perRow) actions.sublist(i, math.min(i + _perRow, actions.length)),
    ];
    return Semantics(
      container: true,
      label: context.l10n.musicSelectionActions,
      explicitChildNodes: true,
      child: Material(
        color: t.sheet,
        shape: const RoundedRectangleBorder(borderRadius: AppRadii.sheet),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(AppSpacing.gutter, AppSpacing.s14, AppSpacing.gutter, AppSpacing.s12),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              for (var r = 0; r < rows.length; r++) ...[
                if (r > 0) const SizedBox(height: AppSpacing.s8),
                IntrinsicHeight(
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      for (var i = 0; i < _perRow; i++) ...[
                        if (i > 0) const SizedBox(width: AppSpacing.s8),
                        Expanded(child: i < rows[r].length ? _ActionTile(action: rows[r][i]) : const SizedBox()),
                      ],
                    ],
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _ActionTile extends StatelessWidget {
  const _ActionTile({required this.action});

  final MusicSelectionAction action;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final color = action.destructive ? t.danger : t.textPrimary;
    return Semantics(
      button: true,
      label: action.label,
      excludeSemantics: true,
      onTap: action.onTap,
      child: Material(
        color: t.sheetTile,
        borderRadius: AppRadii.all(AppRadii.r14),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: action.onTap,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 68),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: AppSpacing.s4, vertical: AppSpacing.s8),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(action.icon, size: AppSizes.iconM, color: color),
                  const SizedBox(height: AppSpacing.s6),
                  Text(
                    action.label,
                    textAlign: TextAlign.center,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: AppTypography.small.copyWith(color: color),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
