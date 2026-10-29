import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:oxwald_app/ui/theme/app_theme.dart';
import 'package:oxwald_app/ui/widgets/widgets.dart';

import '../helpers.dart';

void main() {
  testWidgets('SettingRow renders value, chevron, caption and taps', (
    tester,
  ) async {
    var taps = 0;
    await pumpApp(
      tester,
      Column(
        children: [
          SettingRow(
            title: 'Когда другое приложение берёт звук',
            caption: 'Например, запись видео',
            value: 'Играть, кроме звонков',
            valueAccent: true,
            showChevron: true,
            onTap: () => taps++,
          ),
          const SettingRow(title: 'Кроссфейд', value: '3 с'),
          const SettingRow(title: 'X', trailing: Text('T')),
        ],
      ),
    );
    expect(
      tester.widget<Text>(find.text('Играть, кроме звонков')).style!.color,
      AppColors.accentLight,
    );
    expect(
      tester.widget<Text>(find.text('3 с')).style!.color,
      AppColors.textSecondary,
    );
    expect(find.byIcon(Icons.chevron_right), findsOneWidget);
    expect(find.text('T'), findsOneWidget);
    await tester.tap(find.text('Когда другое приложение берёт звук'));
    expect(taps, 1);
    expect(
      tester.getSize(find.byType(SettingRow).at(1)).height,
      greaterThanOrEqualTo(AppSizes.settingRow),
    );
  });

  testWidgets('SwitchRow toggles from row tap and merges semantics', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    var value = false;
    await pumpApp(
      tester,
      StatefulBuilder(
        builder: (context, setState) => SwitchRow(
          title: 'Gapless',
          caption: 'c',
          value: value,
          onChanged: (v) => setState(() => value = v),
        ),
      ),
    );
    await tester.tap(find.text('Gapless'));
    await tester.pumpAndSettle();
    expect(value, isTrue);
    expect(
      tester.getSemantics(find.byType(SwitchRow)),
      isSemantics(isToggled: true, hasToggledState: true),
    );
    await tester.tap(find.byType(AppSwitch));
    await tester.pumpAndSettle();
    expect(value, isFalse);
    handle.dispose();
  });

  testWidgets('disabled SwitchRow ignores taps', (tester) async {
    await pumpApp(
      tester,
      const SwitchRow(title: 'Off', value: false, onChanged: null),
    );
    await tester.tap(find.text('Off'));
    expect(tester.widget<AppSwitch>(find.byType(AppSwitch)).value, isFalse);
  });

  testWidgets('SettingGroup draws header, card and separators', (tester) async {
    await pumpApp(
      tester,
      const SettingGroup(
        title: 'Воспроизведение',
        children: [
          SettingRow(title: 'A'),
          SettingRow(title: 'B'),
          SettingRow(title: 'C'),
        ],
      ),
    );
    expect(find.text('ВОСПРОИЗВЕДЕНИЕ'), findsOneWidget);
    expect(find.byType(Divider), findsNWidgets(2));
  });

  testWidgets('SettingGroup without title', (tester) async {
    await pumpApp(
      tester,
      const SettingGroup(children: [SettingRow(title: 'A')]),
    );
    expect(find.byType(SectionHeader), findsNothing);
  });
}
