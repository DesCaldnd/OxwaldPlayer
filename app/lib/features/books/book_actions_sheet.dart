import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:oxwald_core/oxwald_core.dart';

import '../../domain/providers.dart';
import '../../l10n/l10n.dart';
import '../../ui/theme/app_theme.dart';
import '../../ui/widgets/app_bottom_sheet.dart';

/// Long-press menu of a book: mark finished / not started, «Это музыка», delete.
Future<void> showBookActionsSheet(BuildContext context, BookListItem item) => showAppBottomSheet<void>(
  context: context,
  builder: (_) => BookActionsSheet(item: item),
);

class BookActionsSheet extends ConsumerWidget {
  const BookActionsSheet({super.key, required this.item});

  final BookListItem item;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = context.tokens;
    final l10n = context.l10n;
    final repo = ref.read(booksRepositoryProvider);
    final id = item.id;
    final navigator = Navigator.of(context);

    Widget action(String label, IconData icon, Future<void> Function() run, {Color? color}) => ListTile(
      leading: Icon(icon, color: color ?? t.textPrimary),
      title: Text(label, style: AppTypography.body.copyWith(color: color ?? t.textPrimary)),
      onTap: () async {
        navigator.pop();
        await run();
      },
    );

    return AppBottomSheet(
      title: item.book.title,
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (item.status != BookStatus.finished)
              action(l10n.booksMarkFinished, Icons.done_all_rounded, () => repo.setStatus(id, BookStatus.finished)),
            if (item.status != BookStatus.notStarted)
              action(
                l10n.booksMarkNotStarted,
                Icons.restart_alt_rounded,
                () => repo.setStatus(id, BookStatus.notStarted),
              ),
            action(l10n.booksIsMusic, Icons.music_note_rounded, () => repo.markAsMusic(id)),
            ListTile(
              leading: Icon(Icons.delete_outline_rounded, color: t.danger),
              title: Text(l10n.commonDelete, style: AppTypography.body.copyWith(color: t.danger)),
              onTap: () async {
                final ok = await _confirmDelete(context);
                navigator.pop();
                if (ok) await repo.deleteBook(id);
              },
            ),
          ],
        ),
      ),
    );
  }

  static Future<bool> _confirmDelete(BuildContext context) async {
    final l10n = context.l10n;
    final t = context.tokens;
    final result = await showDialog<bool>(
      context: context,
      barrierColor: t.scrim,
      builder: (context) => AlertDialog(
        backgroundColor: t.sheet,
        title: Text(l10n.booksDeleteConfirmTitle, style: AppTypography.sheetTitle.copyWith(color: t.textPrimary)),
        content: Text(l10n.booksDeleteConfirmBody, style: AppTypography.caption.copyWith(color: t.textSecondary)),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: Text(l10n.commonCancel, style: AppTypography.button.copyWith(color: t.textPrimary)),
          ),
          TextButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: Text(l10n.commonDelete, style: AppTypography.button.copyWith(color: t.danger)),
          ),
        ],
      ),
    );
    return result ?? false;
  }
}
