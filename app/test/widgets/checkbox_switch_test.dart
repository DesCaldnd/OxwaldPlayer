import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:oxwald_app/ui/theme/app_theme.dart';
import 'package:oxwald_app/ui/widgets/widgets.dart';

import '../helpers.dart';

void main() {
  group('AppCheckbox', () {
    testWidgets('toggles and exposes checked state', (tester) async {
      final handle = tester.ensureSemantics();
      bool? value;
      await pumpApp(
        tester,
        AppCheckbox(
          value: true,
          onChanged: (v) => value = v,
          semanticLabel: 'x',
        ),
      );
      expect(find.byIcon(Icons.check_rounded), findsOneWidget);
      expect(
        tester.getSemantics(find.byType(AppCheckbox)),
        isSemantics(label: 'x', isChecked: true, hasTapAction: true),
      );
      await tester.tap(find.byType(AppCheckbox));
      expect(value, isFalse);
      handle.dispose();
    });

    testWidgets('unchecked small display-only variant', (tester) async {
      await pumpApp(tester, const AppCheckbox(value: false, small: true));
      expect(find.byIcon(Icons.check_rounded), findsNothing);
      expect(
        tester.getSize(find.byType(AnimatedContainer)),
        const Size(22, 22),
      );
    });
  });

  group('AppSwitch', () {
    testWidgets('toggles; colours follow state', (tester) async {
      final handle = tester.ensureSemantics();
      bool? value;
      await pumpApp(
        tester,
        AppSwitch(
          value: true,
          onChanged: (v) => value = v,
          semanticLabel: 'Gapless',
        ),
      );
      final track = tester.widget<AnimatedContainer>(
        find.byType(AnimatedContainer).first,
      );
      expect((track.decoration! as BoxDecoration).color, AppColors.accent);
      expect(
        tester.getSemantics(find.byType(AppSwitch)),
        isSemantics(label: 'Gapless', isToggled: true, hasToggledState: true),
      );
      await tester.tap(find.byType(AppSwitch));
      expect(value, isFalse);
      handle.dispose();
    });

    testWidgets('off and custom active colour', (tester) async {
      await pumpApp(
        tester,
        const Column(
          children: [
            AppSwitch(value: false),
            AppSwitch(value: true, activeColor: AppColors.teal),
          ],
        ),
      );
      final tracks = tester
          .widgetList<AnimatedContainer>(find.byType(AnimatedContainer))
          .map((c) => (c.decoration! as BoxDecoration).color)
          .toList();
      expect(tracks, [AppColors.grabber, AppColors.teal]);
    });
  });
}
