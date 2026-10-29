import 'package:flutter/material.dart';

import '../theme/app_theme.dart';

/// UPPERCASE overline section header with an optional trailing note
/// (e.g. «учтено в волне» in `accentLight`).
class SectionHeader extends StatelessWidget {
  const SectionHeader({
    super.key,
    required this.title,
    this.note,
    this.noteAccent = false,
    this.padding = const EdgeInsets.fromLTRB(
      0,
      AppSpacing.s16,
      0,
      AppSpacing.s8,
    ),
  });

  /// Header text (upper-cased for display).
  final String title;

  /// Optional trailing note.
  final String? note;

  /// Draw [note] in `accentLight` instead of `textSecondary`.
  final bool noteAccent;

  /// Outer padding.
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return Padding(
      padding: padding,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.baseline,
        textBaseline: TextBaseline.alphabetic,
        children: [
          Expanded(
            child: Semantics(
              header: true,
              child: Text(
                title.toUpperCase(),
                style: AppTypography.overline.copyWith(color: t.textTertiary),
              ),
            ),
          ),
          if (note != null) ...[
            const SizedBox(width: AppSpacing.s8),
            Flexible(
              child: Text(
                note!,
                textAlign: TextAlign.end,
                style: AppTypography.navLabel.copyWith(
                  color: noteAccent ? t.accentLight : t.textSecondary,
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}
