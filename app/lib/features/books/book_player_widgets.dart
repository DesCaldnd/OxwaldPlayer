import 'package:flutter/foundation.dart';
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
    this.increasedValue = '',
    this.decreasedValue = '',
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

  /// [semanticValue] after [onIncrease] / [onDecrease].
  final String increasedValue;
  final String decreasedValue;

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

  double _at(Offset local) {
    final w = context.size?.width ?? 0;
    return w <= 0 ? 0 : (local.dx / w).clamp(0.0, 1.0);
  }

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return Semantics(
      slider: true,
      label: widget.semanticLabel,
      value: widget.semanticValue,
      increasedValue: widget.increasedValue,
      decreasedValue: widget.decreasedValue,
      onIncrease: widget.onIncrease,
      onDecrease: widget.onDecrease,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTapUp: (d) => widget.onSeek(_at(d.localPosition)),
        onHorizontalDragStart: (d) => setState(() => _drag = _at(d.localPosition)),
        onHorizontalDragUpdate: (d) => setState(() => _drag = _at(d.localPosition)),
        onHorizontalDragEnd: (_) {
          final v = _drag;
          setState(() => _drag = null);
          if (v != null) widget.onSeek(v);
        },
        child: SizedBox(
          height: 28,
          width: double.infinity,
          child: CustomPaint(
            painter: _SeekBarPainter(
              value: (_drag ?? widget.fraction).clamp(0.0, 1.0),
              ticks: widget.ticks,
              barHeight: widget.height,
              thumb: widget.thumb,
              fill: widget.fillColor ?? t.amber,
              track: widget.trackColor ?? t.track,
              tick: widget.tickColor,
            ),
          ),
        ),
      ),
    );
  }
}

class _SeekBarPainter extends CustomPainter {
  _SeekBarPainter({
    required this.value,
    required this.ticks,
    required this.barHeight,
    required this.thumb,
    required this.fill,
    required this.track,
    required this.tick,
  });

  final double value;
  final List<double> ticks;
  final double barHeight;
  final bool thumb;
  final Color fill;
  final Color track;
  final Color tick;

  @override
  void paint(Canvas canvas, Size size) {
    final top = (size.height - barHeight) / 2;
    final bar = RRect.fromRectAndRadius(Rect.fromLTWH(0, top, size.width, barHeight), Radius.circular(barHeight / 2));
    canvas
      ..save()
      ..clipRRect(bar)
      ..drawRect(bar.outerRect, Paint()..color = track)
      ..drawRect(Rect.fromLTWH(0, top, size.width * value, barHeight), Paint()..color = fill);
    final tickPaint = Paint()..color = tick;
    for (final f in ticks) {
      if (f > 0 && f < 1) canvas.drawRect(Rect.fromLTWH(size.width * f - 1, top, 2, barHeight), tickPaint);
    }
    canvas.restore();
    if (thumb) canvas.drawCircle(Offset(size.width * value, size.height / 2), 8, Paint()..color = fill);
  }

  @override
  bool shouldRepaint(_SeekBarPainter old) =>
      old.value != value ||
      old.barHeight != barHeight ||
      old.thumb != thumb ||
      old.fill != fill ||
      old.track != track ||
      old.tick != tick ||
      !listEquals(old.ticks, ticks);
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
