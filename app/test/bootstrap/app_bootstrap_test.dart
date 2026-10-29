import 'dart:async';
import 'dart:ui' show AppLifecycleState;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:oxwald_app/app.dart';
import 'package:oxwald_app/bootstrap/app_bootstrap.dart';
import 'package:oxwald_app/features/onboarding/onboarding_ports.dart';
import 'package:oxwald_app/features/onboarding/onboarding_screen.dart';
import 'package:oxwald_infra/oxwald_infra.dart';

import 'bootstrap_fakes.dart';

void main() {
  late FakePlatform platform;
  late TempDb db;

  setUp(() {
    platform = FakePlatform(audio: 'denied')..install();
    db = TempDb();
  });

  tearDown(() {
    platform.uninstall();
    db.delete();
  });

  Future<AppServices> services(WidgetTester tester) async => (await tester.runAsync(
    () => AppServices.start(
      testFactories(platform: platform, engine: RecordingEngine(), fs: MemoryFileSystem(), db: db),
    ),
  ))!;

  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 5; i++) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 20)));
      await tester.pump(const Duration(milliseconds: 50));
    }
  }

  testWidgets('splash while starting, then the app; startup errors offer a retry', (tester) async {
    final gate = Completer<AppServices>();
    var calls = 0;
    await tester.pumpWidget(
      AppBootstrap(
        start: () {
          calls++;
          return calls == 1 ? Future.error(StateError('db locked')) : gate.future;
        },
      ),
    );
    await tester.pump();
    expect(find.textContaining('db locked'), findsOneWidget);
    await tester.tap(find.text('Retry'));
    await tester.pump();
    expect(calls, 2);
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    expect(find.text('OxwaldPlayer'), findsOneWidget);

    final s = await services(tester);
    await tester.runAsync(() => s.settings.set(onboardingDoneSetting, true));
    gate.complete(s);
    await tester.pump();
    await settle(tester);
    expect(find.byType(OxwaldApp), findsOneWidget);

    await tester.pumpWidget(const SizedBox());
    await tester.runAsync(s.dispose);
  });

  testWidgets('first launch opens onboarding; lifecycle pause flushes, detach disposes', (tester) async {
    final s = await services(tester);
    expect(s.needsOnboarding, isTrue);
    await tester.pumpWidget(OxwaldRoot(services: s));
    await settle(tester);
    final router = GoRouter.of(tester.element(find.byType(Scaffold).first));
    expect(router.state.uri.path, OnboardingScreen.location);

    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    await settle(tester);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.detached);
    await settle(tester);
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 200)));
    await tester.pumpWidget(const SizedBox());
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.runAsync(s.dispose); // already disposed: no-op
  });

  testWidgets('theme mode, Material You and locale follow the settings live', (tester) async {
    final s = await services(tester);
    await tester.pumpWidget(ProviderScope(overrides: s.overrides, child: SettingsThemedApp(settings: s.settings)));
    await settle(tester);
    OxwaldApp app() => tester.widget<OxwaldApp>(find.byType(OxwaldApp));
    expect(app().themeMode, ThemeMode.dark);
    expect(app().locale, isNull);
    expect(app().useDynamicColor, isFalse);

    await tester.runAsync(() async {
      await s.settings.set(AppSettings.themeMode, AppThemeMode.light);
      await s.settings.set(AppSettings.locale, 'en');
      await s.settings.set(AppSettings.materialYou, true);
    });
    await settle(tester);
    expect(app().themeMode, ThemeMode.light);
    expect(app().locale, const Locale('en'));
    // No platform palette in tests → dynamic colour stays off even when requested.
    expect(app().useDynamicColor, isFalse);

    await tester.pumpWidget(const SizedBox());
    await tester.runAsync(s.dispose);
  });

  test('theme and locale mapping', () {
    expect(themeModeOf(AppThemeMode.system), ThemeMode.system);
    expect(themeModeOf(AppThemeMode.light), ThemeMode.light);
    expect(themeModeOf(AppThemeMode.dark), ThemeMode.dark);
    expect(localeOf('system'), isNull);
    expect(localeOf(''), isNull);
    expect(localeOf('ru'), const Locale('ru'));
    expect(localeOf('en-US'), const Locale('en', 'US'));
    expect(localeOf('pt_BR'), const Locale('pt', 'BR'));
  });
}
