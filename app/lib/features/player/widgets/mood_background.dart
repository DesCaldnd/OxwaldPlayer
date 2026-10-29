import 'dart:ui' as ui;

import 'package:flutter/foundation.dart' show ValueListenable;
import 'package:flutter/material.dart';

import '../../../ui/theme/app_theme.dart';
import '../background/mood_painter.dart';
import '../background/mood_palette.dart';
import '../background/mood_shader.dart';

export '../background/mood_palette.dart' show MoodPalette;

/// Player background (DESIGN §10.4): `bgPlayer` + five slowly drifting colour blobs + the darkening overlay.
///
/// Rendered by `shaders/mood.frag` when fragment programs are available, otherwise by an equivalent
/// radial-gradient painter. A new [palette] cross-fades in 1.5 s. Static (no ticker) when [animate] is false,
/// when the platform asks to reduce motion, or when [intensity] is 0.
class MoodBackground extends StatefulWidget {
  const MoodBackground({
    super.key,
    required this.palette,
    this.intensity = 1,
    this.animate = true,
    this.loudness,
    this.shaderLoader,
    this.child,
  });

  final MoodPalette palette;

  /// 0..1 blob strength.
  final double intensity;

  /// False = static gradient (battery saving).
  final bool animate;

  /// v1.1 hook («реагировать на громкость»): 0..1 level that swells the blobs. Nothing feeds it yet.
  final ValueListenable<double>? loudness;

  /// Override for tests; defaults to [MoodShader.load]. A null result selects the gradient painter.
  final Future<ui.FragmentProgram?> Function()? shaderLoader;

  final Widget? child;

  /// Colour transition on track change.
  static const Duration transition = Duration(milliseconds: 1500);

  @override
  State<MoodBackground> createState() => _MoodBackgroundState();
}

class _MoodBackgroundState extends State<MoodBackground> with SingleTickerProviderStateMixin {
  late final MoodFrame _frame = MoodFrame(widget.palette);
  late final _ticker = createTicker(_onTick);
  ui.FragmentShader? _shader;
  bool _reduceMotion = false;

  MoodPalette _from = MoodPalette.defaultAmbient;
  MoodPalette _to = MoodPalette.defaultAmbient;
  Duration _last = Duration.zero;
  Duration? _transitionStart;

  bool get _animating => widget.animate && !_reduceMotion && widget.intensity > 0;

  @override
  void initState() {
    super.initState();
    _to = widget.palette;
    _loadShader();
  }

  Future<void> _loadShader() async {
    final program = await (widget.shaderLoader ?? MoodShader.load)();
    if (!mounted || program == null) return;
    setState(() => _shader = program.fragmentShader());
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _reduceMotion = MediaQuery.maybeDisableAnimationsOf(context) ?? false;
    _syncTicker();
  }

  @override
  void didUpdateWidget(MoodBackground old) {
    super.didUpdateWidget(old);
    if (old.palette != widget.palette) {
      if (_animating) {
        _from = _frame.palette;
        _to = widget.palette;
        _transitionStart = null; // set on the next tick
      } else {
        _to = widget.palette;
        _frame.update(palette: widget.palette);
      }
    }
    _syncTicker();
  }

  void _syncTicker() {
    if (_animating) {
      if (!_ticker.isActive) {
        _last = Duration.zero;
        _ticker.start();
      }
    } else if (_ticker.isActive) {
      _ticker.stop();
      _transitionStart = null;
      _frame.update(palette: widget.palette);
    }
  }

  void _onTick(Duration elapsed) {
    final dt = (elapsed - _last).inMicroseconds / Duration.microsecondsPerSecond;
    _last = elapsed;
    final cur = _frame.palette;
    final phase = _frame.phase + dt * 2 * 3.141592653589793 / cur.periodSeconds;
    MoodPalette? next;
    if (cur != _to) {
      final start = _transitionStart ??= elapsed;
      final t = ((elapsed - start).inMicroseconds / MoodBackground.transition.inMicroseconds).clamp(0.0, 1.0);
      next = t >= 1 ? _to : MoodPalette.blend(_from, _to, Curves.easeInOut.transform(t));
    }
    _frame.update(palette: next, phase: phase);
  }

  @override
  void dispose() {
    _ticker.dispose();
    _frame.dispose();
    _shader?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return DecoratedBox(
      decoration: BoxDecoration(color: t.bgPlayer),
      child: Stack(
        fit: StackFit.expand,
        children: [
          RepaintBoundary(
            child: CustomPaint(
              key: const ValueKey('moodCanvas'),
              painter: MoodPainter(
                frame: _frame,
                intensity: widget.intensity.clamp(0.0, 1.0),
                loudness: widget.loudness,
                shader: _shader,
              ),
            ),
          ),
          DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [t.bgPlayer.withValues(alpha: 0.15), t.bgPlayer.withValues(alpha: 0.55)],
              ),
            ),
          ),
          ?widget.child,
        ],
      ),
    );
  }
}
