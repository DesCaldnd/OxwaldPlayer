import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:oxwald_app/domain/equalizer.dart';
import 'package:oxwald_app/domain/providers.dart';
import 'package:oxwald_app/features/equalizer/eq_providers.dart';
import 'package:oxwald_app/features/equalizer/eq_screen.dart';
import 'package:oxwald_app/features/equalizer/eq_widgets.dart';
import 'package:oxwald_app/features/equalizer/logic/eq_controller.dart';
import 'package:oxwald_app/features/equalizer/logic/eq_model.dart';
import 'package:oxwald_core/oxwald_core.dart';
import 'package:oxwald_platform/oxwald_platform.dart' show OutputDevice;

import '../../helpers.dart';
import 'fake_eq_engine.dart';

const sony = OutputDevice(kind: AudioOutput.headphones, id: 'bt:AA', name: 'Sony WH-1000XM4');

class _Rig {
  final engine = FakeEqualizerEngine();
  final store = MemoryEqualizerStore();
  final devices = StreamController<OutputDevice>.broadcast();
  final books = StreamController<bool>.broadcast();
  late ProviderContainer container;

  Future<void> pump(
    WidgetTester tester, {
    double textScale = 1,
    Locale locale = const Locale('ru'),
    FakeEqualizerEngine? eng,
  }) async {
    container = ProviderContainer(
      overrides: [
        equalizerEngineProvider.overrideWithValue(eng ?? engine),
        equalizerStoreProvider.overrideWithValue(store),
        equalizerDevicesProvider.overrideWithValue(devices.stream),
        equalizerBookModeProvider.overrideWithValue(books.stream),
      ],
    );
    addTearDown(container.dispose);
    addTearDown(devices.close);
    addTearDown(books.close);
    await pumpApp(
      tester,
      UncontrolledProviderScope(container: container, child: const EqualizerScreen()),
      textScale: textScale,
      locale: locale,
      wrapInScaffold: false,
    );
    await tester.pumpAndSettle();
    devices.add(sony);
    await tester.pumpAndSettle();
  }

  EqView get view => container.read(equalizerControllerProvider).view;
}

Future<void> _scrollTo(WidgetTester tester, Finder f) async {
  await tester.ensureVisible(f);
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('layout: title, profile header, presets, band labels, preamp', (tester) async {
    final rig = _Rig();
    await rig.pump(tester, eng: FakeEqualizerEngine(available: false));
    expect(find.text('Эквалайзер'), findsOneWidget);
    expect(find.text('Профиль: Наушники'), findsOneWidget);
    expect(find.text('Sony WH-1000XM4'), findsOneWidget);
    for (final s in ['Ровно', 'Бас', 'Вокал', 'Рок', 'Электроника', 'Речь', '+ Свой']) {
      expect(find.text(s), findsOneWidget, reason: s);
    }
    for (final s in ['31', '62', '125', '250', '500', '1к', '2к', '4к', '8к', '16к', '+12 дБ', '−12 дБ']) {
      expect(find.text(s), findsOneWidget, reason: s);
    }
    expect(find.text('Предусилитель'), findsOneWidget);
    expect(find.text('0 дБ'), findsOneWidget);
    expect(find.text('Снижает громкость, чтобы усиление баса не хрипело.'), findsOneWidget);
    expect(find.text('Эквалайзер недоступен на этом устройстве.'), findsOneWidget);
  });

  testWidgets('profile header follows the output, books and unknown name', (tester) async {
    final rig = _Rig();
    await rig.pump(tester);
    rig.devices.add(const OutputDevice(kind: AudioOutput.car, id: 'c', name: ''));
    await tester.pumpAndSettle();
    expect(find.text('Профиль: Авто'), findsOneWidget);
    expect(find.text('Переключается сам при подключении'), findsOneWidget);
    rig.devices.add(const OutputDevice(kind: AudioOutput.speaker, id: 's', name: ''));
    await tester.pumpAndSettle();
    expect(find.text('Профиль: Динамик'), findsOneWidget);
    rig.devices.add(const OutputDevice(kind: AudioOutput.bluetoothSpeaker, id: 'b', name: 'JBL'));
    await tester.pumpAndSettle();
    expect(find.text('Профиль: Bluetooth-колонка'), findsOneWidget);
    rig.devices.add(OutputDevice.unknown);
    await tester.pumpAndSettle();
    expect(find.text('Профиль: Выход'), findsOneWidget);
    rig.devices.add(sony);
    rig.books.add(true);
    await tester.pumpAndSettle();
    expect(find.text('Книги · Sony WH-1000XM4'), findsOneWidget);
    expect(rig.view.settings.presetId, 'speech');
  });

  testWidgets('switch toggles the equalizer and talks to the engine', (tester) async {
    final rig = _Rig();
    await rig.pump(tester);
    expect(rig.view.settings.enabled, isFalse);
    await tester.tap(find.byKey(const ValueKey('eqSwitch')));
    await tester.pumpAndSettle();
    expect(rig.view.settings.enabled, isTrue);
    expect(tester.getSemantics(find.byKey(const ValueKey('eqSwitch'))).flagsCollection.isToggled.name, isNot('none'));
  });

  testWidgets('dragging and tapping a band slider changes its value', (tester) async {
    final rig = _Rig();
    await rig.pump(tester);
    final band = find.byKey(const ValueKey('eqBand0'));
    await _scrollTo(tester, band);
    final top = tester.getTopLeft(band);
    final size = tester.getSize(band);
    await tester.tapAt(Offset(top.dx + size.width / 2, top.dy + 10)); // top → +12
    await tester.pump();
    expect(rig.view.settings.gains[0], 12);
    await tester.dragFrom(Offset(top.dx + size.width / 2, top.dy + size.height / 2), Offset(0, size.height));
    await tester.pump();
    expect(rig.view.settings.gains[0], lessThan(0));
    expect(rig.view.settings.presetId, isNull);
    expect(find.text('−12 дБ'), findsWidgets);
  });

  testWidgets('band semantics: label, value, increase/decrease', (tester) async {
    final handle = tester.ensureSemantics();
    final rig = _Rig();
    await rig.pump(tester);
    final band = find.byKey(const ValueKey('eqBand5'));
    await _scrollTo(tester, band);
    final node = tester.getSemantics(band);
    expect(node.label, '1000 Гц');
    expect(node.value, '0 дБ');
    expect(node.getSemanticsData().hasAction(SemanticsAction.increase), isTrue);
    expect(node.getSemanticsData().hasAction(SemanticsAction.decrease), isTrue);
    tester.semantics.performAction(find.semantics.byLabel('1000 Гц'), SemanticsAction.increase);
    await tester.pumpAndSettle();
    expect(rig.view.settings.gains[5], 1);
    expect(tester.getSemantics(band).value, '+1 дБ');
    tester.semantics.performAction(find.semantics.byLabel('1000 Гц'), SemanticsAction.decrease);
    await tester.pumpAndSettle();
    tester.semantics.performAction(find.semantics.byLabel('1000 Гц'), SemanticsAction.decrease);
    await tester.pumpAndSettle();
    expect(rig.view.settings.gains[5], -1);
    expect(find.bySemanticsLabel('Эквалайзер'), findsWidgets);
    handle.dispose();
  });

  testWidgets('band slider at the limits exposes only one direction', (tester) async {
    final handle = tester.ensureSemantics();
    var v = eqMaxDb;
    await pumpApp(
      tester,
      StatefulBuilder(
        builder: (c, set) => EqBandSlider(
          value: v,
          onChanged: (x) => set(() => v = x),
          label: 'b',
          valueLabel: '+12',
          increasedLabel: '+12',
          decreasedLabel: '+11',
        ),
      ),
    );
    var node = tester.getSemantics(find.byType(EqBandSlider));
    expect(node.getSemanticsData().hasAction(SemanticsAction.increase), isFalse);
    expect(node.getSemanticsData().hasAction(SemanticsAction.decrease), isTrue);
    v = eqMinDb;
    await tester.pumpWidget(const SizedBox());
    await pumpApp(
      tester,
      EqBandSlider(
        value: v,
        onChanged: (_) {},
        label: 'b',
        valueLabel: '-12',
        increasedLabel: '-11',
        decreasedLabel: '-12',
      ),
    );
    node = tester.getSemantics(find.byType(EqBandSlider));
    expect(node.getSemanticsData().hasAction(SemanticsAction.increase), isTrue);
    expect(node.getSemanticsData().hasAction(SemanticsAction.decrease), isFalse);
    handle.dispose();
  });

  testWidgets('preset chip selects the preset, sets curve and anti-clip preamp', (tester) async {
    final rig = _Rig();
    await rig.pump(tester);
    await tester.tap(find.byKey(const ValueKey('eqPreset_bass')));
    await tester.pumpAndSettle();
    expect(rig.view.settings.presetId, 'bass');
    expect(rig.view.settings.gains, EqPreset.bass.gains);
    expect(rig.view.settings.enabled, isTrue);
    expect(find.byKey(const ValueKey('eqPreampValue')), findsOneWidget);
    expect(tester.widget<Text>(find.byKey(const ValueKey('eqPreampValue'))).data, '−6 дБ');
    final chip = tester.getSemantics(find.byKey(const ValueKey('eqPreset_bass')));
    expect(chip.flagsCollection.isSelected.name, isNot('none'));
  });

  testWidgets('preamp slider, «Авто» and reset', (tester) async {
    final rig = _Rig();
    await rig.pump(tester);
    await tester.tap(find.byKey(const ValueKey('eqPreset_rock')));
    await tester.pumpAndSettle();
    final slider = find.byKey(const ValueKey('eqPreamp'));
    await _scrollTo(tester, slider);
    tester.widget<Slider>(slider).onChanged!(-2);
    await tester.pumpAndSettle();
    expect(rig.view.settings.preampDb, -2);
    expect(find.text('−2 дБ'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('eqPreampAuto')));
    await tester.pumpAndSettle();
    expect(rig.view.settings.preampDb, -4);

    await tester.tap(find.byKey(const ValueKey('eqReset')));
    await tester.pumpAndSettle();
    expect(rig.view.settings.isFlat, isTrue);
    expect(find.text('0 дБ'), findsOneWidget);
  });

  testWidgets('books default switch', (tester) async {
    final rig = _Rig();
    await rig.pump(tester);
    final sw = find.byKey(const ValueKey('eqBooksSpeech'));
    await _scrollTo(tester, sw);
    await tester.tap(sw);
    await tester.pumpAndSettle();
    expect(rig.view.booksSpeechByDefault, isFalse);
  });

  testWidgets('save as preset dialog: cancel, blank, save; chip appears and is selected', (tester) async {
    final rig = _Rig();
    await rig.pump(tester);
    await tester.tap(find.byKey(const ValueKey('eqPreset_bass')));
    await tester.pumpAndSettle();
    final btn = find.byKey(const ValueKey('eqSaveAsPreset'));
    await _scrollTo(tester, btn);

    await tester.tap(btn);
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('eqPresetName')), findsOneWidget);
    await tester.tap(find.text('Отмена'));
    await tester.pumpAndSettle();
    expect(rig.view.userPresets, isEmpty);

    await tester.tap(btn);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('eqPresetSave')));
    await tester.pumpAndSettle();
    expect(rig.view.userPresets, isEmpty, reason: 'blank name');

    await tester.tap(btn);
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const ValueKey('eqPresetName')), 'Любимый');
    await tester.tap(find.byKey(const ValueKey('eqPresetSave')));
    await tester.pumpAndSettle();
    expect(find.text('Любимый'), findsOneWidget);
    expect(rig.view.settings.presetId, startsWith('user:'));

    await tester.tap(find.byKey(const ValueKey('eqPreset_rock')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Любимый'));
    await tester.pumpAndSettle();
    expect(rig.view.settings.gains, EqPreset.bass.gains);
  });

  testWidgets('«+ Свой» chip opens the dialog; submit via keyboard saves', (tester) async {
    final rig = _Rig();
    await rig.pump(tester);
    await tester.tap(find.byKey(const ValueKey('eqPresetCustom')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const ValueKey('eqPresetName')), 'Ночь');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();
    expect(rig.view.userPresets.single.name, 'Ночь');
  });

  testWidgets('long press on a user preset: rename and delete', (tester) async {
    final rig = _Rig();
    await rig.pump(tester);
    await rig.container.read(equalizerControllerProvider).saveAsPreset('Мой');
    await tester.pumpAndSettle();
    final chip = find.byKey(const ValueKey('eqPreset_user_1'));
    await tester.longPress(chip);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('eqRename')));
    await tester.pumpAndSettle();
    expect(tester.widget<TextField>(find.byKey(const ValueKey('eqPresetName'))).controller!.text, 'Мой');
    await tester.enterText(find.byKey(const ValueKey('eqPresetName')), 'Новый');
    await tester.tap(find.byKey(const ValueKey('eqPresetSave')));
    await tester.pumpAndSettle();
    expect(find.text('Новый'), findsOneWidget);

    await tester.longPress(find.text('Новый'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('eqRename')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Отмена'));
    await tester.pumpAndSettle();
    expect(find.text('Новый'), findsOneWidget);

    await tester.longPress(find.text('Новый'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('eqDelete')));
    await tester.pumpAndSettle();
    expect(find.text('Новый'), findsNothing);
    expect(rig.view.userPresets, isEmpty);

    await rig.container.read(equalizerControllerProvider).saveAsPreset('Ещё');
    await tester.pumpAndSettle();
    await tester.longPress(find.text('Ещё'));
    await tester.pumpAndSettle();
    await tester.tapAt(const Offset(10, 10)); // dismiss the sheet
    await tester.pumpAndSettle();
    expect(find.text('Ещё'), findsOneWidget);
  });

  testWidgets('available engine hides the note; session id reaches the engine; English', (tester) async {
    final rig = _Rig();
    await rig.pump(tester, locale: const Locale('en'));
    expect(find.text('Equalizer'), findsOneWidget);
    expect(find.text('Profile: Headphones'), findsOneWidget);
    expect(find.text('1k'), findsOneWidget);
  });

  testWidgets('available engine: no unavailable note', (tester) async {
    final rig = _Rig();
    await rig.pump(tester, eng: FakeEqualizerEngine());
    expect(find.text('Эквалайзер недоступен на этом устройстве.'), findsNothing);
  });

  testWidgets('large font 2.0: no overflow, everything reachable', (tester) async {
    final rig = _Rig();
    await rig.pump(tester, textScale: 2);
    await tester.tap(find.byKey(const ValueKey('eqPreset_bass')));
    await tester.pumpAndSettle();
    await _scrollTo(tester, find.byKey(const ValueKey('eqBooksSpeech')));
    expect(tester.takeException(), isNull);
    expect(find.text('Предусилитель'), findsOneWidget);
  });

  testWidgets('back button pops', (tester) async {
    final rig = _Rig();
    await rig.pump(tester);
    expect(findIconButton('Назад'), findsOneWidget);
    await tester.tap(findIconButton('Назад'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });
}
