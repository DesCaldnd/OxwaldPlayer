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

/// Simulates a system navigation bar / gesture inset of [bottom] px under the app (edge-to-edge).
void setSystemBottomInset(WidgetTester tester, [double bottom = 34]) {
  tester.view.padding = FakeViewPadding(bottom: bottom);
  tester.view.viewPadding = FakeViewPadding(bottom: bottom);
  addTearDown(tester.view.resetPadding);
  addTearDown(tester.view.resetViewPadding);
}

/// Lowest paint edge of any [Text] / [Icon] under [root]: the bottom of the last visible content row.
double lastContentBottom(Element root) {
  var bottom = 0.0;
  void visit(Element e) {
    final w = e.widget;
    if (w is Text || w is Icon) {
      final box = e.renderObject;
      if (box is RenderBox && box.attached && box.hasSize) {
        bottom = bottom < box.localToGlobal(Offset(0, box.size.height)).dy
            ? box.localToGlobal(Offset(0, box.size.height)).dy
            : bottom;
      }
    }
    e.visitChildren(visit);
  }

  root.visitChildren(visit);
  return bottom;
}

/// Scrolls the longest vertical scrollable (or [scrollable]) to its end and asserts that the last content row ends at
/// or above [limit] (default: the screen bottom minus [inset]).
Future<void> expectEndClearOf(WidgetTester tester, {Finder? scrollable, double inset = 34, double? limit}) async {
  final candidates = [
    for (final e in (scrollable ?? find.byType(Scrollable)).evaluate())
      if (e.widget is Scrollable && (e.widget as Scrollable).axis == Axis.vertical)
        (e as StatefulElement).state as ScrollableState,
  ].where((s) => s.position.maxScrollExtent > 0).toList();
  expect(candidates, isNotEmpty, reason: 'nothing to scroll: add more rows');
  candidates.sort((a, b) => b.position.viewportDimension.compareTo(a.position.viewportDimension));
  candidates.first.position.jumpTo(candidates.first.position.maxScrollExtent);
  await tester.pump();
  await tester.pump();
  final bound = limit ?? tester.view.physicalSize.height / tester.view.devicePixelRatio - inset;
  expect(
    lastContentBottom(candidates.first.context as Element),
    lessThanOrEqualTo(bound + 0.5),
    reason: 'last row is hidden under the bottom UI',
  );
}
