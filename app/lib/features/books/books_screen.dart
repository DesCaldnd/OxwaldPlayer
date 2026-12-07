import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:oxwald_core/oxwald_core.dart';

import '../../domain/providers.dart';
import '../../l10n/l10n.dart';
import '../../ui/theme/app_theme.dart';
import '../../ui/widgets/app_icon_button.dart';
import '../../ui/widgets/pills.dart';
import '../../ui/widgets/tab_root_header.dart';
import 'book_actions_sheet.dart';
import 'book_player_screen.dart';
import 'book_widgets.dart';
import 'books_providers.dart';

/// Books tab (§4, screen 14): «Продолжить», status filter chips, book list, hint.
class BooksScreen extends ConsumerStatefulWidget {
  const BooksScreen({super.key, this.onOpenBook});

  /// Opens the book player; defaults to pushing [BookPlayerScreen.location].
  final ValueChanged<int>? onOpenBook;

  @override
  ConsumerState<BooksScreen> createState() => _BooksScreenState();
}

class _BooksScreenState extends ConsumerState<BooksScreen> {
  bool _searching = false;
  String _query = '';

  void _open(int bookId) {
    if (widget.onOpenBook != null) return widget.onOpenBook!(bookId);
    GoRouter.maybeOf(context)?.push<void>(BookPlayerScreen.location(bookId));
  }

  Future<void> _play(int bookId) async {
    await ref.read(bookPlaybackProvider).playBook(bookId);
    if (mounted) _open(bookId);
  }

  bool _matches(BookListItem item) {
    final q = _query.trim().toLowerCase();
    if (q.isEmpty) return true;
    return item.book.title.toLowerCase().contains(q) || item.book.author.toLowerCase().contains(q);
  }

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final l10n = context.l10n;
    final books = (ref.watch(booksListProvider).value ?? const <BookListItem>[]).where(_matches).toList();
    final filter = ref.watch(booksFilterProvider);
    final cont = _query.isEmpty ? continueBook(books) : null;
    int count(BookStatus s) => books.where((b) => b.status == s).length;
    final shown = books.where((b) => b.status == filter).toList()
      ..sort((a, b) {
        final c = b.book.updatedAt.compareTo(a.book.updatedAt);
        return c != 0 ? c : naturalCompare(a.book.title, b.book.title);
      });

    final loading = !ref.watch(booksListProvider).hasValue;
    return Scaffold(
      backgroundColor: t.bg,
      body: ListView(
        key: const PageStorageKey<String>('tab-books'),
        padding: EdgeInsets.only(bottom: context.contentBottomPadding),
        children: [
          TabRootHeader(
            title: l10n.booksTitle,
            actions: [
              AppIconButton(
                icon: _searching ? Icons.close_rounded : Icons.search_rounded,
                semanticLabel: _searching ? l10n.commonClose : l10n.commonSearch,
                onPressed: () => setState(() {
                  _searching = !_searching;
                  _query = '';
                }),
              ),
            ],
          ),
          if (_searching)
            Padding(
              padding: const EdgeInsets.fromLTRB(AppSpacing.gutter, AppSpacing.s12, AppSpacing.gutter, 0),
              child: TextField(
                key: const ValueKey('booksSearchField'),
                autofocus: true,
                style: AppTypography.body.copyWith(color: t.textPrimary),
                decoration: InputDecoration(hintText: l10n.commonSearch),
                onChanged: (v) => setState(() => _query = v),
              ),
            ),
          if (cont != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(AppSpacing.gutter, AppSpacing.s14, AppSpacing.gutter, 0),
              child: ContinueBookCard(item: cont, onOpen: () => _open(cont.id), onPlay: () => _play(cont.id)),
            ),
          if (!loading && books.isEmpty && _query.isEmpty)
            Padding(
              padding: const EdgeInsets.fromLTRB(AppSpacing.gutter, AppSpacing.s32, AppSpacing.gutter, 0),
              child: Text(
                l10n.booksEmpty,
                textAlign: TextAlign.center,
                style: AppTypography.sectionTitle.copyWith(color: t.textSecondary),
              ),
            )
          else ...[
            Padding(
              padding: const EdgeInsets.fromLTRB(AppSpacing.gutter, AppSpacing.s16, AppSpacing.gutter, AppSpacing.s4),
              child: Wrap(
                spacing: AppSpacing.chipGap,
                runSpacing: AppSpacing.chipGap,
                children: [
                  for (final (status, label) in [
                    (BookStatus.listening, l10n.booksFilterListening(count(BookStatus.listening))),
                    (BookStatus.notStarted, l10n.booksFilterNotStarted(count(BookStatus.notStarted))),
                    (BookStatus.finished, l10n.booksFilterFinished(count(BookStatus.finished))),
                  ])
                    AppPill(
                      key: ValueKey('booksFilter-${status.name}'),
                      label: label,
                      variant: status == filter ? AppPillVariant.inverted : AppPillVariant.neutral,
                      onTap: () => ref.read(booksFilterProvider.notifier).select(status),
                    ),
                ],
              ),
            ),
            if (shown.isEmpty && !loading)
              Padding(
                padding: const EdgeInsets.fromLTRB(AppSpacing.gutter, AppSpacing.s16, AppSpacing.gutter, 0),
                child: Text(
                  l10n.booksEmptyFilter,
                  textAlign: TextAlign.center,
                  style: AppTypography.meta.copyWith(color: t.textSecondary),
                ),
              ),
            for (final item in shown)
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: AppSpacing.gutter),
                child: BookTile(
                  item: item,
                  onTap: () => _open(item.id),
                  onLongPress: () => showBookActionsSheet(context, item),
                ),
              ),
          ],
          Padding(
            padding: const EdgeInsets.fromLTRB(AppSpacing.gutter, AppSpacing.s16, AppSpacing.gutter, 0),
            child: HintCard(text: l10n.booksHint),
          ),
        ],
      ),
    );
  }
}
