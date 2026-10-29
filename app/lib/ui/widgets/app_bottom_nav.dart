import 'package:flutter/material.dart';

import '../theme/app_theme.dart';

/// One destination of [AppBottomNav].
@immutable
class AppNavItem {
  const AppNavItem({
    required this.icon,
    required this.label,
    IconData? activeIcon,
  }) : activeIcon = activeIcon ?? icon;

  final IconData icon;
  final IconData activeIcon;
  final String label;
}

/// Bottom navigation: 72h, items spaced around, icon 24 + gap 4 + label 11.5;
/// active = `textPrimary` + 600, inactive = `textTertiary`. 1px top border
/// (hidden when the mini player sits directly above).
class AppBottomNav extends StatelessWidget {
  const AppBottomNav({
    super.key,
    required this.items,
    required this.currentIndex,
    required this.onSelected,
    this.showTopBorder = true,
    this.semanticLabel,
  });

  final List<AppNavItem> items;
  final int currentIndex;
  final ValueChanged<int> onSelected;
  final bool showTopBorder;

  /// Group label, e.g. «Разделы».
  final String? semanticLabel;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return Semantics(
      container: true,
      explicitChildNodes: true,
      label: semanticLabel,
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: t.bg,
          border: showTopBorder
              ? Border(top: BorderSide(color: t.navBorder))
              : null,
        ),
        child: SafeArea(
          top: false,
          child: ConstrainedBox(
            constraints: const BoxConstraints(
              minHeight: AppSizes.bottomNavHeight,
            ),
            child: Padding(
              padding: const EdgeInsets.only(bottom: AppSpacing.s6),
              child: Row(
                children: [
                  for (var i = 0; i < items.length; i++)
                    Expanded(
                      child: _NavButton(
                        item: items[i],
                        active: i == currentIndex,
                        onTap: () => onSelected(i),
                      ),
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

class _NavButton extends StatelessWidget {
  const _NavButton({
    required this.item,
    required this.active,
    required this.onTap,
  });

  final AppNavItem item;
  final bool active;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final color = active ? t.textPrimary : t.textTertiary;
    return Semantics(
      button: true,
      selected: active,
      label: item.label,
      excludeSemantics: true,
      onTap: onTap,
      child: InkResponse(
        onTap: onTap,
        containedInkWell: false,
        radius: 36,
        child: ConstrainedBox(
          constraints: const BoxConstraints(
            minWidth: 56,
            minHeight: AppSizes.bottomNavHeight - AppSpacing.s6,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(
                active ? item.activeIcon : item.icon,
                size: AppSizes.iconL,
                color: color,
              ),
              const SizedBox(height: AppSpacing.s4),
              // Labels are capped at 1.3× so five fit side by side; the
              // full label is still announced by TalkBack.
              MediaQuery.withClampedTextScaling(
                maxScaleFactor: 1.3,
                child: Text(
                  item.label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  softWrap: false,
                  style:
                      (active
                              ? AppTypography.navLabelActive
                              : AppTypography.navLabel)
                          .copyWith(color: color),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
