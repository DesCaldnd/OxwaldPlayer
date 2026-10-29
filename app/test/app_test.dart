import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:oxwald_app/main.dart' as app;
import 'package:oxwald_app/ui/theme/app_theme.dart';

void main() {
  testWidgets('main() boots into the music tab with dark theme', (
    tester,
  ) async {
    // Unsupported device locale falls back to Russian.
    tester.platformDispatcher.localesTestValue = const [Locale('de')];
    addTearDown(tester.platformDispatcher.clearLocalesTestValue);
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    app.main();
    await tester.pumpAndSettle();
    expect(find.text('Музыка'), findsNWidgets(2));
    final context = tester.element(find.text('Книги'));
    expect(Theme.of(context).brightness, Brightness.dark);
    expect(context.tokens.bg, AppColors.bg);
    final materialApp = tester.widget<MaterialApp>(find.byType(MaterialApp));
    expect(materialApp.themeMode, ThemeMode.dark);
    expect(materialApp.theme!.brightness, Brightness.light);
  });

  testWidgets('English device locale is honoured', (tester) async {
    tester.platformDispatcher.localesTestValue = const [Locale('en', 'US')];
    addTearDown(tester.platformDispatcher.clearLocalesTestValue);
    app.main();
    await tester.pumpAndSettle();
    expect(find.text('Music'), findsNWidgets(2));
  });
}
