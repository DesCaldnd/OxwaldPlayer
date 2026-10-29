import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:oxwald_infra/oxwald_infra.dart';

import '../settings_harness.dart';

void main() {
  testWidgets('watch only', (tester) async {
    final s = memorySettings();
    final sub = s.watch(AppSettings.gapless).listen((_) {});
    await tester.pump();
    print('x1');
    await sub.cancel();
    print('x2');
    await tester.pump();
    print('x3');
    await tester.pumpWidget(const SizedBox());
    print('y');
  });
  testWidgets('raw dao watch', (tester) async {
    final s = memorySettings();
    final sub = s.db.settingsDao.watchString('k').listen((_) {});
    await tester.pump();
    await sub.cancel();
    print('r2');
    await tester.pump();
    print('r3');
  });
}
