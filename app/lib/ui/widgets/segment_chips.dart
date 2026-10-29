import 'package:flutter/material.dart';

import '../theme/app_theme.dart';

/// Library grouping chips (Все / Папки / Исполнители / Альбомы): horizontally
/// scrollable 36h pills; selected = inverted (`textPrimary` fill).
class SegmentChips extends StatelessWidget {
  const SegmentChips({
    super.key,
    required this.labels,
    required this.selectedIndex,
    required this.onSelected,
    this.semanticLabel,
    this.padding = const EdgeInsets.fromLTRB(
      AppSpacing.gutter,
      AppSpacing.s12,
      AppSpacing.gutter,
      0,
    ),
  });

  /// Chip labels.
  final List<String> labels;

  /// Index of the selected chip.
  final int selectedIndex;

  /// Called with the tapped chip's index.
  final ValueChanged<int> onSelected;

  /// Spoken label of the group (e.g. «Группировка»).
  final String? semanticLabel;

  /// Outer padding.
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      container: true,
      label: semanticLabel,
      explicitChildNodes: true,
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        padding: padding,
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            for (var i = 0; i < labels.length; i++) ...[
              if (i > 0) const SizedBox(width: AppSpacing.chipGap),
              _SegmentChip(
                label: labels[i],
                selected: i == selectedIndex,
                onTap: () => onSelected(i),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _SegmentChip extends StatelessWidget {
  const _SegmentChip({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return Semantics(
      button: true,
      selected: selected,
      inMutuallyExclusiveGroup: true,
      child: Material(
        color: selected ? t.textPrimary : t.surface2,
        shape: const StadiumBorder(),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: ConstrainedBox(
            constraints: const BoxConstraints(
              minHeight: AppSizes.segmentChipHeight,
            ),
            child: Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: AppSpacing.s16,
                vertical: AppSpacing.s4,
              ),
              child: Center(
                widthFactor: 1,
                heightFactor: 1,
                child: Text(
                  label,
                  maxLines: 1,
                  style:
                      (selected
                              ? AppTypography.chipSelected
                              : AppTypography.chip)
                          .copyWith(
                            color: selected ? t.textOnLight : t.textPrimary,
                          ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
