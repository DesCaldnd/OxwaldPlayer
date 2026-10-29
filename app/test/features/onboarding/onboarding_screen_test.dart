import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:oxwald_app/features/onboarding/onboarding_screen.dart';
import 'package:oxwald_app/features/settings/settings_format.dart';
import 'package:oxwald_app/router/app_router.dart';
import 'package:oxwald_infra/oxwald_infra.dart';
import 'package:oxwald_library/oxwald_library.dart';
import 'package:oxwald_platform/oxwald_platform.dart';

import '../settings/settings_harness.dart';

/// Scrolls [f] into view, then taps it.
Future<void> tapV(WidgetTester tester, Finder f) async {
  await tester.ensureVisible(f);
  await tester.pump();
  await tester.tap(f);
}

void main() {
  late SettingsHarness h;

  // The harness is created inside each test so its futures belong to the fake-async zone.
  void testO(String name, Future<void> Function(WidgetTester tester) body) => testWidgets(name, (tester) async {
    h = SettingsHarness();
    await body(tester);
  });

  Future<void> pump(WidgetTester tester, {double textScale = 1}) =>
      h.pump(tester, initial: OnboardingScreen.location, textScale: textScale);

  Finder cta(String label) => find.widgetWithText(FilledButton, label);

  testO('granted: steps of screen 05 with default folders', (tester) async {
    await pump(tester);
    expect(find.text('OxwaldPlayer'), findsOneWidget);
    expect(find.text('Найдём вашу музыку'), findsOneWidget);
    expect(find.text('Доступ к аудио'), findsOneWidget);
    expect(find.text('Разрешено'), findsWidgets);
    expect(find.byIcon(Icons.check), findsOneWidget);
    for (final f in ['/Music', '/Download', '/Telegram']) {
      expect(find.text(f), findsOneWidget);
    }
    expect(find.text('Не считать музыкой файлы короче 30 с'), findsOneWidget);
    expect(find.text('Геопозиция и погода'), findsOneWidget);
    expect(find.text('Все файлы'), findsOneWidget);
    expect(find.text('Уведомления'), findsOneWidget);
    expect(cta('Начать сканирование'), findsOneWidget);
    expect(find.text('Пропустить'), findsNothing);
    await h.dispose(tester);
  });

  testO('folders: remove a suggestion, add via the picker, saved on scan', (tester) async {
    await pump(tester);
    await tapV(tester, find.bySemanticsLabel('Убрать папку /Download'));
    await tester.pump();
    expect(find.text('/Download'), findsNothing);
    h.picker.next = '/storage/SD/Audio';
    await tapV(tester, find.text('+ Папка'));
    await tester.pump();
    expect(find.text('/storage/SD/Audio'), findsOneWidget);
    // Duplicate ignored.
    await tapV(tester, find.text('+ Папка'));
    await tester.pump();
    expect(find.text('/storage/SD/Audio'), findsOneWidget);

    await tapV(tester, cta('Начать сканирование'));
    await h.settle(tester);
    expect(await h.read(tester, AppSettings.scanRoots), [
      '$storageRoot/Music',
      '$storageRoot/Telegram',
      '/storage/SD/Audio',
    ]);
    h.scan.finish();
    await h.dispose(tester);
  });

  testO('saved scan roots replace the suggestions', (tester) async {
    await h.write(tester, AppSettings.scanRoots, ['$storageRoot/Podcasts']);
    await h.write(tester, AppSettings.minDurationSec, 45);
    await pump(tester);
    expect(find.text('/Podcasts'), findsOneWidget);
    expect(find.text('/Music'), findsNothing);
    expect(find.text('Не считать музыкой файлы короче 45 с'), findsOneWidget);
    await h.dispose(tester);
  });

  testO('context switch writes weather and location', (tester) async {
    await pump(tester);
    await tapV(tester, find.text('Геопозиция и погода'));
    await h.settle(tester);
    expect(await h.read(tester, AppSettings.weatherEnabled), isFalse);
    expect(await h.read(tester, AppSettings.locationEnabled), isFalse);
    await tapV(tester, find.text('Геопозиция и погода'));
    await h.settle(tester);
    expect(await h.read(tester, AppSettings.weatherEnabled), isTrue);
    expect(await h.read(tester, AppSettings.locationEnabled), isTrue);
    await h.dispose(tester);
  });

  testO('scan progress, found counts, finish goes to music', (tester) async {
    await pump(tester);
    await tapV(tester, cta('Начать сканирование'));
    await h.settle(tester);
    expect(h.scan.rescans, 1);
    expect(find.text('Сканирование…'), findsOneWidget);
    expect(find.byType(LinearProgressIndicator), findsOneWidget);
    expect(cta('Перейти к музыке'), findsOneWidget);

    h.scan.emit(const ScanProgress(ScanPhase.enumerating, 3120, 0));
    await tester.pump();
    expect(find.textContaining(RegExp(r'^3.120 файлов$')), findsOneWidget);
    h.scan.emit(const ScanProgress(ScanPhase.processing, 1157, 2314));
    await tester.pump();
    expect(find.text('Читаем теги…'), findsOneWidget);
    expect(find.textContaining(RegExp(r'^2.314 файлов$')), findsOneWidget);
    expect(find.byType(FractionallySizedBox), findsOneWidget);
    expect(tester.widget<FractionallySizedBox>(find.byType(FractionallySizedBox)).widthFactor, 0.5);

    h.scan.emit(const ScanProgress(ScanPhase.done, 2314, 2314));
    h.scan.finish(const ScanResult(mode: ScanMode.full, added: 2197));
    await tester.pump();
    await tester.pump();
    expect(find.text('Готово'), findsOneWidget);
    expect(find.textContaining(RegExp(r'^Найдено: 2.190 треков, 7 аудиокниг$')), findsOneWidget);

    await tapV(tester, cta('Перейти к музыке'));
    await h.settle(tester);
    await tester.pumpAndSettle();
    expect(find.text('MUSIC'), findsOneWidget);
    expect(await h.read(tester, onboardingDoneSetting), isTrue);
    await h.dispose(tester);
  });

  testO('can go to music while the scan still runs', (tester) async {
    await pump(tester);
    await tapV(tester, cta('Начать сканирование'));
    await h.settle(tester);
    await tapV(tester, cta('Перейти к музыке'));
    await h.settle(tester);
    await tester.pumpAndSettle();
    expect(find.text('MUSIC'), findsOneWidget);
    h.scan.finish();
    await tester.pump();
    await h.dispose(tester);
  });

  testO('scan failure offers a retry', (tester) async {
    await pump(tester);
    await tapV(tester, cta('Начать сканирование'));
    await h.settle(tester);
    h.scan.fail();
    await tester.pump();
    await tester.pump();
    expect(find.text('Не удалось просканировать'), findsOneWidget);
    await tapV(tester, cta('Начать сканирование'));
    await h.settle(tester);
    expect(h.scan.rescans, 2);
    h.scan.finish();
    await h.dispose(tester);
  });

  testO('denied: request audio + notifications, then scan', (tester) async {
    h.permissions
      ..current = perms(audio: PermissionState.denied, notifications: PermissionState.denied)
      ..afterRequest = perms();
    await pump(tester);
    expect(find.text('Чтобы найти музыку и аудиокниги на телефоне'), findsOneWidget);
    expect(find.text('Доступ не выдан'), findsOneWidget);
    expect(find.byIcon(Icons.check), findsNothing);
    await tapV(tester, cta('Разрешить доступ'));
    await h.settle(tester);
    expect(h.permissions.requests, 1);
    expect(h.permissions.requestedNotifications, isTrue);
    expect(cta('Начать сканирование'), findsOneWidget);
    expect(find.byIcon(Icons.check), findsOneWidget);
    await h.dispose(tester);
  });

  testO('permanently denied opens app settings; status refreshes on resume', (tester) async {
    h.permissions
      ..current = perms(audio: PermissionState.denied)
      ..afterRequest = perms(audio: PermissionState.permanentlyDenied);
    await pump(tester);
    await tapV(tester, cta('Разрешить доступ'));
    await h.settle(tester);
    expect(find.text('Доступ не выдан'), findsWidgets);
    await tapV(tester, cta('Открыть настройки'));
    await h.settle(tester);
    expect(h.permissions.appSettingsOpened, 1);
    expect(h.permissions.requests, 1);

    h.permissions.current = perms(manageAllFiles: PermissionState.granted);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await h.settle(tester);
    expect(cta('Начать сканирование'), findsOneWidget);
    expect(find.text('Открыть'), findsNothing);
    await h.dispose(tester);
  });

  testO('«Все файлы» opens the system screen', (tester) async {
    await pump(tester);
    expect(
      find.text('Необязательно. Нужен для папок с .nomedia и редких форматов, которые Android не индексирует.'),
      findsOneWidget,
    );
    await tapV(tester, find.text('Открыть'));
    await tester.pump();
    expect(h.permissions.allFilesOpened, 1);
    await h.dispose(tester);
  });

  testO('old Android: no notifications / all-files rows', (tester) async {
    h.permissions.current = perms(
      notifications: PermissionState.notApplicable,
      manageAllFiles: PermissionState.notApplicable,
    );
    await pump(tester);
    expect(find.text('Уведомления'), findsNothing);
    expect(find.text('Все файлы'), findsNothing);
    await h.dispose(tester);
  });

  testO('skip without permission saves the folders and finishes', (tester) async {
    h.permissions.current = perms(audio: PermissionState.denied);
    await pump(tester);
    await tapV(tester, find.text('Пропустить'));
    await h.settle(tester);
    await tester.pumpAndSettle();
    expect(find.text('MUSIC'), findsOneWidget);
    expect(await h.read(tester, onboardingDoneSetting), isTrue);
    expect(await h.read(tester, AppSettings.scanRoots), defaultScanFolders);
    await h.dispose(tester);
  });

  testO('status errors keep the request button', (tester) async {
    h.permissions.statusError = true;
    await pump(tester);
    expect(cta('Разрешить доступ'), findsOneWidget);
    await tapV(tester, cta('Разрешить доступ'));
    await h.settle(tester);
    expect(cta('Разрешить доступ'), findsOneWidget);
    await h.dispose(tester);
  });

  testO('large font 2.0 lays out without overflow', (tester) async {
    await pump(tester, textScale: 2);
    expect(tester.takeException(), isNull);
    await tapV(tester, cta('Начать сканирование'));
    await h.settle(tester);
    h.scan.emit(const ScanProgress(ScanPhase.processing, 10, 20));
    await tester.pump();
    expect(tester.takeException(), isNull);
    h.scan.finish();
    await h.dispose(tester);
  });

  testO('semantics: headers, toggles, labelled buttons', (tester) async {
    final handle = tester.ensureSemantics();
    await pump(tester);
    expect(tester.getSemantics(find.text('Найдём вашу музыку')), containsSemantics(isHeader: true));
    expect(find.bySemanticsLabel('OxwaldPlayer'), findsOneWidget);
    expect(find.bySemanticsLabel('Убрать папку /Music'), findsOneWidget);
    expect(
      tester.getSemantics(
        find.ancestor(of: find.text('Геопозиция и погода'), matching: find.byType(MergeSemantics)).first,
      ),
      containsSemantics(label: 'Геопозиция и погода', isToggled: true),
    );
    await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
    handle.dispose();
    await h.dispose(tester);
  });

  testWidgets('needsOnboarding follows the done flag', (tester) async {
    final settings = memorySettings();
    expect(await needsOnboarding(settings), isTrue);
    await settings.set(onboardingDoneSetting, true);
    expect(await needsOnboarding(settings), isFalse);
    expect(onboardingDoneSetting.decode('junk'), isFalse);
    expect(onboardingDoneSetting.decode('false'), isFalse);
  });

  test('router starts at /onboarding on first launch', () {
    final router = buildAppRouter(showOnboarding: true);
    addTearDown(router.dispose);
    expect(router.routeInformationProvider.value.uri.path, OnboardingScreen.location);
    final normal = buildAppRouter();
    addTearDown(normal.dispose);
    expect(normal.routeInformationProvider.value.uri.path, AppTab.music.path);
  });

  test('PlatformPermissionsPort delegates to the channel', () async {
    TestWidgetsFlutterBinding.ensureInitialized();
    const channel = MethodChannel('test/permissions');
    final calls = <MethodCall>[];
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(channel, (call) async {
      calls.add(call);
      return switch (call.method) {
        'status' || 'request' => {'audio': 'granted', 'notifications': 'denied', 'manageAllFiles': 'notApplicable'},
        _ => true,
      };
    });
    final port = PlatformPermissionsPort(StoragePermissions(channel: channel));
    expect((await port.status()).canScan, isTrue);
    expect((await port.request(notifications: true)).notifications, PermissionState.denied);
    expect(await port.openManageAllFilesSettings(), isTrue);
    expect(await port.openAppSettings(), isTrue);
    expect(calls.map((c) => c.method), ['status', 'request', 'openManageAllFilesSettings', 'openAppSettings']);
    expect(calls[1].arguments, {'notifications': true});
  });
}
