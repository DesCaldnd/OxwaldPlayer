import 'package:flutter_test/flutter_test.dart';

import '../settings_harness.dart';

void main() {
  testWidgets('A: watch+cancel inside runAsync', (tester) async {
    final s = memorySettings();
    await tester.runAsync(() async {
      final sub = s.db.settingsDao.watchString('k').listen((_) {});
      await Future<void>.delayed(const Duration(milliseconds: 10));
      await sub.cancel();
    });
    print('A1');
    await tester.pump();
    print('A2');
  });
  testWidgets('B: listen in fake zone, cancel without await', (tester) async {
    final s = memorySettings();
    final sub = s.db.settingsDao.watchString('k').listen((_) {});
    await tester.pump();
    sub.cancel();
    print('B1');
    await tester.pump();
    print('B2');
  });
}
