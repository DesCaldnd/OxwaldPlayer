import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:oxwald_app/ui/theme/app_theme.dart';
import 'package:oxwald_app/ui/widgets/widgets.dart';

import '../helpers.dart';

void main() {
  testWidgets('renders title, subtitle, cover and menu', (tester) async {
    var taps = 0, menus = 0, longPresses = 0;
    await pumpApp(
      tester,
      TrackTile(
        title: 'Вечерний трамвай',
        subtitle: 'Кольцевая · 3:41',
        onTap: () => taps++,
        onLongPress: () => longPresses++,
        onMenu: () => menus++,
      ),
    );
    expect(find.text('Вечерний трамвай'), findsOneWidget);
    expect(find.text('Кольцевая · 3:41'), findsOneWidget);
    expect(find.byType(CoverArt), findsOneWidget);
    expect(findIconButton('Действия с треком'), findsOneWidget);
    await tester.tap(find.text('Вечерний трамвай'));
    await tester.longPress(find.text('Вечерний трамвай'));
    await tester.tap(findIconButton('Действия с треком'));
    expect((taps, longPresses, menus), (1, 1, 1));
    expect(tester.getSize(find.byType(TrackTile)).height, AppSizes.trackRow);
  });

  testWidgets('playing state colours title with accent', (tester) async {
    final handle = tester.ensureSemantics();
    await pumpApp(tester, const TrackTile(title: 'Высота', isPlaying: true));
    expect(
      tester.widget<Text>(find.text('Высота')).style!.color,
      AppColors.accent,
    );
    expect(
      tester.getSemantics(find.byType(TrackTile)),
      isSemantics(isSelected: true),
    );
    handle.dispose();
  });

  testWidgets('highlighted now-playing variant', (tester) async {
    await pumpApp(
      tester,
      const TrackTile(title: 'Высота', isPlaying: true, highlighted: true),
    );
    expect(
      tester.widget<Text>(find.text('Высота')).style!.color,
      AppColors.accentLight,
    );
    final box = tester.widget<DecoratedBox>(
      find
          .descendant(
            of: find.byType(TrackTile),
            matching: find.byType(DecoratedBox),
          )
          .first,
    );
    expect((box.decoration as BoxDecoration).color, AppColors.accentCard);
  });

  testWidgets('multiselect shows checkbox and checked semantics', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    await pumpApp(
      tester,
      const Column(
        children: [
          TrackTile(title: 'A', selectionMode: true, selected: true),
          TrackTile(title: 'B', selectionMode: true),
        ],
      ),
    );
    final boxes = tester.widgetList<AppCheckbox>(find.byType(AppCheckbox));
    expect(boxes.map((b) => b.value), [true, false]);
    expect(
      tester.getSemantics(find.byType(TrackTile).first),
      isSemantics(isChecked: true, hasCheckedState: true),
    );
    handle.dispose();
  });

  testWidgets('compact, drag handle and remove trailing', (tester) async {
    final handle = tester.ensureSemantics();
    var removed = false;
    Widget? wrapped;
    await pumpApp(
      tester,
      Column(
        children: [
          TrackTile(
            title: 'A',
            compact: true,
            trailing: TrackTileTrailing.dragHandle,
            dragHandleWrapper: (h) =>
                wrapped = KeyedSubtree(key: const ValueKey('drag'), child: h),
          ),
          TrackTile(
            title: 'B',
            trailing: TrackTileTrailing.remove,
            onRemove: () => removed = true,
          ),
          const TrackTile(title: 'C', trailing: TrackTileTrailing.none),
        ],
      ),
    );
    expect(wrapped, isNotNull);
    expect(find.byKey(const ValueKey('drag')), findsOneWidget);
    expect(find.bySemanticsLabel('Перетащить'), findsOneWidget);
    expect(
      tester.getSize(find.byType(TrackTile).first).height,
      AppSizes.trackRowCompact,
    );
    await tester.tap(findIconButton('Убрать из очереди'));
    expect(removed, isTrue);
    expect(find.byIcon(Icons.more_vert), findsNothing);
    handle.dispose();
  });

  testWidgets('drag handle without wrapper', (tester) async {
    await pumpApp(
      tester,
      const TrackTile(title: 'A', trailing: TrackTileTrailing.dragHandle),
    );
    expect(find.byIcon(Icons.drag_handle), findsOneWidget);
  });
}
