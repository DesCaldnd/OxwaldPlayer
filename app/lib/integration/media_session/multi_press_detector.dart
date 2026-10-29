import 'dart:async';

/// What a sequence of headset button presses means (§5.1).
enum HeadsetAction { playPause, next, previous }

/// Counts headset-button presses within [window] of each other: 1 = play/pause, 2 = next, 3 = previous.
///
/// The action fires [window] after the last press, or immediately on the third press.
class MultiPressDetector {
  MultiPressDetector({required this.onAction, this.window = const Duration(milliseconds: 400)});

  final void Function(HeadsetAction action) onAction;
  final Duration window;

  int _count = 0;
  Timer? _timer;

  /// Presses registered in the current sequence.
  int get pendingPresses => _count;

  void press() {
    _count++;
    _timer?.cancel();
    if (_count >= 3) {
      _fire();
    } else {
      _timer = Timer(window, _fire);
    }
  }

  void _fire() {
    _timer?.cancel();
    _timer = null;
    final n = _count;
    _count = 0;
    onAction(switch (n) {
      1 => HeadsetAction.playPause,
      2 => HeadsetAction.next,
      _ => HeadsetAction.previous,
    });
  }

  void dispose() {
    _timer?.cancel();
    _timer = null;
    _count = 0;
  }
}
