import 'package:flutter/material.dart';
import 'package:oxwald_design/oxwald_design.dart';

import '../theme/app_theme.dart';
import 'app_switch.dart';

/// Settings row: label + optional caption; trailing value text (or
/// `accentLight` choice), custom widget and/or chevron.
class SettingRow extends StatelessWidget {
  const SettingRow({
    super.key,
    required this.title,
    this.caption,
    this.value,
    this.valueAccent = false,
    this.trailing,
    this.showChevron = false,
    this.onTap,
  });

  final String title;
  final String? caption;

  /// Trailing value text (max width 110).
  final String? value;

  /// Draw [value] in `accentLight` (a choice) instead of `textSecondary`.
  final bool valueAccent;

  /// Custom trailing widget (switch, button…).
  final Widget? trailing;

  /// Show a trailing chevron ›.
  final bool showChevron;

  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return Material(
      type: MaterialType.transparency,
      child: InkWell(
        onTap: onTap,
        child: ConstrainedBox(
          constraints: BoxConstraints(
            minHeight: caption == null ? AppSizes.settingRow : AppSizes.settingRowWithCaption,
          ),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: OxwaldSpacing.s8),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(title, style: AppTypography.rowLabel.copyWith(color: t.textPrimary)),
                      if (caption != null) ...[
                        const SizedBox(height: AppSpacing.s2),
                        Text(caption!, style: AppTypography.caption.copyWith(color: t.textSecondary)),
                      ],
                    ],
                  ),
                ),
                if (value != null) ...[
                  const SizedBox(width: AppSpacing.s12),
                  ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 110),
                    child: Text(
                      value!,
                      textAlign: TextAlign.end,
                      style: AppTypography.meta.copyWith(color: valueAccent ? t.accentLight : t.textSecondary),
                    ),
                  ),
                ],
                if (trailing != null) ...[const SizedBox(width: AppSpacing.s8), trailing!],
                if (showChevron) ...[
                  const SizedBox(width: AppSpacing.s4),
                  ExcludeSemantics(
                    child: Icon(Icons.chevron_right, size: AppSizes.iconXS, color: t.textSecondary),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Labelled switch row; the whole row toggles.
class SwitchRow extends StatelessWidget {
  const SwitchRow({
    super.key,
    required this.title,
    required this.value,
    required this.onChanged,
    this.caption,
    this.activeColor,
    this.thumbOnColor,
  });

  final String title;
  final String? caption;
  final bool value;
  final ValueChanged<bool>? onChanged;

  /// Track colour when on (default `accent`; timer: `teal`).
  final Color? activeColor;

  /// Thumb colour when on (surface colour under the row).
  final Color? thumbOnColor;

  @override
  Widget build(BuildContext context) {
    return MergeSemantics(
      child: SettingRow(
        title: title,
        caption: caption,
        onTap: onChanged == null ? null : () => onChanged!(!value),
        trailing: AppSwitch(
          value: value,
          onChanged: onChanged,
          activeColor: activeColor,
          thumbOnColor: thumbOnColor ?? context.tokens.surface1,
        ),
      ),
    );
  }
}

/// Settings section on an ecosystem grouped surface.
class SettingGroup extends StatelessWidget {
  const SettingGroup({super.key, this.title, required this.children});

  final String? title;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => OxwaldGroupedList(
    header: title,
    children: [
      for (final child in children)
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: OxwaldSpacing.s16),
          child: child,
        ),
    ],
  );
}
