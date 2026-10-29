import 'package:flutter/material.dart';

import '../../../ui/theme/app_theme.dart';
import '../player_format.dart';

/// One option of [SheetSegmentedControl].
class SegmentOption<T> {
  const SegmentOption(this.value, this.label);
  final T value;
  final String label;
}

/// r12 `sheetTile` track with equal 40h cells; the selected cell gets an
/// inverted (`textPrimary`) or accent thumb (DESIGN #6).
class SheetSegmentedControl<T> extends StatelessWidget {
  const SheetSegmentedControl({
    super.key,
    required this.options,
    required this.selected,
    required this.onChanged,
    this.accentValues = const {},
    this.semanticLabel,
  });

  final List<SegmentOption<T>> options;

  /// Selected value; null = nothing highlighted.
  final T? selected;
  final ValueChanged<T>? onChanged;

  /// Values whose selected thumb is `accent` instead of `textPrimary` (Волна).
  final Set<T> accentValues;
  final String? semanticLabel;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return Semantics(
      container: true,
      label: semanticLabel,
      explicitChildNodes: true,
      child: DecoratedBox(
        decoration: BoxDecoration(color: t.sheetTile, borderRadius: AppRadii.all(AppRadii.r12)),
        child: Padding(
          padding: const EdgeInsets.all(AppSpacing.s4),
          child: IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (final o in options)
                  Expanded(
                    child: _SegmentCell(
                      label: o.label,
                      selected: o.value == selected,
                      accent: accentValues.contains(o.value),
                      onTap: onChanged == null ? null : () => onChanged!(o.value),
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

class _SegmentCell extends StatelessWidget {
  const _SegmentCell({required this.label, required this.selected, required this.accent, this.onTap});

  final String label;
  final bool selected;
  final bool accent;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final bg = selected ? (accent ? t.accent : t.textPrimary) : Colors.transparent;
    final fg = selected ? t.textOnLight : t.textPrimary;
    return Semantics(
      button: true,
      selected: selected,
      inMutuallyExclusiveGroup: true,
      child: Material(
        color: bg,
        borderRadius: AppRadii.all(AppRadii.r9),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 40),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: AppSpacing.s4, vertical: AppSpacing.s6),
              child: Center(
                child: Text(
                  label,
                  textAlign: TextAlign.center,
                  style: AppTypography.chip.copyWith(color: fg).withWeight(selected ? 600 : 400),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// One tile of [PresetGrid].
class PresetItem {
  const PresetItem({required this.label, required this.selected, this.onTap, this.span = 1, this.semanticLabel});
  final String label;
  final bool selected;
  final VoidCallback? onTap;

  /// Number of grid columns the tile occupies.
  final int span;
  final String? semanticLabel;
}

/// Grid of 44h r12 `sheetTile` buttons, gap 8; selected = [selectedColor]
/// fill with dark 700 text (DESIGN #24).
class PresetGrid extends StatelessWidget {
  const PresetGrid({super.key, required this.items, this.columns = 3, this.selectedColor});

  final List<PresetItem> items;
  final int columns;

  /// Defaults to `accent` (timer: `teal`).
  final Color? selectedColor;

  @override
  Widget build(BuildContext context) {
    final rows = <List<PresetItem>>[];
    var used = columns;
    for (final item in items) {
      if (used + item.span > columns) {
        rows.add([]);
        used = 0;
      }
      rows.last.add(item);
      used += item.span;
    }
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (var r = 0; r < rows.length; r++) ...[
          if (r > 0) const SizedBox(height: AppSpacing.s8),
          IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (var i = 0; i < rows[r].length; i++) ...[
                  if (i > 0) const SizedBox(width: AppSpacing.s8),
                  Expanded(
                    flex: rows[r][i].span,
                    child: _PresetTile(item: rows[r][i], selectedColor: selectedColor),
                  ),
                ],
                // Keep tile widths equal in a partially filled row.
                if (rows[r].fold<int>(0, (a, i) => a + i.span) case final n when n < columns) ...[
                  const SizedBox(width: AppSpacing.s8),
                  Spacer(flex: columns - n),
                ],
              ],
            ),
          ),
        ],
      ],
    );
  }
}

class _PresetTile extends StatelessWidget {
  const _PresetTile({required this.item, this.selectedColor});

  final PresetItem item;
  final Color? selectedColor;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final selected = item.selected;
    return Semantics(
      button: true,
      selected: selected,
      label: item.semanticLabel,
      excludeSemantics: item.semanticLabel != null,
      child: Material(
        color: selected ? (selectedColor ?? t.accent) : t.sheetTile,
        borderRadius: AppRadii.all(AppRadii.r12),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: item.onTap,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: AppSizes.hitTarget),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: AppSpacing.s4, vertical: AppSpacing.s6),
              child: Center(
                child: Text(
                  item.label,
                  textAlign: TextAlign.center,
                  style: AppTypography.chip
                      .copyWith(color: selected ? t.textOnLight : t.textPrimary)
                      .withWeight(selected ? 700 : 500),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// 6h slider with a 26px `textPrimary` thumb and tick labels beneath (DESIGN #26).
class TickSlider extends StatelessWidget {
  const TickSlider({
    super.key,
    required this.value,
    required this.min,
    required this.max,
    required this.ticks,
    this.divisions,
    this.onChanged,
    this.onChangeEnd,
    this.activeColor,
    this.semanticFormatter,
  });

  final double value;
  final double min;
  final double max;
  final int? divisions;
  final List<String> ticks;
  final ValueChanged<double>? onChanged;
  final ValueChanged<double>? onChangeEnd;
  final Color? activeColor;
  final SemanticFormatterCallback? semanticFormatter;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SliderTheme(
          data: SliderThemeData(
            trackHeight: 6,
            activeTrackColor: activeColor ?? t.accent,
            inactiveTrackColor: t.sliderTrack,
            thumbColor: t.textPrimary,
            overlayColor: t.textPrimary.withValues(alpha: 0.08),
            thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 13, elevation: 4),
            trackShape: const RoundedRectSliderTrackShape(),
            showValueIndicator: ShowValueIndicator.never,
            tickMarkShape: SliderTickMarkShape.noTickMark,
            padding: EdgeInsets.zero,
          ),
          child: SizedBox(
            height: 28,
            child: Slider(
              value: value.clamp(min, max),
              min: min,
              max: max,
              divisions: divisions,
              onChanged: onChanged,
              onChangeEnd: onChangeEnd,
              semanticFormatterCallback: semanticFormatter,
            ),
          ),
        ),
        const SizedBox(height: AppSpacing.s4),
        ExcludeSemantics(
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              for (final tick in ticks) Text(tick, style: AppTypography.badge.copyWith(color: t.textTertiary)),
            ],
          ),
        ),
      ],
    );
  }
}

/// Round −/+ button of a stepper ([size] 60 on the speed sheet, 36 compact).
class RoundStepButton extends StatelessWidget {
  const RoundStepButton({
    super.key,
    required this.icon,
    required this.semanticLabel,
    this.onPressed,
    this.size = 60,
    this.color,
  });

  final IconData icon;
  final String semanticLabel;
  final VoidCallback? onPressed;
  final double size;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final enabled = onPressed != null;
    return Semantics(
      button: true,
      enabled: enabled,
      label: semanticLabel,
      excludeSemantics: true,
      onTap: onPressed,
      child: SizedBox.square(
        // Keep the 44 hit target for the compact variant.
        dimension: size < AppSizes.hitTarget ? AppSizes.hitTarget : size,
        child: Center(
          child: Material(
            color: color ?? t.sheetTile,
            shape: const CircleBorder(),
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              onTap: onPressed,
              child: SizedBox.square(
                dimension: size,
                child: Icon(icon, size: size >= 60 ? 26 : 18, color: enabled ? t.textPrimary : t.textTertiary),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// 52h r16 primary-light CTA («Запустить»).
class SheetPrimaryButton extends StatelessWidget {
  const SheetPrimaryButton({super.key, required this.label, this.onPressed, this.color});

  final String label;
  final VoidCallback? onPressed;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return Semantics(
      button: true,
      child: Material(
        color: color ?? t.textPrimary,
        borderRadius: AppRadii.all(AppRadii.r16),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onPressed,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 52),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: AppSpacing.s12, vertical: AppSpacing.s8),
              child: Center(
                child: Text(
                  label,
                  textAlign: TextAlign.center,
                  style: AppTypography.body.copyWith(color: t.textOnLight).withWeight(600),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// 48h r14 secondary button (`sheetTile`).
class SheetSecondaryButton extends StatelessWidget {
  const SheetSecondaryButton({super.key, required this.label, this.onPressed, this.semanticLabel});

  final String label;
  final VoidCallback? onPressed;
  final String? semanticLabel;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return Semantics(
      button: true,
      label: semanticLabel,
      excludeSemantics: semanticLabel != null,
      child: Material(
        color: t.sheetTile,
        borderRadius: AppRadii.all(AppRadii.r14),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onPressed,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 48),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: AppSpacing.s12, vertical: AppSpacing.s8),
              child: Center(
                child: Text(
                  label,
                  textAlign: TextAlign.center,
                  style: AppTypography.body.copyWith(color: t.textPrimary).withWeight(500),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
