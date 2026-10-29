import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:oxwald_app/ui/theme/app_theme.dart';
import 'package:oxwald_app/ui/widgets/widgets.dart';

import '../helpers.dart';

const _items = [
  AppNavItem(
    icon: Icons.music_note_outlined,
    activeIcon: Icons.music_note,
    label: 'Музыка',
  ),
  AppNavItem(icon: Icons.menu_book_outlined, label: 'Книги'),
  AppNavItem(icon: Icons.queue_music, label: 'Плейлисты'),
  AppNavItem(icon: Icons.explore_outlined, label: 'Обзор'),
  AppNavItem(icon: Icons.bar_chart, label: 'Я'),
];

Widget _nav({
  int index = 0,
  ValueChanged<int>? onSelected,
  bool border = true,
}) => Align(
  alignment: Alignment.bottomCenter,
  child: AppBottomNav(
    items: _items,
    currentIndex: index,
    onSelected: onSelected ?? (_) {},
    showTopBorder: border,
    semanticLabel: 'Разделы',
  ),
);

void main() {
  testWidgets('renders 5 items at 72px with active styling', (tester) async {
    await pumpApp(tester, _nav());
    expect(
      tester.getSize(find.byType(AppBottomNav)).height,
      AppSizes.bottomNavHeight,
    );
    for (final i in _items) {
      expect(find.text(i.label), findsOneWidget);
    }
    expect(find.byIcon(Icons.music_note), findsOneWidget); // active icon
    expect(find.byIcon(Icons.music_note_outlined), findsNothing);
    final active = tester.widget<Text>(find.text('Музыка')).style!;
    final inactive = tester.widget<Text>(find.text('Книги')).style!;
    expect(active.color, AppColors.textPrimary);
    expect(active.fontWeight, FontWeight.w600);
    expect(inactive.color, AppColors.textTertiary);
  });

  testWidgets('tap reports index; semantics selected', (tester) async {
    final handle = tester.ensureSemantics();
    int? selected;
    await pumpApp(tester, _nav(index: 3, onSelected: (i) => selected = i));
    await tester.tap(find.text('Плейлисты'));
    expect(selected, 2);
    expect(
      tester.getSemantics(find.bySemanticsLabel('Обзор')),
      isSemantics(isSelected: true, isButton: true, hasTapAction: true),
    );
    expect(
      tester.getSemantics(find.bySemanticsLabel('Я')),
      isSemantics(isSelected: false),
    );
    handle.dispose();
  });

  testWidgets('top border can be hidden', (tester) async {
    BoxDecoration deco() =>
        tester
                .widget<DecoratedBox>(
                  find
                      .descendant(
                        of: find.byType(AppBottomNav),
                        matching: find.byType(DecoratedBox),
                      )
                      .first,
                )
                .decoration
            as BoxDecoration;
    await pumpApp(tester, _nav());
    expect(deco().border, isNotNull);
    await pumpApp(tester, _nav(border: false));
    expect(deco().border, isNull);
  });
}
