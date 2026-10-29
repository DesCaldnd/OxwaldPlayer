import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:oxwald_app/l10n/l10n.dart';
import 'package:oxwald_app/ui/theme/app_theme.dart';
import 'package:oxwald_app/ui/widgets/widgets.dart';

/// Pumps [child] inside a themed, localized MaterialApp at phone size.
Future<void> pumpApp(
  WidgetTester tester,
  Widget child, {
  Locale locale = const Locale('ru'),
  ThemeData? theme,
  double textScale = 1.0,
  Size size = const Size(390, 844),
  bool wrapInScaffold = true,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    MaterialApp(
      theme: theme ?? buildDarkTheme(),
      locale: locale,
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(textScale)),
        child: child!,
      ),
      home: wrapInScaffold ? Scaffold(body: child) : child,
    ),
  );
  await tester.pump();
}

/// Localizations for [locale] without a widget tree.
Future<AppLocalizations> loadL10n(String locale) => AppLocalizations.delegate.load(Locale(locale));

/// Finds an [AppIconButton] by its semantic label.
Finder findIconButton(String label) => find.byWidgetPredicate(
  (w) => w is AppIconButton && w.semanticLabel == label,
  description: 'AppIconButton "$label"',
);

/// Phone sizes the full-screen players must fit without scrolling.
const phoneSizes = [Size(360, 640), Size(390, 844), Size(412, 915)];

/// Asserts that nothing on screen can scroll (every [Scrollable] has no extent) and nothing overflowed.
void expectNothingScrolls(WidgetTester tester) {
  for (final element in find.byType(Scrollable).evaluate()) {
    final position = Scrollable.of(element).position;
    expect(position.maxScrollExtent, 0, reason: 'scrollable in ${element.widget} can scroll');
    expect(position.minScrollExtent, 0);
  }
  expect(tester.takeException(), isNull);
}
