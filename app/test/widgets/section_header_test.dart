import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:oxwald_app/ui/theme/app_theme.dart';
import 'package:oxwald_app/ui/widgets/widgets.dart';

import '../helpers.dart';

void main() {
  testWidgets('upper-cases title and is a header', (tester) async {
    final handle = tester.ensureSemantics();
    await pumpApp(tester, const SectionHeader(title: 'Сейчас играет'));
    expect(find.text('СЕЙЧАС ИГРАЕТ'), findsOneWidget);
    final text = tester.widget<Text>(find.text('СЕЙЧАС ИГРАЕТ'));
    expect(text.style!.color, AppColors.textTertiary);
    expect(
      tester.getSemantics(find.text('СЕЙЧАС ИГРАЕТ')),
      matchesSemantics(label: 'СЕЙЧАС ИГРАЕТ', isHeader: true),
    );
    handle.dispose();
  });

  testWidgets('note colour depends on noteAccent', (tester) async {
    await pumpApp(
      tester,
      const Column(
        children: [
          SectionHeader(title: 'a', note: 'учтено в волне', noteAccent: true),
          SectionHeader(title: 'b', note: 'новое ≈ 25%'),
        ],
      ),
    );
    expect(
      tester.widget<Text>(find.text('учтено в волне')).style!.color,
      AppColors.accentLight,
    );
    expect(
      tester.widget<Text>(find.text('новое ≈ 25%')).style!.color,
      AppColors.textSecondary,
    );
  });
}
