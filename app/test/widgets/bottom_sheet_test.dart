import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:oxwald_app/ui/theme/app_theme.dart';
import 'package:oxwald_app/ui/widgets/widgets.dart';

import '../helpers.dart';

void main() {
  testWidgets('AppBottomSheet has 24 radius, grabber and title', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    await pumpApp(
      tester,
      const Align(
        alignment: Alignment.bottomCenter,
        child: AppBottomSheet(title: 'Таймер сна', child: Text('body')),
      ),
    );
    expect(find.byType(SheetGrabber), findsOneWidget);
    expect(tester.getSize(find.byType(SheetGrabber)), const Size(40, 4));
    expect(find.text('body'), findsOneWidget);
    final material = tester.widget<Material>(
      find
          .descendant(
            of: find.byType(AppBottomSheet),
            matching: find.byType(Material),
          )
          .first,
    );
    expect(material.color, AppColors.sheet);
    expect(
      (material.shape! as RoundedRectangleBorder).borderRadius,
      AppRadii.sheet,
    );
    expect(
      tester.getSemantics(find.text('Таймер сна')),
      isSemantics(isHeader: true),
    );
    handle.dispose();
  });

  testWidgets('showAppBottomSheet opens with design scrim', (tester) async {
    await pumpApp(
      tester,
      Builder(
        builder: (context) => TextButton(
          onPressed: () => showAppBottomSheet<void>(
            context: context,
            builder: (_) => const AppBottomSheet(
              title: 'Скорость',
              titleCentered: true,
              child: Text('content'),
            ),
          ),
          child: const Text('open'),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    expect(find.text('content'), findsOneWidget);
    final barrier = tester
        .widgetList<ModalBarrier>(find.byType(ModalBarrier))
        .last;
    expect(barrier.color, AppColors.scrim);
    expect(
      tester.widget<Text>(find.text('Скорость')).textAlign,
      TextAlign.center,
    );
  });
}
