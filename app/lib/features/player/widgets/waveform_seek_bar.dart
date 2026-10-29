import 'dart:math';

import 'package:flutter/material.dart';
import 'package:oxwald_core/oxwald_core.dart';

import '../../../l10n/l10n.dart';
import '../../../ui/theme/app_theme.dart';
import '../player_format.dart';

/// 28h row of [barCount] rounded bars (played = `textPrimary`, rest 28 %
/// white) with elapsed / «−remaining» labels below (DESIGN #32).
///
/// Drag or tap to seek: the thumb follows the finger and [onSeek] fires once
/// on release. Bar heights are deterministic for [seed] (the track id).
class WaveformSeekBar extends StatefulWidget {
  const WaveformSeekBar({
    super.key,
    required this.seed,
    required this.positionMs,
    required this.durationMs,
    this.onSeek,
    this.barCount = defaultBarCount,
  });

  final int seed;
  final int positionMs;
  final int durationMs;
  final ValueChanged<int>? onSeek;
  final int barCount;

  static const int defaultBarCount = 40;
  static const double height = 28;
  static const double minBar = 6;
  static const double gap = 2;

  /// Accessibility seek step.
  static const int semanticStepMs = 10000;

  /// Bar heights in [minBar]..[height] for [seed]; same seed → same bars.
  static List<double> barHeights(int seed, [int count = defaultBarCount]) {
    final rnd = Random(seed);
    var prev = 0.5;
    return [
      for (var i = 0; i < count; i++)
        () {
          // Smooth random walk so the bars look like a waveform, not noise.
          prev = (prev * 0.45 + rnd.nextDouble() * 0.55).clamp(0.0, 1.0);
          return minBar + (height - minBar) * prev;
        }(),
    ];
  }

  @override
  State<WaveformSeekBar> createState() => _WaveformSeekBarState();
}

class _WaveformSeekBarState extends State<WaveformSeekBar> {
  /// Fraction under the finger while dragging.
  double? _drag;
  late List<double> _bars = WaveformSeekBar.barHeights(widget.seed, widget.barCount);

  @override
  void didUpdateWidget(WaveformSeekBar old) {
    super.didUpdateWidget(old);
    if (old.seed != widget.seed || old.barCount != widget.barCount) {
      _bars = WaveformSeekBar.barHeights(widget.seed, widget.barCount);
    }
  }

  bool get _enabled => widget.onSeek != null && widget.durationMs > 0;

  double get _fraction {
    if (_drag != null) return _drag!;
    if (widget.durationMs <= 0) return 0;
    return (widget.positionMs / widget.durationMs).clamp(0.0, 1.0);
  }

  double _fractionAt(Offset local, double width) => width <= 0 ? 0 : (local.dx / width).clamp(0.0, 1.0);

  void _commit(double fraction) {
    setState(() => _drag = null);
    widget.onSeek?.call((fraction * widget.durationMs).round());
  }

  void _seekBy(int deltaMs) {
    widget.onSeek?.call((widget.positionMs + deltaMs).clamp(0, widget.durationMs));
  }

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final l10n = context.l10n;
    final fraction = _fraction;
    final positionMs = (fraction * widget.durationMs).round();
    final remainingMs = max(0, widget.durationMs - positionMs);
    final timeStyle = AppTypography.small.copyWith(color: t.textPlayerSecondary);
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Semantics(
          slider: true,
          label: l10n.playerSeek,
          value: formatDuration(positionMs),
          increasedValue: formatDuration(min(widget.durationMs, positionMs + WaveformSeekBar.semanticStepMs)),
          decreasedValue: formatDuration(max(0, positionMs - WaveformSeekBar.semanticStepMs)),
          onIncrease: _enabled ? () => _seekBy(WaveformSeekBar.semanticStepMs) : null,
          onDecrease: _enabled ? () => _seekBy(-WaveformSeekBar.semanticStepMs) : null,
          child: LayoutBuilder(
            builder: (context, constraints) {
              final width = constraints.maxWidth;
              return GestureDetector(
                key: const ValueKey('waveformSeekBar'),
                behavior: HitTestBehavior.opaque,
                onHorizontalDragStart: _enabled
                    ? (d) => setState(() => _drag = _fractionAt(d.localPosition, width))
                    : null,
                onHorizontalDragUpdate: _enabled
                    ? (d) => setState(() => _drag = _fractionAt(d.localPosition, width))
                    : null,
                onHorizontalDragEnd: _enabled ? (_) => _commit(_drag ?? _fraction) : null,
                onHorizontalDragCancel: _enabled ? () => setState(() => _drag = null) : null,
                onTapUp: _enabled ? (d) => _commit(_fractionAt(d.localPosition, width)) : null,
                child: SizedBox(
                  height: WaveformSeekBar.height,
                  child: CustomPaint(
                    painter: WaveformPainter(
                      bars: _bars,
                      fraction: fraction,
                      played: t.textPrimary,
                      rest: t.textPrimary.withValues(alpha: 0.28),
                    ),
                  ),
                ),
              );
            },
          ),
        ),
        const SizedBox(height: AppSpacing.s6),
        ExcludeSemantics(
          child: Row(
            children: [
              Text(formatDuration(positionMs), style: timeStyle),
              const Spacer(),
              Text(l10n.remainingLabel(remainingMs), style: timeStyle),
            ],
          ),
        ),
      ],
    );
  }
}

/// Paints the waveform bars; bars left of [fraction] use [played].
class WaveformPainter extends CustomPainter {
  WaveformPainter({required this.bars, required this.fraction, required this.played, required this.rest});

  final List<double> bars;
  final double fraction;
  final Color played;
  final Color rest;

  /// Number of bars drawn as played.
  int get playedCount => (fraction * bars.length).round();

  @override
  void paint(Canvas canvas, Size size) {
    if (bars.isEmpty) return;
    const gap = WaveformSeekBar.gap;
    final w = (size.width - gap * (bars.length - 1)) / bars.length;
    if (w <= 0) return;
    final playedPaint = Paint()..color = played;
    final restPaint = Paint()..color = rest;
    final split = playedCount;
    for (var i = 0; i < bars.length; i++) {
      final h = min(bars[i], size.height);
      final rect = Rect.fromLTWH(i * (w + gap), (size.height - h) / 2, w, h);
      canvas.drawRRect(RRect.fromRectAndRadius(rect, const Radius.circular(AppRadii.r2)), i < split ? playedPaint : restPaint);
    }
  }

  @override
  bool shouldRepaint(WaveformPainter old) =>
      old.fraction != fraction || old.bars != bars || old.played != played || old.rest != rest;
}
