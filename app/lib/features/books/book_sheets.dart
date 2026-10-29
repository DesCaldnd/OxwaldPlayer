import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:oxwald_core/oxwald_core.dart';

import '../../domain/providers.dart';
import '../../l10n/l10n.dart';
import '../../ui/theme/app_theme.dart';
import '../../ui/widgets/app_bottom_sheet.dart';
import '../../ui/widgets/app_icon_button.dart';
import 'books_providers.dart';

/// Chapter list; tapping a chapter calls [onJump] with its index and closes the sheet.
Future<void> showChaptersSheet(BuildContext context, {required int bookId, required ValueChanged<int> onJump}) =>
    showAppBottomSheet<void>(
      context: context,
      builder: (_) => ChaptersSheet(bookId: bookId, onJump: onJump),
    );

class ChaptersSheet extends ConsumerWidget {
  const ChaptersSheet({super.key, required this.bookId, required this.onJump});

  final int bookId;
  final ValueChanged<int> onJump;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = context.tokens;
    final l10n = context.l10n;
    final view = ref.watch(bookViewProvider(bookId));
    final current = view?.chapterIdx;
    final count = view?.chapterCount ?? 0;
    return AppBottomSheet(
      title: l10n.bookPlayerChapters,
      child: ListView.builder(
        shrinkWrap: true,
        itemCount: view == null || view.chapters.isEmpty ? 0 : count,
        itemBuilder: (context, i) {
          final c = view!.chapters[i];
          final selected = i == current;
          final color = selected ? t.amber : t.textPrimary;
          return ListTile(
            key: ValueKey('chapter-$i'),
            selected: selected,
            contentPadding: EdgeInsets.zero,
            leading: SizedBox(
              width: 32,
              child: Text('${i + 1}', style: AppTypography.metaStrong.copyWith(color: color)),
            ),
            title: Text(
              c.title,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: AppTypography.listTitle.copyWith(color: color),
            ),
            trailing: Text(
              formatDuration(view.timeline.chapterDurationMs(i)),
              style: AppTypography.meta.copyWith(color: t.textSecondary),
            ),
            onTap: () {
              Navigator.of(context).pop();
              onJump(i);
            },
          );
        },
      ),
    );
  }
}

/// Bookmarks: add with a note, list (tap → [onJump] with the absolute position), delete.
Future<void> showBookmarksSheet(
  BuildContext context, {
  required int bookId,
  required ValueChanged<int> onJump,
  required VoidCallback onAdd,
}) => showAppBottomSheet<void>(
  context: context,
  builder: (_) => BookmarksSheet(bookId: bookId, onJump: onJump, onAdd: onAdd),
);

class BookmarksSheet extends ConsumerWidget {
  const BookmarksSheet({super.key, required this.bookId, required this.onJump, required this.onAdd});

  final int bookId;
  final ValueChanged<int> onJump;
  final VoidCallback onAdd;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = context.tokens;
    final l10n = context.l10n;
    final view = ref.watch(bookViewProvider(bookId));
    final marks = ref.watch(bookmarksProvider(bookId)).value ?? const <Bookmark>[];
    return AppBottomSheet(
      title: l10n.bookPlayerBookmarks,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedBox(
            height: 48,
            child: FilledButton.icon(
              key: const ValueKey('addBookmark'),
              style: FilledButton.styleFrom(
                backgroundColor: t.sheetTile,
                foregroundColor: t.textPrimary,
                shape: RoundedRectangleBorder(borderRadius: AppRadii.all(AppRadii.r14)),
              ),
              onPressed: onAdd,
              icon: const Icon(Icons.bookmark_add_outlined),
              label: Text(l10n.bookPlayerAddBookmark, style: AppTypography.button),
            ),
          ),
          const SizedBox(height: AppSpacing.s12),
          if (marks.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: AppSpacing.s16),
              child: Text(
                l10n.bookPlayerNoBookmarks,
                textAlign: TextAlign.center,
                style: AppTypography.meta.copyWith(color: t.textSecondary),
              ),
            )
          else
            Flexible(
              child: ListView(
                shrinkWrap: true,
                children: [
                  for (final m in marks)
                    ListTile(
                      key: ValueKey('bookmark-${m.id}'),
                      contentPadding: EdgeInsets.zero,
                      leading: Icon(Icons.bookmark_rounded, color: t.amber),
                      title: Text(
                        m.note.isEmpty ? _chapterTitle(view, m.positionMs) : m.note,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: AppTypography.listTitle.copyWith(color: t.textPrimary),
                      ),
                      subtitle: Text(
                        _where(l10n, view, m.positionMs),
                        style: AppTypography.small.copyWith(color: t.textSecondary),
                      ),
                      trailing: AppIconButton(
                        icon: Icons.delete_outline_rounded,
                        semanticLabel: l10n.bookPlayerDeleteBookmark,
                        color: t.textSecondary,
                        onPressed: () => ref.read(booksRepositoryProvider).deleteBookmark(m.id),
                      ),
                      onTap: () {
                        Navigator.of(context).pop();
                        onJump(m.positionMs);
                      },
                    ),
                ],
              ),
            ),
        ],
      ),
    );
  }

  static String _chapterTitle(BookView? view, int absMs) {
    if (view == null || view.chapters.isEmpty) return formatDuration(absMs);
    return view.chapters[view.chapterOf(absMs)].title;
  }

  /// «Глава 7 из 40 · 12:34».
  static String _where(AppLocalizations l10n, BookView? view, int absMs) {
    if (view == null) return formatDuration(absMs);
    final cp = view.timeline.fromAbsolute(absMs);
    return l10n.commonMetaJoin(
      l10n.booksChapterOf(cp.chapterIdx + 1, view.chapterCount),
      formatDuration(cp.msInChapter),
    );
  }
}

/// Asks for an optional note; resolves to the note (possibly empty), or null when cancelled.
Future<String?> showAddBookmarkDialog(BuildContext context) => showDialog<String>(
  context: context,
  barrierColor: context.tokens.scrim,
  builder: (_) => const _AddBookmarkDialog(),
);

class _AddBookmarkDialog extends StatefulWidget {
  const _AddBookmarkDialog();

  @override
  State<_AddBookmarkDialog> createState() => _AddBookmarkDialogState();
}

class _AddBookmarkDialogState extends State<_AddBookmarkDialog> {
  final _note = TextEditingController();

  @override
  void dispose() {
    _note.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final l10n = context.l10n;
    return AlertDialog(
      backgroundColor: t.sheet,
      title: Text(l10n.bookPlayerAddBookmark, style: AppTypography.sheetTitle.copyWith(color: t.textPrimary)),
      content: TextField(
        key: const ValueKey('bookmarkNote'),
        controller: _note,
        autofocus: true,
        maxLines: 3,
        minLines: 1,
        style: AppTypography.body.copyWith(color: t.textPrimary),
        decoration: InputDecoration(labelText: l10n.bookPlayerBookmarkNote),
        onSubmitted: (v) => Navigator.of(context).pop(v.trim()),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(l10n.commonCancel, style: AppTypography.button.copyWith(color: t.textPrimary)),
        ),
        TextButton(
          key: const ValueKey('saveBookmark'),
          onPressed: () => Navigator.of(context).pop(_note.text.trim()),
          child: Text(l10n.bookPlayerBookmarkSave, style: AppTypography.button.copyWith(color: t.amber)),
        ),
      ],
    );
  }
}
