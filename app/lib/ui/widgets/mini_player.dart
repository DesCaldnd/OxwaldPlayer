import 'package:flutter/material.dart';

import '../../l10n/l10n.dart';
import '../theme/app_theme.dart';
import 'app_icon_button.dart';
import 'cover_art.dart';
import 'track_cover.dart';

/// Data shown by [MiniPlayer].
@immutable
class MiniPlayerViewModel {
  const MiniPlayerViewModel({
    required this.title,
    this.subtitle,
    this.isPlaying = false,
    this.progress = 0,
    this.coverSeed,
    this.coverColors,
    this.coverImage,
    this.coverRef,
    this.coverPath,
    this.nextTitle,
    this.hideNextTrack = false,
  });

  final String title;

  /// E.g. «Северный Свет · Новое для вас».
  final String? subtitle;
  final bool isPlaying;

  /// 0…1 playback position.
  final double progress;
  final String? coverSeed;
  final List<Color>? coverColors;
  final ImageProvider? coverImage;

  /// `Track.coverRef` / `Track.path`: real artwork through the shared cover cache (when [coverPath] is set).
  final String? coverRef;
  final String? coverPath;

  /// Title of the next track (announced on the Next button).
  final String? nextTitle;

  /// Hide next-track info (shuffled queue hidden mode).
  final bool hideNextTrack;

  MiniPlayerViewModel copyWith({bool? isPlaying, double? progress}) {
    return MiniPlayerViewModel(
      title: title,
      subtitle: subtitle,
      isPlaying: isPlaying ?? this.isPlaying,
      progress: progress ?? this.progress,
      coverSeed: coverSeed,
      coverColors: coverColors,
      coverImage: coverImage,
      coverRef: coverRef,
      coverPath: coverPath,
      nextTitle: nextTitle,
      hideNextTrack: hideNextTrack,
    );
  }

  @override
  bool operator ==(Object other) =>
      other is MiniPlayerViewModel &&
      other.title == title &&
      other.subtitle == subtitle &&
      other.isPlaying == isPlaying &&
      other.progress == progress &&
      other.coverSeed == coverSeed &&
      other.coverImage == coverImage &&
      other.coverRef == coverRef &&
      other.coverPath == coverPath &&
      other.nextTitle == nextTitle &&
      other.hideNextTrack == hideNextTrack;

  @override
  int get hashCode => Object.hash(
    title,
    subtitle,
    isPlaying,
    progress,
    coverSeed,
    coverImage,
    coverRef,
    coverPath,
    nextTitle,
    hideNextTrack,
  );
}

/// Mini player above the bottom nav: 64h, margin 0 8, r14 gradient, 48 art,
/// title 14/600 + subtitle 12, play/pause 44 and next 40×44, 2px progress.
/// Tap → [onTap]; swipe up → [onExpand].
class MiniPlayer extends StatefulWidget {
  const MiniPlayer({super.key, required this.viewModel, this.onTap, this.onPlayPause, this.onNext, this.onExpand});

  final MiniPlayerViewModel viewModel;
  final VoidCallback? onTap;
  final VoidCallback? onPlayPause;
  final VoidCallback? onNext;
  final VoidCallback? onExpand;

  /// Upward drag distance or fling velocity that counts as "expand".
  static const double expandDistance = 24;
  static const double expandVelocity = 300;

  @override
  State<MiniPlayer> createState() => _MiniPlayerState();
}

class _MiniPlayerState extends State<MiniPlayer> {
  double _drag = 0;

  void _onDragEnd(DragEndDetails details) {
    final velocity = details.primaryVelocity ?? 0;
    if (_drag <= -MiniPlayer.expandDistance || velocity <= -MiniPlayer.expandVelocity) {
      widget.onExpand?.call();
    }
    _drag = 0;
  }

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final l10n = context.l10n;
    final vm = widget.viewModel;
    final nextLabel = vm.hideNextTrack || vm.nextTitle == null
        ? l10n.commonNext
        : l10n.commonNextWithTitle(vm.nextTitle!);
    final progress = vm.progress.clamp(0.0, 1.0);

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: AppSpacing.s8),
      child: GestureDetector(
        onVerticalDragStart: (_) => _drag = 0,
        onVerticalDragUpdate: (d) => _drag += d.primaryDelta ?? 0,
        onVerticalDragEnd: _onDragEnd,
        child: ClipRRect(
          borderRadius: AppRadii.all(AppRadii.r14),
          child: DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: const Alignment(-1, -0.18),
                end: const Alignment(1, 0.18),
                colors: t.miniPlayerGradient,
              ),
            ),
            child: Stack(
              children: [
                Material(
                  type: MaterialType.transparency,
                  child: Semantics(
                    button: true,
                    hint: l10n.miniPlayerOpen,
                    child: InkWell(
                      onTap: widget.onTap,
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(minHeight: AppSizes.miniPlayerHeight),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: AppSpacing.s8, vertical: AppSpacing.s8),
                          child: Row(
                            children: [
                              if (vm.coverPath != null && vm.coverImage == null)
                                TrackCover(
                                  size: AppSizes.miniPlayerArt,
                                  radius: AppRadii.r10,
                                  seed: vm.coverSeed ?? vm.title,
                                  colors: vm.coverColors,
                                  coverRef: vm.coverRef,
                                  audioPath: vm.coverPath!,
                                )
                              else
                                CoverArt(
                                  size: AppSizes.miniPlayerArt,
                                  radius: AppRadii.r10,
                                  seed: vm.coverSeed ?? vm.title,
                                  colors: vm.coverColors,
                                  image: vm.coverImage,
                                ),
                              const SizedBox(width: AppSpacing.s12),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Text(
                                      vm.title,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: AppTypography.miniTitle.copyWith(color: t.textPrimary),
                                    ),
                                    if (vm.subtitle != null) ...[
                                      const SizedBox(height: AppSpacing.s2),
                                      Text(
                                        vm.subtitle!,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: AppTypography.small.copyWith(color: t.textOnGradient),
                                      ),
                                    ],
                                  ],
                                ),
                              ),
                              AppIconButton(
                                icon: vm.isPlaying ? Icons.pause_rounded : Icons.play_arrow_rounded,
                                semanticLabel: vm.isPlaying ? l10n.commonPause : l10n.commonPlay,
                                onPressed: widget.onPlayPause,
                              ),
                              AppIconButton(
                                icon: Icons.skip_next_rounded,
                                semanticLabel: nextLabel,
                                onPressed: widget.onNext,
                                iconSize: AppSizes.iconM,
                                width: 40,
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
                Positioned(
                  left: 0,
                  right: 0,
                  bottom: 0,
                  child: IgnorePointer(
                    child: Align(
                      alignment: AlignmentDirectional.centerStart,
                      child: FractionallySizedBox(
                        key: const ValueKey('miniPlayerProgress'),
                        widthFactor: progress,
                        child: SizedBox(height: 2, child: ColoredBox(color: t.textPrimary)),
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
