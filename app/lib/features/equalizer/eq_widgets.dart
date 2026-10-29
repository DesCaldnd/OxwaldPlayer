import 'package:flutter/material.dart';

import '../../ui/theme/app_theme.dart';
import 'logic/eq_model.dart';

/// Vertical band slider (±12 dB, centre = 0): 4px track, accent fill from the zero line, 20px white knob.
///
/// Drag or tap sets the value (0.5 dB steps); TalkBack gets increase/decrease actions (1 dB).
class EqBandSlider extends StatelessWidget {
  const EqBandSlider({
    super.key,
    required this.value,
    required this.onChanged,
    required this.label,
    required this.valueLabel,
    required this.increasedLabel,
    required this.decreasedLabel,
    this.height = 240,
  });

  final double value;
  final ValueChanged<double> onChanged;

  /// Spoken band name («125 Гц»).
  final String label;

  /// Spoken value («+6 дБ»).
  final String valueLabel;

  /// Spoken value after / before a ±1 dB TalkBack step.
  final String increasedLabel;
  final String decreasedLabel;
  final double height;

  static const double knob = 20;
  static const double step = 0.5;

  double _fromDy(double dy) {
    final span = height - knob;
    final f = ((dy - knob / 2) / span).clamp(0.0, 1.0);
    final v = eqMaxDb - f * (eqMaxDb - eqMinDb);
    return (v / step).round() * step;
  }

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return Semantics(
      slider: true,
      label: label,
      value: valueLabel,
      increasedValue: increasedLabel,
      decreasedValue: decreasedLabel,
      onIncrease: value < eqMaxDb ? () => onChanged(clampDb(value + 1)) : null,
      onDecrease: value > eqMinDb ? () => onChanged(clampDb(value - 1)) : null,
      child: ExcludeSemantics(
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTapDown: (d) => onChanged(_fromDy(d.localPosition.dy)),
          onVerticalDragUpdate: (d) => onChanged(_fromDy(d.localPosition.dy)),
          child: SizedBox(
            height: height,
            child: CustomPaint(
              painter: _BandPainter(value, t.sliderTrack, t.accent, t.textPrimary, t.outline),
              size: Size.infinite,
            ),
          ),
        ),
      ),
    );
  }
}

class _BandPainter extends CustomPainter {
  _BandPainter(this.value, this.track, this.fill, this.knob, this.zero);

  final double value;
  final Color track;
  final Color fill;
  final Color knob;
  final Color zero;

  @override
  void paint(Canvas canvas, Size size) {
    const r = EqBandSlider.knob / 2;
    final cx = size.width / 2;
    final span = size.height - 2 * r;
    double yOf(double db) => r + (eqMaxDb - db) / (eqMaxDb - eqMinDb) * span;
    final trackRect = RRect.fromLTRBR(cx - 2, 0, cx + 2, size.height, const Radius.circular(2));
    canvas.drawRRect(trackRect, Paint()..color = track);
    final y0 = yOf(0);
    final y = yOf(value);
    canvas.drawRect(Rect.fromLTRB(cx - 2, y < y0 ? y : y0, cx + 2, y < y0 ? y0 : y), Paint()..color = fill);
    canvas.drawLine(
      Offset(0, y0),
      Offset(size.width, y0),
      Paint()
        ..color = zero
        ..strokeWidth = 1,
    );
    canvas.drawCircle(Offset(cx, y), r, Paint()..color = knob);
  }

  @override
  bool shouldRepaint(_BandPainter old) =>
      old.value != value || old.track != track || old.fill != fill || old.knob != knob || old.zero != zero;
}
