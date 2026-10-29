import 'package:flutter/material.dart';

import '../../domain/tag_editor.dart';
import '../../l10n/l10n.dart';
import '../../ui/theme/app_theme.dart';
import 'tag_editor_widgets.dart';

/// Result of a batch (or of an undo): counts and the failed files with their messages.
class TagEditorReport extends StatelessWidget {
  const TagEditorReport({super.key, required this.report, required this.onDone});

  final BatchReport report;
  final VoidCallback onDone;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final l10n = context.l10n;
    final failures = report.failures;
    return Column(
      children: [
        Expanded(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(AppSpacing.gutter, AppSpacing.s8, AppSpacing.gutter, AppSpacing.s16),
            children: [
              Text(
                l10n.tagEditorReportSummary(report.okCount, report.failedCount),
                key: const ValueKey('report-summary'),
                style: AppTypography.sectionTitle.copyWith(color: t.textPrimary),
              ),
              if (failures.isNotEmpty) ...[
                const SizedBox(height: AppSpacing.s14),
                TagCard(
                  heading: l10n.tagEditorReportFailures,
                  children: [
                    for (final f in failures)
                      Padding(
                        padding: const EdgeInsets.only(bottom: AppSpacing.s6),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              f.path.isEmpty ? '#${f.trackId}' : _fileName(f.path),
                              style: AppTypography.caption.copyWith(color: t.textPrimary, fontWeight: FontWeight.w600),
                            ),
                            Text(f.error ?? '', style: AppTypography.caption.copyWith(color: AppColors.danger)),
                          ],
                        ),
                      ),
                  ],
                ),
              ],
            ],
          ),
        ),
        TagBottomBar(
          secondaryLabel: l10n.commonBack,
          onSecondary: onDone,
          primaryLabel: l10n.tagEditorDone,
          onPrimary: onDone,
        ),
      ],
    );
  }

  static String _fileName(String path) => path.substring(path.lastIndexOf('/') + 1);
}
