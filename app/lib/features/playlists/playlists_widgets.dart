import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../domain/playlists.dart';
import '../../l10n/l10n.dart';
import '../../ui/theme/app_theme.dart';
import '../../ui/widgets/cover_art.dart';
import 'playlists_format.dart';
import 'playlists_ports.dart';

/// Playlist artwork: the custom image, else a 2×2 mosaic of the track covers (gradient tiles fill the gaps).
class PlaylistCoverView extends ConsumerWidget {
  const PlaylistCoverView({super.key, required this.playlist, required this.size, this.radius = AppRadii.r10});

  final PlaylistSummary playlist;
  final double size;
  final double radius;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final resolve = ref.watch(playlistCoverResolverProvider);
    final custom = playlist.customCover;
    final Widget art;
    if (custom != null && custom.isNotEmpty) {
      art = CoverArt(size: size, radius: radius, seed: custom, image: resolve(custom));
    } else {
      final half = size / 2;
      Widget cell(int i) {
        final ref = i < playlist.coverRefs.length ? playlist.coverRefs[i] : null;
        return CoverArt(
          size: half,
          radius: 0,
          seed: ref ?? '${playlist.name}#$i',
          image: ref == null ? null : resolve(ref),
        );
      }

      art = ClipRRect(
        borderRadius: AppRadii.all(radius),
        child: SizedBox.square(
          dimension: size,
          child: Column(
            children: [
              Row(children: [cell(0), cell(1)]),
              Row(children: [cell(2), cell(3)]),
            ],
          ),
        ),
      );
    }
    return ExcludeSemantics(child: art);
  }
}

/// Smart-playlist card (120×120 gradient, title bottom-left) with the track count below.
class SmartPlaylistCard extends StatelessWidget {
  const SmartPlaylistCard({super.key, required this.playlist, required this.onTap});

  final PlaylistSummary playlist;
  final VoidCallback onTap;

  static const double size = 120;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final l10n = context.l10n;
    final name = playlistDisplayName(l10n, playlist);
    final caption = l10n.commonTracks(playlist.trackCount);
    return Semantics(
      button: true,
      label: l10n.commonMetaJoin(name, caption),
      excludeSemantics: true,
      onTap: onTap,
      child: SizedBox(
        width: size,
        child: InkWell(
          onTap: onTap,
          borderRadius: AppRadii.all(AppRadii.r14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: size,
                height: size,
                padding: const EdgeInsets.all(AppSpacing.s10),
                alignment: Alignment.bottomLeft,
                decoration: BoxDecoration(
                  borderRadius: AppRadii.all(AppRadii.r14),
                  gradient: LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: smartGradient(playlist.autoKind),
                  ),
                ),
                child: Text(
                  name,
                  maxLines: 3,
                  overflow: TextOverflow.ellipsis,
                  style: AppTypography.cardTitle.copyWith(color: Colors.white, fontWeight: FontWeight.w700),
                ),
              ),
              const SizedBox(height: AppSpacing.s6),
              Text(
                caption,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: AppTypography.small.copyWith(color: t.textSecondary),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// User playlist row: 52 mosaic, name, «58 треков · 3 ч 41 мин», round play button.
class PlaylistTile extends StatelessWidget {
  const PlaylistTile({super.key, required this.playlist, required this.onTap, required this.onPlay});

  final PlaylistSummary playlist;
  final VoidCallback onTap;
  final VoidCallback onPlay;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final l10n = context.l10n;
    return Semantics(
      container: true,
      child: InkWell(
        onTap: onTap,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 68),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: AppSpacing.gutter, vertical: AppSpacing.s8),
            child: Row(
              children: [
                PlaylistCoverView(playlist: playlist, size: 52),
                const SizedBox(width: AppSpacing.rowGap),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        playlist.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: AppTypography.listTitleStrong.copyWith(color: t.textPrimary),
                      ),
                      const SizedBox(height: AppSpacing.s2),
                      Text(
                        playlistSubtitle(l10n, playlist),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: AppTypography.meta.copyWith(color: t.textSecondary),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: AppSpacing.s8),
                Semantics(
                  button: true,
                  label: l10n.playlistsPlay,
                  excludeSemantics: true,
                  onTap: onPlay,
                  child: Material(
                    color: t.surface2,
                    shape: const CircleBorder(),
                    clipBehavior: Clip.antiAlias,
                    child: InkWell(
                      onTap: onPlay,
                      child: SizedBox.square(
                        dimension: AppSizes.hitTarget,
                        child: Icon(Icons.play_arrow_rounded, color: t.textPrimary),
                      ),
                    ),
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

/// Dialog asking for a playlist name; returns the trimmed name, or null when cancelled / empty.
Future<String?> showPlaylistNameDialog(
  BuildContext context, {
  required String title,
  required String confirmLabel,
  String initial = '',
}) => showDialog<String>(
  context: context,
  builder: (_) => _NameDialog(title: title, confirmLabel: confirmLabel, initial: initial),
);

class _NameDialog extends StatefulWidget {
  const _NameDialog({required this.title, required this.confirmLabel, required this.initial});

  final String title;
  final String confirmLabel;
  final String initial;

  @override
  State<_NameDialog> createState() => _NameDialogState();
}

class _NameDialogState extends State<_NameDialog> {
  late final TextEditingController _controller = TextEditingController(text: widget.initial);

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _submit() {
    final name = _controller.text.trim();
    if (name.isNotEmpty) Navigator.of(context).pop(name);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return AlertDialog(
      title: Text(widget.title),
      content: TextField(
        key: const ValueKey('playlistNameField'),
        controller: _controller,
        autofocus: true,
        textCapitalization: TextCapitalization.sentences,
        textInputAction: TextInputAction.done,
        decoration: InputDecoration(labelText: l10n.playlistsNameLabel),
        onSubmitted: (_) => _submit(),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.of(context).pop(), child: Text(l10n.commonCancel)),
        TextButton(onPressed: _submit, child: Text(widget.confirmLabel)),
      ],
    );
  }
}

/// «Удалить плейлист?» confirmation; true when confirmed.
Future<bool> confirmDeletePlaylist(BuildContext context, String name) async {
  final l10n = context.l10n;
  final ok = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text(l10n.playlistsDeleteTitle),
      content: Text(l10n.playlistsDeleteBody(name)),
      actions: [
        TextButton(onPressed: () => Navigator.of(ctx).pop(false), child: Text(l10n.commonCancel)),
        TextButton(
          onPressed: () => Navigator.of(ctx).pop(true),
          child: Text(l10n.commonDelete, style: TextStyle(color: ctx.tokens.danger)),
        ),
      ],
    ),
  );
  return ok ?? false;
}
