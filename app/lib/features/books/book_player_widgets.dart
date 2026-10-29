import 'package:flutter/material.dart';

import '../../l10n/l10n.dart';
import '../../ui/theme/app_theme.dart';
import '../../ui/widgets/app_icon_button.dart';

/// Horizontal seek bar: tap or drag to seek (committed on release), optional chapter [ticks]
/// and thumb. Exposed to TalkBack as a slider with [onIncrease]/[onDecrease].
class BookSeekBar extends StatefulWidget {
  const BookSeekBar({
    super.key,
    required this.fraction,
    required this.onSeek,
    required this.semanticLabel,
    required this.semanticValue,
    this.onIncrease,
    this.onDecrease,
    this.ticks = const [],
    this.height = 8,
    this.thumb = false,
    this.fillColor,
    this.trackColor,
    this.tickColor = const Color(0x80000000),
  });

  /// 0..1.
  final double fraction;

  /// Called with the chosen fraction (0..1).
  final ValueChanged<double> onSeek;
  final String semanticLabel;
  final String semanticValue;
  final VoidCallback? onIncrease;
  final VoidCallback? onDecrease;

  /// Chapter boundaries as fractions (0..1).
  final List<double> ticks;
  final double height;
  final bool thumb;
  final Color? fillColor;
  final Color? trackColor;
  final Color tickColor;

  @override
  State<BookSeekBar> createState() => _BookSeekBarState();
}

class _BookSeekBarState extends State<BookSeekBar> {
  double? _drag;

  double _at(Offset local, double width) => width <= 0 ? 0 : (local.dx / width).clamp(0.0, 1.0);

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final fill = widget.fillColor ?? t.amber;
    final value = (_drag ?? widget.fraction).clamp(0.0, 1.0);
    return Semantics(
      slider: true,
      label: widget.semanticLabel,
      value: widget.semanticValue,
      onIncrease: widget.onIncrease,
      onDecrease: widget.onDecrease,
      child: LayoutBuilder(
        builder: (context, c) {
          final w = c.maxWidth;
          return GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTapUp: (d) => widget.onSeek(_at(d.localPosition, w)),
            onHorizontalDragStart: (d) => setState(() => _drag = _at(d.localPosition, w)),
            onHorizontalDragUpdate: (d) => setState(() => _drag = _at(d.localPosition, w)),
            onHorizontalDragEnd: (_) {
              final v = _drag;
              setState(() => _drag = null);
              if (v != null) widget.onSeek(v);
            },
            child: SizedBox(
              height: 28,
              child: Stack(
                alignment: Alignment.centerLeft,
                clipBehavior: Clip.none,
                children: [
                  ClipRRect(
                    borderRadius: AppRadii.all(widget.height / 2),
                    child: SizedBox(
                      height: widget.height,
                      width: w,
                      child: Stack(
                        children: [
                          Positioned.fill(child: ColoredBox(color: widget.trackColor ?? t.track)),
                          Positioned(
                            left: 0,
                            top: 0,
                            bottom: 0,
                            width: w * value,
                            child: ColoredBox(color: fill),
                          ),
                          for (final tick in widget.ticks)
                            if (tick > 0 && tick < 1)
                              Positioned(
                                left: w * tick - 1,
                                top: 0,
                                bottom: 0,
                                width: 2,
                                child: ColoredBox(color: widget.tickColor),
                              ),
                        ],
                      ),
                    ),
                  ),
                  if (widget.thumb)
                    Positioned(
                      left: (w * value - 8).clamp(-8, w - 8),
                      child: Container(
                        width: 16,
                        height: 16,
                        decoration: BoxDecoration(color: fill, shape: BoxShape.circle),
                      ),
                    ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}

/// Book transport row (DESIGN #35): prev chapter 44 · −15 56 · play 76 amber · +30 56 · next chapter 44.
class BookTransportControls extends StatelessWidget {
  const BookTransportControls({
    super.key,
    required this.playing,
    required this.skipBackSec,
    required this.skipForwardSec,
    this.onPlayPause,
    this.onSkipBack,
    this.onSkipForward,
    this.onPreviousChapter,
    this.onNextChapter,
  });

  final bool playing;
  final int skipBackSec;
  final int skipForwardSec;
  final VoidCallback? onPlayPause;
  final VoidCallback? onSkipBack;
  final VoidCallback? onSkipForward;
  final VoidCallback? onPreviousChapter;
  final VoidCallback? onNextChapter;

  static const double playSize = 76;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final l10n = context.l10n;
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        AppIconButton(
          icon: Icons.skip_previous_rounded,
          semanticLabel: l10n.bookPlayerPrevChapter,
          onPressed: onPreviousChapter,
        ),
        _SkipButton(
          key: const ValueKey('bookSkipBack'),
          icon: Icons.replay_rounded,
          seconds: skipBackSec,
          semanticLabel: l10n.bookPlayerBack(skipBackSec),
          onPressed: onSkipBack,
        ),
        SizedBox.square(
          dimension: playSize,
          child: Material(
            color: t.amber,
            shape: const CircleBorder(),
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              key: const ValueKey('bookPlayPause'),
              onTap: onPlayPause,
              child: Icon(
                playing ? Icons.pause_rounded : Icons.play_arrow_rounded,
                size: 34,
                color: t.bgBook,
                semanticLabel: playing ? l10n.commonPause : l10n.bookPlayerPlay,
              ),
            ),
          ),
        ),
        _SkipButton(
          key: const ValueKey('bookSkipForward'),
          icon: Icons.replay_rounded,
          mirror: true,
          seconds: skipForwardSec,
          semanticLabel: l10n.bookPlayerForward(skipForwardSec),
          onPressed: onSkipForward,
        ),
        AppIconButton(
          icon: Icons.skip_next_rounded,
          semanticLabel: l10n.bookPlayerNextChapter,
          onPressed: onNextChapter,
        ),
      ],
    );
  }
}

class _SkipButton extends StatelessWidget {
  const _SkipButton({
    super.key,
    required this.icon,
    required this.seconds,
    required this.semanticLabel,
    this.mirror = false,
    this.onPressed,
  });

  final IconData icon;
  final bool mirror;
  final int seconds;
  final String semanticLabel;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final color = onPressed == null ? t.textTertiary : t.textPrimary;
    return Semantics(
      button: true,
      enabled: onPressed != null,
      label: semanticLabel,
      excludeSemantics: true,
      child: InkResponse(
        onTap: onPressed,
        radius: 32,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minWidth: 56, maxWidth: 56, minHeight: 56),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Transform.flip(
                flipX: mirror,
                child: Icon(icon, size: 28, color: color),
              ),
              FittedBox(
                child: Text(
                  '$seconds',
                  style: AppTypography.dockLabel.copyWith(color: color, fontWeight: FontWeight.w700),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
