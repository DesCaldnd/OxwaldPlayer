import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../ui/theme/app_theme.dart';

/// Bar chart (BarChartCard 43): one bar per bucket, baseline-anchored with rounded tops.
///
/// The whole chart is one semantics node labelled [semanticsLabel]; tapping a bar selects it and
/// [onSelect] reports its index (the card shows the value above the bars).
class StatsBarChart extends StatelessWidget {
  const StatsBarChart({
    super.key,
    required this.values,
    required this.color,
    required this.semanticsLabel,
    this.recentCount = 0,
    this.gap = 3,
    this.height = 90,
    this.selected,
    this.onSelect,
  });

  final List<double> values;
  final Color color;

  /// The last [recentCount] bars are drawn at full opacity, earlier ones at 0.55 (daily chart).
  final int recentCount;
  final double gap;
  final double height;
  final String semanticsLabel;
  final int? selected;
  final ValueChanged<int>? onSelect;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return Semantics(
      label: semanticsLabel,
      image: true,
      container: true,
      excludeSemantics: true,
      child: LayoutBuilder(
        builder: (context, c) => GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTapDown: onSelect == null || values.isEmpty
              ? null
              : (d) => onSelect!((d.localPosition.dx / c.maxWidth * values.length).floor().clamp(0, values.length - 1)),
          child: CustomPaint(
            size: Size(c.maxWidth, height),
            painter: BarChartPainter(
              values: values,
              color: color,
              recentCount: recentCount,
              gap: gap,
              selected: selected,
              selectedColor: t.textPrimary,
              baselineColor: t.divider,
            ),
          ),
        ),
      ),
    );
  }
}

class BarChartPainter extends CustomPainter {
  BarChartPainter({
    required this.values,
    required this.color,
    required this.recentCount,
    required this.gap,
    required this.selectedColor,
    required this.baselineColor,
    this.selected,
  });

  final List<double> values;
  final Color color;
  final int recentCount;
  final double gap;
  final int? selected;
  final Color selectedColor;
  final Color baselineColor;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawRect(Rect.fromLTWH(0, size.height - 1, size.width, 1), Paint()..color = baselineColor);
    if (values.isEmpty) return;
    final maxV = values.fold<double>(0, math.max);
    if (maxV <= 0) return;
    final n = values.length;
    final g = n > 1 ? math.min(gap, size.width / n / 3) : 0.0;
    final w = (size.width - g * (n - 1)) / n;
    final r = Radius.circular(math.min(3, w / 2));
    for (var i = 0; i < n; i++) {
      final v = values[i];
      if (v <= 0) continue;
      final h = math.max(2.0, v / maxV * (size.height - 1));
      final rect = Rect.fromLTWH(i * (w + g), size.height - 1 - h, w, h);
      final past = recentCount > 0 && i < n - recentCount;
      final c = i == selected ? selectedColor : (past ? color.withValues(alpha: 0.55) : color);
      canvas.drawRRect(RRect.fromRectAndCorners(rect, topLeft: r, topRight: r), Paint()..color = c);
    }
  }

  @override
  bool shouldRepaint(BarChartPainter old) =>
      old.values != values ||
      old.color != color ||
      old.recentCount != recentCount ||
      old.gap != gap ||
      old.selected != selected ||
      old.selectedColor != selectedColor;
}

/// One dot of a mood map in chart space: [x] valence, [y] arousal, both −1..1; [weight] 0..1.
class MoodDot {
  const MoodDot(this.x, this.y, this.weight, this.color);

  final double x;
  final double y;
  final double weight;
  final Color color;
}

/// Mood map (MoodMapCard 44): valence × arousal quadrant, dot area ∝ listening time.
class MoodMapPainter extends CustomPainter {
  MoodMapPainter({required this.dots, required this.crossColor, required this.ringColor, this.minRadius = 3});

  final List<MoodDot> dots;
  final Color crossColor;

  /// Surface-coloured ring separating overlapping dots.
  final Color ringColor;
  final double minRadius;

  @override
  void paint(Canvas canvas, Size size) {
    final cross = Paint()..color = crossColor;
    canvas
      ..drawRect(Rect.fromLTWH(size.width / 2 - 0.5, 0, 1, size.height), cross)
      ..drawRect(Rect.fromLTWH(0, size.height / 2 - 0.5, size.width, 1), cross);
    final maxR = math.max(minRadius, math.min(size.width, size.height) / 9);
    final ring = Paint()..color = ringColor;
    // Small dots last so that they stay visible on top of large ones.
    final sorted = [...dots]..sort((a, b) => b.weight.compareTo(a.weight));
    for (final d in sorted) {
      final r = minRadius + (maxR - minRadius) * math.sqrt(d.weight.clamp(0.0, 1.0));
      final cx = (d.x.clamp(-1.0, 1.0) + 1) / 2 * size.width;
      final cy = (1 - d.y.clamp(-1.0, 1.0)) / 2 * size.height;
      final c = Offset(cx.clamp(r, math.max(r, size.width - r)), cy.clamp(r, math.max(r, size.height - r)));
      canvas
        ..drawCircle(c, r + 1.5, ring)
        ..drawCircle(c, r, Paint()..color = d.color);
    }
  }

  @override
  bool shouldRepaint(MoodMapPainter old) =>
      old.dots != dots || old.crossColor != crossColor || old.ringColor != ringColor || old.minRadius != minRadius;
}

/// Activity heatmap: 7 rows (Mon..Sun) × 24 columns (hours); one hue, intensity ∝ time.
class HeatmapPainter extends CustomPainter {
  HeatmapPainter({required this.cells, required this.color, required this.emptyColor, this.gap = 2});

  /// Row-major `[weekday * 24 + hour]`.
  final List<int> cells;
  final Color color;
  final Color emptyColor;
  final double gap;

  @override
  void paint(Canvas canvas, Size size) {
    final maxV = cells.fold<int>(0, math.max);
    final w = (size.width - gap * 23) / 24;
    final h = (size.height - gap * 6) / 7;
    final r = Radius.circular(math.min(2, math.min(w, h) / 2));
    for (var d = 0; d < 7; d++) {
      for (var hr = 0; hr < 24; hr++) {
        final v = cells[d * 24 + hr];
        final c = v <= 0 || maxV <= 0 ? emptyColor : Color.lerp(emptyColor, color, 0.2 + 0.8 * v / maxV)!;
        canvas.drawRRect(
          RRect.fromRectAndRadius(Rect.fromLTWH(hr * (w + gap), d * (h + gap), w, h), r),
          Paint()..color = c,
        );
      }
    }
  }

  @override
  bool shouldRepaint(HeatmapPainter old) =>
      old.cells != cells || old.color != color || old.emptyColor != emptyColor || old.gap != gap;
}

/// Thin horizontal share bar (ContextBreakdownCard 47 / library share).
class ShareBar extends StatelessWidget {
  const ShareBar({super.key, required this.ratio, required this.color, required this.trackColor, this.height = 6});

  final double ratio;
  final Color color;
  final Color trackColor;
  final double height;

  @override
  Widget build(BuildContext context) => ClipRRect(
    borderRadius: AppRadii.all(height / 2),
    child: SizedBox(
      height: height,
      child: Stack(
        fit: StackFit.expand,
        children: [
          ColoredBox(color: trackColor),
          FractionallySizedBox(
            alignment: Alignment.centerLeft,
            widthFactor: ratio.clamp(0.0, 1.0),
            child: ColoredBox(color: color),
          ),
        ],
      ),
    ),
  );
}
