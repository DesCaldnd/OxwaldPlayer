import 'package:flutter/material.dart';

import '../theme/app_theme.dart';

/// Badge colour variants.
enum AppBadgeVariant {
  /// «Новое для вас»: amber tint.
  newItem,

  /// Mood «тёмное · эпичное»: accent tint.
  mood,

  /// Source badge over gradients (`glass`).
  glass,
}

/// 22h r6 badge, 11.5/600.
class AppBadge extends StatelessWidget {
  const AppBadge({
    super.key,
    required this.label,
    this.variant = AppBadgeVariant.newItem,
  });

  final String label;
  final AppBadgeVariant variant;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final (bg, fg) = switch (variant) {
      AppBadgeVariant.newItem => (t.newBadgeBg, t.newBadgeText),
      AppBadgeVariant.mood => (t.accentBadgeBg, t.accentOnTint),
      AppBadgeVariant.glass => (t.glass, t.textGlassChip),
    };
    return Container(
      constraints: const BoxConstraints(minHeight: AppSizes.badgeHeight),
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.s8,
        vertical: AppSpacing.s2,
      ),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: AppRadii.all(AppRadii.r6),
      ),
      child: Center(
        widthFactor: 1,
        heightFactor: 1,
        child: Text(label, style: AppTypography.badge.copyWith(color: fg)),
      ),
    );
  }
}

/// Pill colour variants (FilterChip family).
enum AppPillVariant {
  /// `surface2` + `textPrimary` (or [AppPill.neutralColor]).
  neutral,

  /// Selected-inverted: `textPrimary` fill, background-coloured text.
  inverted,

  /// Selected-accent: `accent` fill, dark text (EQ presets).
  accent,

  /// Accent tint: `accentTint` / `accentOnTint` (Волна active).
  tint,
}

/// 34h pill / filter chip with optional leading icon.
class AppPill extends StatelessWidget {
  const AppPill({
    super.key,
    required this.label,
    this.variant = AppPillVariant.neutral,
    this.selected,
    this.icon,
    this.onTap,
    this.height = AppSizes.filterChipHeight,
    this.neutralColor,
  });

  final String label;
  final AppPillVariant variant;

  /// Selection state for semantics; defaults to `variant != neutral`.
  final bool? selected;
  final IconData? icon;
  final VoidCallback? onTap;

  /// Minimum height (34 or 32).
  final double height;

  /// Background of the neutral variant (e.g. `queueChip`).
  final Color? neutralColor;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final (bg, fg) = switch (variant) {
      AppPillVariant.neutral => (neutralColor ?? t.surface2, t.textPrimary),
      AppPillVariant.inverted => (t.textPrimary, t.bg),
      AppPillVariant.accent => (t.accent, t.textOnLight),
      AppPillVariant.tint => (t.accentTint, t.accentOnTint),
    };
    final isSelected = selected ?? variant != AppPillVariant.neutral;
    final style = AppTypography.meta.copyWith(
      color: fg,
      fontWeight: isSelected ? FontWeight.w600 : FontWeight.w500,
      fontVariations: [FontVariation.weight(isSelected ? 600 : 500)],
    );
    return Semantics(
      button: onTap != null,
      selected: isSelected,
      child: Material(
        color: bg,
        shape: const StadiumBorder(),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: ConstrainedBox(
            constraints: BoxConstraints(minHeight: height),
            child: Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: AppSpacing.s14,
                vertical: AppSpacing.s4,
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (icon != null) ...[
                    Icon(icon, size: AppSizes.iconXS, color: fg),
                    const SizedBox(width: AppSpacing.s6),
                  ],
                  Flexible(child: Text(label, style: style)),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
