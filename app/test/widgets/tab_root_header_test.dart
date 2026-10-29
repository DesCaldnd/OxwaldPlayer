import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:oxwald_app/ui/theme/app_theme.dart';
import 'package:oxwald_app/ui/widgets/widgets.dart';

import '../helpers.dart';

void main() {
  testWidgets('title in Unbounded tab style, actions and subtitle', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    await pumpApp(
      tester,
      TabRootHeader(
        title: 'Обзор',
        subtitle: 'Что скачать',
        actions: [
          AppIconButton(
            icon: Icons.search,
            semanticLabel: 'Поиск',
            onPressed: () {},
          ),
          AppIconButton(
            icon: Icons.sort,
            semanticLabel: 'Сортировка',
            onPressed: () {},
          ),
        ],
      ),
    );
    final style = tester.widget<Text>(find.text('Обзор')).style!;
    expect(style.fontFamily, AppTypography.unbounded);
    expect(style.fontSize, 26);
    expect(find.text('Что скачать'), findsOneWidget);
    expect(find.byType(AppIconButton), findsNWidgets(2));
    expect(
      tester.getSemantics(find.text('Обзор')),
      isSemantics(isHeader: true),
    );
    expect(tester.getTopLeft(find.text('Обзор')).dy, greaterThanOrEqualTo(52));
    handle.dispose();
  });
}
