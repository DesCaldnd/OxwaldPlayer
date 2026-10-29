import 'package:flutter/material.dart';

import '../../l10n/l10n.dart';
import '../theme/app_theme.dart';
import 'app_checkbox.dart';
import 'app_icon_button.dart';
import 'cover_art.dart';
import 'track_cover.dart';

/// What a [TrackTile] shows on the right.
enum TrackTileTrailing {
  /// Overflow ⋮ button (36×44) → [TrackTile.onMenu].
  menu,

  /// Drag handle (40×44) for reorderable lists.
  dragHandle,

  /// Remove ✕ → [TrackTile.onRemove].
  remove,

  /// Nothing.
  none,
}

/// Track row: cover · title/subtitle · trailing action.
///
/// * [isPlaying] — current track: title in `accent` (or `accentLight` on the
///   [highlighted] now-playing card).
/// * [selectionMode] — leading multiselect checkbox reflecting [selected].
/// * [compact] — 56h instead of 60h.
class TrackTile extends StatelessWidget {
  const TrackTile({
    super.key,
    required this.title,
    this.subtitle,
    this.coverSeed,
    this.coverColors,
    this.coverImage,
    this.coverRef,
    this.audioPath,
    this.isPlaying = false,
    this.highlighted = false,
    this.selectionMode = false,
    this.selected = false,
    this.compact = false,
    this.trailing = TrackTileTrailing.menu,
    this.onTap,
    this.onLongPress,
    this.onMenu,
    this.onRemove,
    this.dragHandleWrapper,
    this.padding = const EdgeInsets.symmetric(horizontal: AppSpacing.gutter),
  });

  final String title;
  final String? subtitle;
  final String? coverSeed;
  final List<Color>? coverColors;
  final ImageProvider? coverImage;

  /// `Track.coverRef` and `Track.path`: when [audioPath] is set the real artwork is loaded through the shared cover
  /// cache (placeholder → fade-in); [coverImage] wins when given.
  final String? coverRef;
  final String? audioPath;

  /// This is the current track.
  final bool isPlaying;

  /// NowPlayingTile variant: `accentCard` background, r12.
  final bool highlighted;

  /// Show the multiselect checkbox.
  final bool selectionMode;

  /// Checked in multiselect.
  final bool selected;

  /// 56h row (folder lists, queue, sheets).
  final bool compact;

  /// Trailing action kind.
  final TrackTileTrailing trailing;

  final VoidCallback? onTap;
  final VoidCallback? onLongPress;

  /// Overflow button callback.
  final VoidCallback? onMenu;

  /// Remove button callback.
  final VoidCallback? onRemove;

  /// Wraps the drag handle (e.g. in a `ReorderableDragStartListener`).
  final Widget Function(Widget handle)? dragHandleWrapper;

  /// Horizontal padding.
  final EdgeInsetsGeometry padding;

  /// Test hook: called with [title] on every build (rebuild-count benchmarks).
  @visibleForTesting
  static void Function(String title)? debugBuildHook;

  @override
  Widget build(BuildContext context) {
    debugBuildHook?.call(title);
    final t = context.tokens;
    final l10n = context.l10n;
    final titleColor = isPlaying ? (highlighted ? t.accentLight : t.accent) : t.textPrimary;
    final titleStyle = (highlighted ? AppTypography.listTitleStrong : AppTypography.listTitle).copyWith(
      color: titleColor,
    );

    final row = Row(
      children: [
        if (selectionMode) ...[AppCheckbox(value: selected), const SizedBox(width: AppSpacing.rowGap)],
        if (audioPath != null && coverImage == null)
          TrackCover(coverRef: coverRef, audioPath: audioPath!, seed: coverSeed ?? title, colors: coverColors)
        else
          CoverArt(seed: coverSeed ?? title, colors: coverColors, image: coverImage),
        const SizedBox(width: AppSpacing.rowGap),
        Expanded(
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: AppSpacing.s6),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(title, maxLines: 1, overflow: TextOverflow.ellipsis, style: titleStyle),
                if (subtitle != null) ...[
                  const SizedBox(height: AppSpacing.s2),
                  Text(
                    subtitle!,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppTypography.meta.copyWith(color: t.textSecondary),
                  ),
                ],
              ],
            ),
          ),
        ),
        ..._trailing(context, l10n, t),
      ],
    );

    Widget content = ConstrainedBox(
      constraints: BoxConstraints(minHeight: compact ? AppSizes.trackRowCompact : AppSizes.trackRow),
      child: Padding(
        padding: highlighted ? const EdgeInsets.symmetric(horizontal: AppSpacing.s10) : padding,
        child: row,
      ),
    );

    if (highlighted) {
      content = Padding(
        padding: padding,
        child: DecoratedBox(
          decoration: BoxDecoration(color: t.accentCard, borderRadius: AppRadii.all(AppRadii.r12)),
          child: content,
        ),
      );
    }

    return Semantics(
      selected: isPlaying,
      checked: selectionMode ? selected : null,
      child: Material(
        type: MaterialType.transparency,
        child: InkWell(onTap: onTap, onLongPress: onLongPress, child: content),
      ),
    );
  }

  List<Widget> _trailing(BuildContext context, AppLocalizations l10n, OxwaldTokens t) {
    switch (trailing) {
      case TrackTileTrailing.menu:
        return [
          AppIconButton(
            icon: Icons.more_vert,
            semanticLabel: l10n.commonTrackActions,
            onPressed: onMenu,
            color: t.textSecondary,
            width: AppSizes.overflowButtonWidth,
          ),
        ];
      case TrackTileTrailing.dragHandle:
        final handle = Semantics(
          container: true,
          label: l10n.queueDrag,
          child: SizedBox(
            width: AppSizes.dragHandleWidth,
            height: AppSizes.hitTarget,
            child: Icon(Icons.drag_handle, size: AppSizes.iconM, color: t.textQuaternary),
          ),
        );
        return [dragHandleWrapper?.call(handle) ?? handle];
      case TrackTileTrailing.remove:
        return [
          AppIconButton(
            icon: Icons.close,
            semanticLabel: l10n.queueRemove,
            onPressed: onRemove,
            color: t.textTertiary,
            iconSize: AppSizes.iconS,
          ),
        ];
      case TrackTileTrailing.none:
        return const [];
    }
  }
}
