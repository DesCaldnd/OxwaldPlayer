import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:oxwald_app/features/settings/settings_format.dart';
import 'package:oxwald_app/features/settings/settings_screen.dart';
import 'package:oxwald_app/features/settings/settings_widgets.dart';
import 'package:oxwald_core/oxwald_core.dart';
import 'package:oxwald_infra/oxwald_infra.dart';
import 'package:oxwald_library/oxwald_library.dart';

import '../../helpers.dart';
import 'settings_harness.dart';

final _list = find.byType(Scrollable).first;

Future<void> _show(WidgetTester tester, Finder f) async {
  // Back to the top, then down until [f] is built and visible.
  await tester.drag(_list, const Offset(0, 20000));
  await tester.pump();
  await tester.scrollUntilVisible(f, 200, scrollable: _list);
  await tester.pump();
}

Finder _slider(String title) => find.descendant(
  of: find.ancestor(of: find.text(title), matching: find.byType(SliderRow)),
  matching: find.byType(Slider),
);

void main() {
  late SettingsHarness h;

  // The harness is created inside each test so its futures belong to the fake-async zone.
  void testS(String name, Future<void> Function(WidgetTester tester) body) => testWidgets(name, (tester) async {
    h = SettingsHarness();
    await body(tester);
  });

  testS('shows every group of screen 21', (tester) async {
    await h.pump(tester);
    expect(find.text('Настройки'), findsOneWidget);
    for (final header in [
      'БИБЛИОТЕКА',
      'ВОСПРОИЗВЕДЕНИЕ',
      'ОЧЕРЕДЬ',
      'ТАЙМЕР СНА',
      'УМНАЯ ЧАСТЬ',
      'КОНТЕКСТ',
      'ВИД',
      'ДАННЫЕ',
      'О ПРИЛОЖЕНИИ',
    ]) {
      await _show(tester, find.text(header));
      expect(find.text(header), findsOneWidget);
    }
    await _show(tester, find.text('OxwaldPlayer 0.1.0 · проверить обновления'));
    await h.dispose(tester);
  });

  testS('every switch writes its setting', (tester) async {
    await h.pump(tester);
    final switches = <Setting<bool>, String>{
      AppSettings.useMediaStore: 'Использовать MediaStore',
      AppSettings.gapless: 'Gapless',
      AppSettings.dislikedExcludedFromShuffle: 'Не включать дизлайки в рандом',
      AppSettings.hiddenQueue: 'Скрывать перемешанную очередь',
      AppSettings.shakeToExtend: 'Встряхнуть — +10 мин',
      AppSettings.analysisOnlyCharging: 'Анализировать только на зарядке',
      AppSettings.autoLyricsOnWifi: 'Загружать тексты по Wi‑Fi',
      AppSettings.weatherEnabled: 'Погода',
      AppSettings.locationEnabled: 'Геопозиция',
      AppSettings.materialYou: 'Цвета Material You',
      AppSettings.dynamicBackground: 'Живой фон плеера',
    };
    for (final MapEntry(key: s, value: title) in switches.entries) {
      await _show(tester, find.text(title));
      await tester.tap(find.text(title));
      await h.settle(tester);
      expect(await h.read(tester, s), !s.defaultValue, reason: title);
    }
    await h.dispose(tester);
  });

  testS('online recommendations ask for consent first', (tester) async {
    await h.pump(tester);
    const title = 'Онлайн-рекомендации';
    expect(await h.read(tester, AppSettings.onlineRecommendations), isFalse);
    await _show(tester, find.text(title));
    await tester.tap(find.text(title));
    await tester.pumpAndSettle();
    expect(find.text('Включить онлайн-рекомендации?'), findsOneWidget);
    await tester.tap(find.text('Отмена'));
    await h.settle(tester);
    expect(await h.read(tester, AppSettings.onlineRecommendations), isFalse);

    await tester.tap(find.text(title));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Разрешить'));
    await h.settle(tester);
    expect(await h.read(tester, AppSettings.onlineRecommendations), isTrue);

    await tester.tap(find.text(title));
    await h.settle(tester);
    expect(find.byType(AlertDialog), findsNothing);
    expect(await h.read(tester, AppSettings.onlineRecommendations), isFalse);
    await h.dispose(tester);
  });

  testS('sliders write their settings on release', (tester) async {
    await h.pump(tester);
    Future<void> dragTo(String title, Offset by) async {
      await _show(tester, find.text(title));
      await tester.drag(_slider(title), by);
      await h.settle(tester);
    }

    await dragTo('Минимальная длительность', const Offset(-600, 0));
    expect(await h.read(tester, AppSettings.minDurationSec), 0);
    expect(find.text('выкл'), findsWidgets);
    await dragTo('Минимальная длительность', const Offset(600, 0));
    expect(await h.read(tester, AppSettings.minDurationSec), 120);

    await dragTo('Кроссфейд', const Offset(600, 0));
    expect(await h.read(tester, AppSettings.crossfadeSec), 12);
    expect(find.text('12 с'), findsOneWidget);

    await dragTo('Похожесть в волне', const Offset(-600, 0));
    expect(await h.read(tester, AppSettings.similarityAlpha), 0);

    await dragTo('Яркость фона', const Offset(-600, 0));
    expect(await h.read(tester, AppSettings.backgroundIntensity), 0);

    // Duck level appears only for «Приглушить».
    expect(find.text('Громкость при приглушении'), findsNothing);
    await h.write(tester, AppSettings.focusLossBehavior, FocusLossBehavior.duck);
    await dragTo('Громкость при приглушении', const Offset(600, 0));
    expect(await h.read(tester, AppSettings.duckLevel), 1);
    await h.dispose(tester);
  });

  testS('intensity slider is disabled without dynamic background', (tester) async {
    await h.write(tester, AppSettings.dynamicBackground, false);
    await h.pump(tester);
    await _show(tester, find.text('Яркость фона'));
    expect(tester.widget<Slider>(_slider('Яркость фона')).onChanged, isNull);
    await h.dispose(tester);
  });

  testS('choice rows open a sheet and write the pick', (tester) async {
    await h.pump(tester);
    Future<void> choose(String row, String option) async {
      await _show(tester, find.text(row));
      await tester.tap(find.text(row));
      await tester.pumpAndSettle();
      await tester.tap(find.text(option).last);
      await h.settle(tester);
      await tester.pumpAndSettle();
    }

    await _show(tester, find.text('Играть, кроме звонков'));
    await tester.tap(find.text('Когда другое приложение берёт звук'));
    await tester.pumpAndSettle();
    expect(find.text('Во время звонков музыка всегда ставится на паузу'), findsOneWidget);
    await tester.tap(find.text('Пауза'));
    await h.settle(tester);
    await tester.pumpAndSettle();
    expect(await h.read(tester, AppSettings.focusLossBehavior), FocusLossBehavior.pause);

    await choose('Выравнивание громкости', 'По альбому');
    expect(await h.read(tester, AppSettings.replayGain), ReplayGainMode.album);
    await choose('Перемотка назад', '30 с');
    expect(await h.read(tester, AppSettings.skipBackSec), 30);
    await choose('Перемотка вперёд', '60 с');
    expect(await h.read(tester, AppSettings.skipForwardSec), 60);
    await choose('Отмотать при продолжении', '10 с');
    expect(await h.read(tester, AppSettings.resumeRewindSec), 10);
    await choose('Плавное затихание', '60 с');
    expect(await h.read(tester, AppSettings.sleepFadeSec), 60);
    await choose('Тема', 'Светлая');
    expect(await h.read(tester, AppSettings.themeMode), AppThemeMode.light);
    await choose('Язык', 'English');
    expect(await h.read(tester, AppSettings.locale), 'en');

    // Picking the current value or dismissing changes nothing.
    await _show(tester, find.text('Тема'));
    await tester.tap(find.text('Тема'));
    await tester.pumpAndSettle();
    await tester.tapAt(const Offset(10, 10));
    await tester.pumpAndSettle();
    expect(await h.read(tester, AppSettings.themeMode), AppThemeMode.light);
    await h.dispose(tester);
  });

  testS('non-preset stored values are offered too', (tester) async {
    await h.write(tester, AppSettings.skipBackSec, 7);
    await h.write(tester, AppSettings.locale, 'de');
    await h.pump(tester);
    await _show(tester, find.text('7 с'));
    expect(find.text('7 с'), findsOneWidget);
    await _show(tester, find.text('de'));
    expect(find.text('de'), findsOneWidget);
    await h.dispose(tester);
  });

  testS('folders sheet adds and removes scan roots and exclusions', (tester) async {
    await h.write(tester, AppSettings.scanRoots, ['$storageRoot/Music', '/storage/SD/Audio']);
    await h.write(tester, AppSettings.folderBlacklist, ['$storageRoot/Music/Ringtones']);
    await h.pump(tester);
    expect(find.text('2 папки, 1 исключена'), findsOneWidget);
    await tester.tap(find.text('Папки'));
    await tester.pumpAndSettle();
    expect(find.text('/Music'), findsOneWidget);
    expect(find.text('/storage/SD/Audio'), findsOneWidget);
    expect(find.text('/Music/Ringtones'), findsOneWidget);

    h.picker.next = '$storageRoot/Download';
    await tester.tap(find.text('Добавить папку'));
    await h.settle(tester);
    expect(await h.read(tester, AppSettings.scanRoots), [
      '$storageRoot/Music',
      '/storage/SD/Audio',
      '$storageRoot/Download',
    ]);
    // Duplicates and cancel are ignored.
    await tester.tap(find.text('Добавить папку'));
    await h.settle(tester);
    h.picker.next = null;
    await tester.tap(find.text('Добавить папку'));
    await h.settle(tester);
    expect(await h.read(tester, AppSettings.scanRoots), hasLength(3));

    await tester.tap(find.bySemanticsLabel('Убрать /storage/SD/Audio'));
    await h.settle(tester);
    expect(await h.read(tester, AppSettings.scanRoots), ['$storageRoot/Music', '$storageRoot/Download']);

    await tester.tap(find.bySemanticsLabel('Убрать /Music/Ringtones'));
    await h.settle(tester);
    expect(await h.read(tester, AppSettings.folderBlacklist), isEmpty);
    expect(find.text('Ничего не исключено'), findsOneWidget);
    h.picker.next = '$storageRoot/Podcasts';
    await tester.tap(find.text('Исключить папку'));
    await h.settle(tester);
    expect(await h.read(tester, AppSettings.folderBlacklist), ['$storageRoot/Podcasts']);
    expect(h.picker.calls, 4);
    await h.dispose(tester);
  });

  testS('empty scan roots show the MediaStore hint', (tester) async {
    await h.pump(tester);
    expect(find.text('0 папок'), findsOneWidget);
    await tester.tap(find.text('Папки'));
    await tester.pumpAndSettle();
    expect(find.text('Не выбраны — музыка ищется через MediaStore'), findsOneWidget);
    await h.dispose(tester);
  });

  testS('rescan shows live progress and the result', (tester) async {
    await h.pump(tester);
    await _show(tester, find.text('Пересканировать'));
    expect(find.text('Найти новые и изменённые файлы'), findsOneWidget);
    await tester.tap(find.text('Пересканировать'));
    await tester.pump();
    expect(h.scan.rescans, 1);
    expect(find.text('Ищем файлы…'), findsOneWidget);
    expect(find.byType(LinearProgressIndicator), findsWidgets);

    h.scan.emit(const ScanProgress(ScanPhase.enumerating, 120, 0));
    await tester.pump();
    expect(find.text('Ищем файлы…'), findsOneWidget);
    h.scan.emit(const ScanProgress(ScanPhase.processing, 3120, 4830));
    await tester.pump();
    expect(find.textContaining('Читаем теги…'), findsOneWidget);
    expect(find.textContaining(RegExp(r'3.120 / 4.830')), findsOneWidget);
    // Busy: a second tap does not start another scan.
    await tester.tap(find.text('Пересканировать'));
    expect(h.scan.rescans, 1);

    h.scan.emit(const ScanProgress(ScanPhase.done, 4830, 4830));
    h.scan.finish(const ScanResult(mode: ScanMode.full, added: 12, removed: 3));
    await tester.pump();
    await tester.pump();
    expect(find.text('Новых: 12, удалено: 3'), findsOneWidget);

    await tester.tap(find.text('Пересканировать'));
    await tester.pump();
    h.scan.fail();
    await tester.pump();
    expect(find.text('Не удалось просканировать'), findsOneWidget);
    await h.dispose(tester);
  });

  testS('analysis row: counter, waiting for charger, run now', (tester) async {
    h.analysis.initial = const AnalysisProgress(done: 3120, total: 4830, waitingForCharger: true);
    await h.pump(tester);
    await _show(tester, find.text('Запустить сейчас'));
    expect(find.textContaining('ждёт зарядки'), findsOneWidget);
    await tester.tap(find.text('Запустить сейчас'));
    await tester.pump();
    expect(h.analysis.runs, 1);

    h.analysis.controller.add(const AnalysisProgress(done: 3200, total: 4830, running: true));
    await tester.pump();
    expect(find.textContaining('идёт анализ'), findsOneWidget);
    final button = tester.widget<FilledButton>(find.widgetWithText(FilledButton, 'Запустить сейчас'));
    expect(button.onPressed, isNull);

    h.analysis.controller.add(const AnalysisProgress(done: 4830, total: 4830));
    await tester.pump();
    expect(find.textContaining(RegExp(r'4.830 / 4.830')), findsOneWidget);
    await h.dispose(tester);
  });

  testS('analysis log: summary line on the row, sheet with the journal, copy and clear', (tester) async {
    h.analysis.initial = const AnalysisProgress(done: 1, total: 4);
    String? clipboard;
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method == 'Clipboard.setData') clipboard = (call.arguments as Map)['text'] as String?;
      return null;
    });
    addTearDown(() => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, null));
    await h.pump(tester);
    await _show(tester, find.text('Журнал анализа'));
    expect(find.text('Анализ: 120 треков, 1.42 с/трек, ошибок 2'), findsOneWidget);

    await tester.tap(find.text('Журнал анализа'));
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pump(const Duration(milliseconds: 400));
    expect(tester.widget<SelectableText>(find.byType(SelectableText)).data, contains('[worker.now] job_start: x'));

    await tester.tap(find.text('Копировать'));
    await tester.pump();
    expect(clipboard, contains('job_start: x'));
    expect(find.text('Журнал скопирован'), findsOneWidget);

    await tester.tap(find.text('Очистить'));
    await tester.pump(const Duration(milliseconds: 100));
    expect(h.analysis.clears, 1);
    expect(find.textContaining('Журнал пуст'), findsOneWidget);
    await h.dispose(tester);
  });

  testS('run now that throws shows a message instead of failing silently', (tester) async {
    h.analysis.initial = const AnalysisProgress(done: 0, total: 4);
    h.analysis.failRun = true;
    await h.pump(tester);
    await _show(tester, find.text('Запустить сейчас'));
    await tester.tap(find.text('Запустить сейчас'));
    await tester.pump();
    await tester.pump();
    expect(find.text('Не удалось запустить анализ'), findsOneWidget);
    await h.dispose(tester);
  });

  testS('data and about rows', (tester) async {
    await h.pump(tester);
    await _show(tester, find.text('Проверить обновления'));
    await tester.tap(find.text('Проверить обновления'));
    expect(h.updateChecks, 1);
    await _show(tester, find.text('OxwaldPlayer 0.1.0 · проверить обновления'));
    await tester.tap(find.text('OxwaldPlayer 0.1.0 · проверить обновления'));
    expect(h.updateChecks, 2);
    expect(find.text('0.1.0'), findsOneWidget);

    await _show(tester, find.text('Лицензии'));
    await tester.tap(find.text('Лицензии'));
    await tester.pumpAndSettle();
    expect(find.byType(LicensePage), findsOneWidget);
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 300)));
    await tester.pumpAndSettle();
    expect(find.text('AndroidX Media3 FFmpeg audio renderer'), findsWidgets);
    expect(find.text('Essentia'), findsWidgets);
    expect(find.text('Onest'), findsWidgets);
    expect(find.text('Unbounded'), findsWidgets);
    Navigator.of(tester.element(find.byType(LicensePage))).pop();
    await tester.pumpAndSettle();

    await _show(tester, find.text('Перенос данных'));
    await tester.tap(find.text('Перенос данных'));
    await tester.pumpAndSettle();
    expect(find.text('TRANSFER'), findsOneWidget);
    await tester.tap(find.bySemanticsLabel('Назад'));
    await tester.pumpAndSettle();
    expect(find.text('Настройки'), findsOneWidget);
    await h.dispose(tester);
  });

  testS('back goes to the «Я» tab when there is nothing to pop', (tester) async {
    await h.pump(tester);
    await tester.tap(find.bySemanticsLabel('Назад'));
    await tester.pumpAndSettle();
    expect(find.text('ME'), findsOneWidget);
    await h.dispose(tester);
  });

  testS('back pops when pushed', (tester) async {
    await h.pump(tester, initial: '/me');
    unawaited(h.router.push(SettingsScreen.location));
    await tester.pumpAndSettle();
    await h.settle(tester);
    await tester.tap(find.bySemanticsLabel('Назад'));
    await tester.pumpAndSettle();
    expect(find.text('ME'), findsOneWidget);
    expect(h.router.canPop(), isFalse);
    await h.dispose(tester);
  });

  testS('large font 2.0 lays out without overflow', (tester) async {
    h.analysis.initial = const AnalysisProgress(done: 1, total: 2);
    await h.pump(tester, textScale: 2);
    expect(tester.takeException(), isNull);
    await _show(tester, find.text('OxwaldPlayer 0.1.0 · проверить обновления'));
    expect(tester.takeException(), isNull);
    await _show(tester, find.text('Тема'));
    await tester.tap(find.text('Тема'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    await h.dispose(tester);
  });

  testS('semantics: toggles, sliders, headers, buttons', (tester) async {
    final handle = tester.ensureSemantics();
    await h.pump(tester, locale: const Locale('en'));
    expect(find.text('Settings'), findsOneWidget);
    expect(tester.getSemantics(find.text('LIBRARY')), isSemantics(isHeader: true));
    expect(tester.getSemantics(find.text('Folders')), isSemantics(isButton: true));
    expect(
      tester.getSemantics(find.byType(Slider).first),
      isSemantics(label: 'Minimum duration', value: '30 s', isSlider: true),
    );
    await _show(tester, find.text('Gapless'));
    expect(
      tester.getSemantics(find.ancestor(of: find.text('Gapless'), matching: find.byType(MergeSemantics)).first),
      isSemantics(label: 'Gapless\nNo pause between album tracks', isToggled: true, hasToggledState: true),
    );
    await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
    handle.dispose();
    await h.dispose(tester);
  });

  testS('«Я» placeholder opens settings and transfer', (tester) async {
    await h.pump(tester, initial: '/me-tab');
    expect(find.text('Я'), findsOneWidget);
    await tester.tap(find.bySemanticsLabel('Настройки'));
    await tester.pumpAndSettle();
    await h.settle(tester);
    expect(find.text('БИБЛИОТЕКА'), findsOneWidget);
    await tester.tap(find.bySemanticsLabel('Назад'));
    await tester.pumpAndSettle();
    await tester.tap(find.bySemanticsLabel('Перенос данных'));
    await tester.pumpAndSettle();
    expect(find.text('TRANSFER'), findsOneWidget);
    await h.dispose(tester);
  });

  test('format helpers', () async {
    final l = await loadL10n('ru');
    expect(displayPath(storageRoot), '/');
    expect(displayPath('/mnt/x'), '/mnt/x');
    expect(foldersSummary(l, 3, 0), '3 папки');
    expect(scanPhaseLabel(l, ScanPhase.done), 'Готово');
    expect(scanPhaseLabel(l, ScanPhase.finishing), 'Сохраняем…');
    expect(replayGainLabel(l, ReplayGainMode.track), 'По треку');
    expect(replayGainLabel(l, ReplayGainMode.off), 'Выкл');
    expect(themeLabel(l, AppThemeMode.system), 'Как в системе');
    expect(localeLabel(l, 'system'), 'Как в системе');
    expect(localeLabel(l, 'ru'), 'Русский');
    expect(focusLossLabel(l, FocusLossBehavior.duck), 'Приглушить');
    expect(withCurrent([1, 5], 3), [1, 3, 5]);
    expect(withCurrentTag('ru'), localeOptions);
    expect(const AnalysisProgress(done: 1, total: 0).fraction, 0);
  });
}
