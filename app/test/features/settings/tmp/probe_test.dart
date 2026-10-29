import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:oxwald_infra/oxwald_infra.dart';

import '../settings_harness.dart';

void main() {
  testWidgets('probe', (tester) async {
    final s = memorySettings();
    print('a');
    await s.set(AppSettings.gapless, false);
    print('b');
    print(await s.get(AppSettings.gapless));
    final values = <bool>[];
    final sub = s.watch(AppSettings.gapless).listen(values.add);
    await tester.pump();
    print('c $values');
    await s.set(AppSettings.gapless, true);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 10));
    print('d $values');
    await sub.cancel();
    await tester.pumpWidget(const SizedBox());
    await s.db.close();
    await tester.pump(const Duration(seconds: 1));
    print('e');
  });
}
