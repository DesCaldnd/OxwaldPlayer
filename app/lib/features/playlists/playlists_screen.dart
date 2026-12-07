import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../domain/playlists.dart';
import '../../domain/providers.dart';
import '../../l10n/l10n.dart';
import '../../ui/theme/app_theme.dart';
import '../../ui/widgets/app_icon_button.dart';
import '../../ui/widgets/section_header.dart';
import '../../ui/widgets/tab_root_header.dart';
import 'playlist_screen.dart';
import 'playlists_format.dart';
import 'playlists_ports.dart';
import 'playlists_providers.dart';
import 'playlists_widgets.dart';

/// Runs [action], showing «Не удалось выполнить действие» when it throws.
Future<T?> guardPlaylistAction<T>(BuildContext context, Future<T> Function() action) async {
  final messenger = ScaffoldMessenger.maybeOf(context);
  final message = context.l10n.playlistsError;
  try {
    return await action();
  } on Object {
    messenger?.showSnackBar(SnackBar(content: Text(message)));
    return null;
  }
}

/// Playlists tab (screen 16): autoplaylists, the user's playlists, import / export.
class PlaylistsScreen extends ConsumerWidget {
  const PlaylistsScreen({super.key});

  void _open(BuildContext context, int id) => GoRouter.maybeOf(context)?.push<void>(PlaylistScreen.location(id));

  Future<void> _create(BuildContext context, WidgetRef ref) async {
    final l10n = context.l10n;
    final name = await showPlaylistNameDialog(context, title: l10n.playlistsNew, confirmLabel: l10n.playlistsCreate);
    if (name == null || !context.mounted) return;
    final id = await guardPlaylistAction(context, () => ref.read(playlistsRepositoryProvider).create(name));
    if (id != null && context.mounted) _open(context, id);
  }

  Future<void> _import(BuildContext context, WidgetRef ref) async {
    final l10n = context.l10n;
    final messenger = ScaffoldMessenger.maybeOf(context);
    final path = await ref.read(playlistFilePickerProvider).pickPlaylistFile();
    if (path == null || !context.mounted) return;
    final result = await guardPlaylistAction(context, () => ref.read(playlistsRepositoryProvider).importM3u(path));
    if (result == null) return;
    messenger?.showSnackBar(
      SnackBar(content: Text(l10n.playlistsImported(result.name, result.added, result.unresolved))),
    );
  }

  Future<void> _exportAll(BuildContext context, WidgetRef ref, List<PlaylistSummary> mine) async {
    final l10n = context.l10n;
    final messenger = ScaffoldMessenger.maybeOf(context);
    final dir = await ref.read(playlistFilePickerProvider).pickExportDirectory();
    if (dir == null || !context.mounted) return;
    final repo = ref.read(playlistsRepositoryProvider);
    final done = await guardPlaylistAction(context, () async {
      for (final p in mine) {
        await repo.exportM3u(p.id, dir);
      }
      return mine.length;
    });
    if (done != null) messenger?.showSnackBar(SnackBar(content: Text(l10n.playlistsExportedMany(done))));
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = context.tokens;
    final l10n = context.l10n;
    final all = ref.watch(playlistsProvider).value ?? const <PlaylistSummary>[];
    final auto = all.where((p) => p.isAuto).toList()
      ..sort((a, b) => (a.autoKind?.index ?? 99).compareTo(b.autoKind?.index ?? 99));
    final smart = [
      for (final p in auto)
        if (!isMoodKind(p.autoKind)) p,
    ];
    final moods = [
      for (final p in auto)
        if (isMoodKind(p.autoKind)) p,
    ];
    final mine = [
      for (final p in all)
        if (!p.isAuto) p,
    ];

    Widget cards(List<PlaylistSummary> list) => SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      padding: const EdgeInsets.symmetric(horizontal: AppSpacing.gutter),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (var i = 0; i < list.length; i++) ...[
            if (i > 0) const SizedBox(width: AppSpacing.s12),
            SmartPlaylistCard(
              key: ValueKey('smart-${list[i].id}'),
              playlist: list[i],
              onTap: () => _open(context, list[i].id),
            ),
          ],
        ],
      ),
    );

    const headerPadding = EdgeInsets.fromLTRB(AppSpacing.gutter, AppSpacing.s16, AppSpacing.gutter, AppSpacing.s8);
    return Scaffold(
      backgroundColor: t.bg,
      body: ListView(
        key: const PageStorageKey<String>('tab-playlists'),
        padding: EdgeInsets.only(bottom: context.contentBottomPadding),
        children: [
          TabRootHeader(
            title: l10n.playlistsTitle,
            actions: [
              AppIconButton(icon: Icons.add, semanticLabel: l10n.playlistsNew, onPressed: () => _create(context, ref)),
            ],
          ),
          if (smart.isNotEmpty) ...[
            SectionHeader(title: l10n.playlistsSmartSection, padding: headerPadding),
            cards(smart),
          ],
          if (moods.isNotEmpty) ...[
            SectionHeader(title: l10n.playlistsMoodSection, padding: headerPadding),
            cards(moods),
          ],
          SectionHeader(title: l10n.playlistsMine, padding: headerPadding),
          for (final p in mine)
            PlaylistTile(
              key: ValueKey('playlist-${p.id}'),
              playlist: p,
              onTap: () => _open(context, p.id),
              onPlay: () => ref.read(playlistActionsProvider).play(p.id, p.name),
            ),
          Padding(
            padding: const EdgeInsets.fromLTRB(AppSpacing.gutter, AppSpacing.s16, AppSpacing.gutter, 0),
            child: Wrap(
              spacing: AppSpacing.chipGap,
              runSpacing: AppSpacing.chipGap,
              children: [
                _SecondaryButton(
                  key: const ValueKey('playlistsImport'),
                  label: l10n.playlistsImportM3u,
                  onTap: () => _import(context, ref),
                ),
                if (mine.isNotEmpty)
                  _SecondaryButton(
                    key: const ValueKey('playlistsExportAll'),
                    label: l10n.playlistsExport,
                    onTap: () => _exportAll(context, ref, mine),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// 36h r10 secondary button (surface2, 13/500).
class _SecondaryButton extends StatelessWidget {
  const _SecondaryButton({super.key, required this.label, required this.onTap});

  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return Semantics(
      button: true,
      child: Material(
        color: t.surface2,
        borderRadius: AppRadii.all(AppRadii.r10),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 36),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: AppSpacing.s14, vertical: AppSpacing.s6),
              child: Text(
                label,
                style: AppTypography.meta.copyWith(color: t.textPrimary, fontWeight: FontWeight.w500),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
