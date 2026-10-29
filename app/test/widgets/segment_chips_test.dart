import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:oxwald_app/ui/theme/app_theme.dart';
import 'package:oxwald_app/ui/widgets/widgets.dart';

import '../helpers.dart';

void main() {
  const labels = ['Все', 'Папки', 'Исполнители', 'Альбомы'];

  testWidgets('renders labels and reports taps', (tester) async {
    int? tapped;
    await pumpApp(
      tester,
      SegmentChips(
        labels: labels,
        selectedIndex: 0,
        onSelected: (i) => tapped = i,
        semanticLabel: 'Группировка',
      ),
    );
    for (final l in labels) {
      expect(find.text(l), findsOneWidget);
    }
    await tester.tap(find.text('Папки'));
    expect(tapped, 1);
  });

  testWidgets('selected chip is inverted and marked selected', (tester) async {
    final handle = tester.ensureSemantics();
    await pumpApp(
      tester,
      SegmentChips(labels: labels, selectedIndex: 2, onSelected: (_) {}),
    );
    final selectedText = tester.widget<Text>(find.text('Исполнители'));
    expect(selectedText.style!.color, AppColors.textOnLight);
    final other = tester.widget<Text>(find.text('Все'));
    expect(other.style!.color, AppColors.textPrimary);
    expect(
      tester.getSemantics(find.text('Исполнители')),
      matchesSemantics(
        label: 'Исполнители',
        isButton: true,
        isSelected: true,
        hasSelectedState: true,
        isInMutuallyExclusiveGroup: true,
        hasTapAction: true,
        hasFocusAction: true,
        isFocusable: true,
      ),
    );
    handle.dispose();
  });

  testWidgets('chips are at least 36 high', (tester) async {
    await pumpApp(
      tester,
      SegmentChips(labels: labels, selectedIndex: 0, onSelected: (_) {}),
    );
    final size = tester.getSize(
      find
          .ancestor(of: find.text('Все'), matching: find.byType(Material))
          .first,
    );
    expect(size.height, greaterThanOrEqualTo(AppSizes.segmentChipHeight));
  });
}
