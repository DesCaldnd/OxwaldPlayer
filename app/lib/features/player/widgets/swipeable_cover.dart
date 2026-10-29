import 'package:flutter/material.dart';

import '../../../ui/theme/app_theme.dart';
import '../../../domain/cover_image_cache.dart';
import '../../../ui/widgets/cover_art.dart';
import '../../../ui/widgets/track_cover.dart';

/// Player artwork (r22, deep shadow). Follows a horizontal drag; past
/// [swipeDistance] or [swipeVelocity] a left swipe calls [onNext] and a right
/// swipe [onPrevious]. A track change slides the new cover in from the swipe
/// side.
class SwipeableCover extends StatefulWidget {
  const SwipeableCover({
    super.key,
    required this.trackKey,
    required this.size,
    this.seed,
    this.image,
    this.coverRef,
    this.audioPath,
    this.onNext,
    this.onPrevious,
  });

  /// Identity of the shown track: a change animates the cover.
  final Object trackKey;
  final double size;
  final String? seed;
  final ImageProvider? image;

  /// `Track.coverRef` / `Track.path`: the artwork is loaded through the shared cover cache when [audioPath] is set.
  final String? coverRef;
  final String? audioPath;
  final VoidCallback? onNext;
  final VoidCallback? onPrevious;

  static const double swipeDistance = 80;
  static const double swipeVelocity = 600;

  @override
  State<SwipeableCover> createState() => _SwipeableCoverState();
}

class _SwipeableCoverState extends State<SwipeableCover> with SingleTickerProviderStateMixin {
  late final AnimationController _settle = AnimationController(vsync: this, duration: const Duration(milliseconds: 180))
    ..addListener(() => setState(() => _dx = _settleFrom * (1 - _settle.value)));
  double _dx = 0;
  double _settleFrom = 0;

  /// +1 = next (new cover enters from the right), −1 = previous.
  int _direction = 1;

  @override
  void dispose() {
    _settle.dispose();
    super.dispose();
  }

  void _onEnd(DragEndDetails d) {
    final v = d.primaryVelocity ?? 0;
    if ((_dx <= -SwipeableCover.swipeDistance || v <= -SwipeableCover.swipeVelocity) && widget.onNext != null) {
      _direction = 1;
      widget.onNext!();
    } else if ((_dx >= SwipeableCover.swipeDistance || v >= SwipeableCover.swipeVelocity) &&
        widget.onPrevious != null) {
      _direction = -1;
      widget.onPrevious!();
    }
    _settleFrom = _dx;
    _settle.forward(from: 0);
  }

  @override
  Widget build(BuildContext context) {
    final cover = DecoratedBox(
      key: ValueKey(widget.trackKey),
      decoration: BoxDecoration(
        borderRadius: AppRadii.all(AppRadii.r22),
        boxShadow: const [BoxShadow(color: Color(0x73000000), blurRadius: 60, offset: Offset(0, 30))],
      ),
      child: widget.audioPath != null && widget.image == null
          ? TrackCover(
              size: widget.size,
              radius: AppRadii.r22,
              seed: widget.seed,
              coverRef: widget.coverRef,
              audioPath: widget.audioPath!,
              resolution: CoverSize.full,
            )
          : CoverArt(size: widget.size, radius: AppRadii.r22, seed: widget.seed, image: widget.image),
    );
    return GestureDetector(
      key: const ValueKey('playerCover'),
      onHorizontalDragStart: (_) => _settle.stop(),
      onHorizontalDragUpdate: (d) => setState(() => _dx += d.primaryDelta ?? 0),
      onHorizontalDragEnd: _onEnd,
      child: Transform.translate(
        offset: Offset(_dx, 0),
        child: SizedBox.square(
          dimension: widget.size,
          child: AnimatedSwitcher(
            duration: const Duration(milliseconds: 260),
            switchInCurve: Curves.easeOutCubic,
            switchOutCurve: Curves.easeInCubic,
            transitionBuilder: (child, animation) {
              final incoming = child.key == ValueKey(widget.trackKey);
              final dir = _direction.toDouble();
              final begin = Offset(incoming ? dir : -dir, 0);
              return FadeTransition(
                opacity: animation,
                child: SlideTransition(
                  position: Tween(begin: begin * 0.35, end: Offset.zero).animate(animation),
                  child: child,
                ),
              );
            },
            child: cover,
          ),
        ),
      ),
    );
  }
}
