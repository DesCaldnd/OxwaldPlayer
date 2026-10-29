import 'package:flutter/material.dart';

/// Body of a full-screen player: fits the screen without scrolling, and only scrolls when it cannot.
///
/// At normal text scale [builder] gets `fit == true` and a bounded height: lay it out with `Expanded` / `Flexible`
/// parts (e.g. a cover sized from its `LayoutBuilder`), so nothing moves. From [scrollTextScale] up the content may be
/// taller than the screen, so it is wrapped in a clamping scroll view and [builder] gets `fit == false`.
///
/// Swipe down closes the screen in both modes: a vertical drag when fitting, the top overscroll when scrolling.
class FitScreenBody extends StatefulWidget {
  const FitScreenBody({
    super.key,
    required this.padding,
    required this.onClose,
    required this.builder,
    this.closeDistance = 100,
  });

  final EdgeInsets padding;
  final VoidCallback onClose;
  final Widget Function(BuildContext context, bool fit) builder;

  /// Pull distance that closes the screen.
  final double closeDistance;

  /// Text scale (inclusive) above which the body is allowed to scroll.
  static const double scrollTextScale = 1.3;

  /// Fling velocity (px/s) that closes the screen regardless of distance.
  static const double closeVelocity = 700;

  @override
  State<FitScreenBody> createState() => _FitScreenBodyState();
}

class _FitScreenBodyState extends State<FitScreenBody> {
  double _pull = 0;

  bool _onScroll(ScrollNotification n) {
    if (n is ScrollStartNotification) _pull = 0;
    if (n is OverscrollNotification && n.overscroll < 0) {
      _pull -= n.overscroll;
      if (_pull >= widget.closeDistance) widget.onClose();
    }
    return false;
  }

  @override
  Widget build(BuildContext context) {
    final scrolling = MediaQuery.textScalerOf(context).scale(10) / 10 > FitScreenBody.scrollTextScale;
    if (!scrolling) {
      return GestureDetector(
        behavior: HitTestBehavior.translucent,
        onVerticalDragStart: (_) => _pull = 0,
        onVerticalDragUpdate: (d) => _pull = (_pull + d.delta.dy).clamp(0, double.infinity),
        onVerticalDragEnd: (d) {
          if (_pull >= widget.closeDistance || d.velocity.pixelsPerSecond.dy > FitScreenBody.closeVelocity) {
            widget.onClose();
          }
        },
        child: Padding(padding: widget.padding, child: widget.builder(context, true)),
      );
    }
    return NotificationListener<ScrollNotification>(
      onNotification: _onScroll,
      child: CustomScrollView(
        physics: const AlwaysScrollableScrollPhysics(parent: ClampingScrollPhysics()),
        slivers: [
          SliverFillRemaining(
            hasScrollBody: false,
            child: Padding(padding: widget.padding, child: widget.builder(context, false)),
          ),
        ],
      ),
    );
  }
}
