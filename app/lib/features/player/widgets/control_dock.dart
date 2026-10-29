import 'package:flutter/material.dart';

import '../../../ui/theme/app_theme.dart';
import '../player_format.dart';

/// One dock cell: a value (15/700) or a 20px icon above an 11px label.
class ControlDockItem {
  const ControlDockItem({required this.label, this.value, this.icon, this.highlighted = false, this.onTap})
    : assert(value != null || icon != null);

  final String label;
  final String? value;
  final IconData? icon;

  /// Active state (wave on): `accentOnTint`.
  final bool highlighted;
  final VoidCallback? onTap;
}

/// Player bottom control dock: r18 `glassDock` bar with equal cells (DESIGN #36).
class ControlDock extends StatelessWidget {
  const ControlDock({super.key, required this.items, this.background});

  final List<ControlDockItem> items;

  /// Defaults to `glassDock` (book player: `bookCard`).
  final Color? background;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return DecoratedBox(
      decoration: BoxDecoration(color: background ?? t.glassDock, borderRadius: AppRadii.all(AppRadii.r18)),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: AppSpacing.s6, vertical: AppSpacing.s4),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [for (final item in items) Expanded(child: _DockCell(item: item))],
        ),
      ),
    );
  }
}

class _DockCell extends StatelessWidget {
  const _DockCell({required this.item});

  final ControlDockItem item;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final color = item.highlighted ? t.accentOnTint : t.textPrimary;
    final labelColor = item.highlighted ? t.accentOnTint : t.textPlayerSecondary;
    return Semantics(
      button: true,
      selected: item.highlighted,
      child: Material(
        type: MaterialType.transparency,
        child: InkWell(
          borderRadius: AppRadii.all(AppRadii.r14),
          onTap: item.onTap,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 48, minWidth: 56),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: AppSpacing.s6, horizontal: AppSpacing.s2),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (item.value != null)
                    Text(
                      item.value!,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppTypography.listTitle.copyWith(color: color).withWeight(700),
                    )
                  else
                    Icon(item.icon, size: AppSizes.iconS, color: color),
                  const SizedBox(height: AppSpacing.s2),
                  Text(
                    item.label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    textAlign: TextAlign.center,
                    style: AppTypography.dockLabel.copyWith(color: labelColor),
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
