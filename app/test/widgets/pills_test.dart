import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:oxwald_app/ui/theme/app_theme.dart';
import 'package:oxwald_app/ui/widgets/widgets.dart';

import '../helpers.dart';

void main() {
  testWidgets('AppBadge variants', (tester) async {
    await pumpApp(
      tester,
      const Column(
        children: [
          AppBadge(label: 'Новое для вас'),
          AppBadge(label: 'тёмное · эпичное', variant: AppBadgeVariant.mood),
          AppBadge(label: 'LRCLIB', variant: AppBadgeVariant.glass),
        ],
      ),
    );
    Color? fg(String s) => tester.widget<Text>(find.text(s)).style!.color;
    expect(fg('Новое для вас'), AppColors.newBadgeText);
    expect(fg('тёмное · эпичное'), AppColors.accentOnTint);
    expect(fg('LRCLIB'), AppColors.textGlassChip);
    expect(
      tester.getSize(find.byType(AppBadge).first).height,
      greaterThanOrEqualTo(AppSizes.badgeHeight),
    );
  });

  testWidgets('AppPill variants, icon, tap and selected semantics', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    var taps = 0;
    await pumpApp(
      tester,
      Column(
        children: [
          AppPill(label: 'Рандом', onTap: () => taps++),
          const AppPill(label: 'Inv', variant: AppPillVariant.inverted),
          const AppPill(label: 'Бас', variant: AppPillVariant.accent),
          const AppPill(
            label: 'Волна',
            variant: AppPillVariant.tint,
            icon: Icons.auto_awesome,
          ),
          const AppPill(label: 'Q', neutralColor: AppColors.queueChip),
        ],
      ),
    );
    Color? fg(String s) => tester.widget<Text>(find.text(s)).style!.color;
    expect(fg('Рандом'), AppColors.textPrimary);
    expect(fg('Inv'), AppColors.bg);
    expect(fg('Бас'), AppColors.textOnLight);
    expect(fg('Волна'), AppColors.accentOnTint);
    expect(find.byIcon(Icons.auto_awesome), findsOneWidget);
    await tester.tap(find.text('Рандом'));
    expect(taps, 1);
    expect(
      tester.getSemantics(find.text('Бас')),
      isSemantics(isSelected: true),
    );
    expect(
      tester.getSemantics(find.text('Рандом')),
      isSemantics(isSelected: false, isButton: true),
    );
    handle.dispose();
  });
}
