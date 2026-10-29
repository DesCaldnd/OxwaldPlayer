import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:oxwald_app/ui/widgets/widgets.dart';

import '../helpers.dart';

void main() {
  testWidgets('has TalkBack label, 44×44 target and calls back', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    var taps = 0;
    await pumpApp(
      tester,
      Center(
        child: AppIconButton(
          icon: Icons.search,
          semanticLabel: 'Поиск',
          onPressed: () => taps++,
        ),
      ),
    );
    expect(tester.getSize(find.byType(IconButton)), const Size(44, 44));
    expect(
      tester.getSemantics(find.byType(IconButton)),
      isSemantics(label: 'Поиск', isButton: true, hasTapAction: true),
    );
    await tester.tap(findIconButton('Поиск'));
    expect(taps, 1);
    handle.dispose();
  });

  testWidgets('disabled without callback', (tester) async {
    await pumpApp(
      tester,
      const Center(
        child: AppIconButton(icon: Icons.search, semanticLabel: 'x'),
      ),
    );
    expect(
      tester.widget<IconButton>(find.byType(IconButton)).onPressed,
      isNull,
    );
  });
}
