import 'package:fake_async/fake_async.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:oxwald_app/integration/media_session/multi_press_detector.dart';

void main() {
  late List<HeadsetAction> actions;
  late MultiPressDetector d;

  setUp(() {
    actions = [];
    d = MultiPressDetector(onAction: actions.add);
  });

  test('single press = play/pause after the window', () {
    fakeAsync((fa) {
      d.press();
      fa.elapse(const Duration(milliseconds: 399));
      expect(actions, isEmpty);
      expect(d.pendingPresses, 1);
      fa.elapse(const Duration(milliseconds: 1));
      expect(actions, [HeadsetAction.playPause]);
      expect(d.pendingPresses, 0);
    });
  });

  test('double press = next', () {
    fakeAsync((fa) {
      d.press();
      fa.elapse(const Duration(milliseconds: 300));
      d.press();
      fa.elapse(const Duration(milliseconds: 300));
      expect(actions, isEmpty);
      fa.elapse(const Duration(milliseconds: 100));
      expect(actions, [HeadsetAction.next]);
    });
  });

  test('triple press = previous, immediately', () {
    fakeAsync((fa) {
      d
        ..press()
        ..press();
      fa.elapse(const Duration(milliseconds: 200));
      d.press();
      expect(actions, [HeadsetAction.previous]);
      fa.elapse(const Duration(seconds: 1));
      expect(actions, [HeadsetAction.previous]);
    });
  });

  test('presses further apart than the window are separate', () {
    fakeAsync((fa) {
      d.press();
      fa.elapse(const Duration(milliseconds: 500));
      d.press();
      fa.elapse(const Duration(milliseconds: 500));
      expect(actions, [HeadsetAction.playPause, HeadsetAction.playPause]);
    });
  });

  test('custom window and dispose', () {
    fakeAsync((fa) {
      final custom = MultiPressDetector(onAction: actions.add, window: const Duration(milliseconds: 100));
      custom.press();
      fa.elapse(const Duration(milliseconds: 100));
      expect(actions, [HeadsetAction.playPause]);
      custom.press();
      custom.dispose();
      fa.elapse(const Duration(seconds: 1));
      expect(actions, [HeadsetAction.playPause]);
      expect(custom.pendingPresses, 0);
    });
  });
}
