import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:oxwald_app/bootstrap/app_bootstrap.dart';
import 'package:oxwald_app/features/onboarding/onboarding_ports.dart';
import 'package:oxwald_app/ui/theme/app_theme.dart';

import 'bootstrap/bootstrap_fakes.dart';

/// Boots the real bootstrap (services + provider overrides) over fake platform channels and a temp database.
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

  Future<AppServices> boot(WidgetTester tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    AppServices? services;
    await tester.pumpWidget(
      AppBootstrap(
        start: () async {
          final s = await AppServices.start(
            testFactories(platform: platform, engine: RecordingEngine(), fs: MemoryFileSystem(), db: db),
          );
          await s.settings.set(onboardingDoneSetting, true);
          s.needsOnboarding = false;
          return services = s;
        },
      ),
    );
    // Drift and the channel mocks run in the fake zone: advance time until the splash is gone.
    for (var i = 0; i < 200 && services == null; i++) {
      await tester.pump(const Duration(milliseconds: 20));
    }
    for (var i = 0; i < 20; i++) {
      await tester.pump(const Duration(milliseconds: 50));
    }
    return services!;
  }

  Future<void> shutdown(WidgetTester tester, AppServices s) async {
    await tester.pumpWidget(const SizedBox());
    var done = false;
    s.dispose().whenComplete(() => done = true);
    for (var i = 0; i < 2000 && !done; i++) {
      await tester.pump(const Duration(milliseconds: 20));
    }
    await tester.pump(const Duration(seconds: 30));
  }

  testWidgets('boots into the music tab with dark theme', (tester) async {
    // Unsupported device locale falls back to Russian.
    tester.platformDispatcher.localesTestValue = const [Locale('de')];
    addTearDown(tester.platformDispatcher.clearLocalesTestValue);
    final s = await boot(tester);
    expect(find.text('Музыка'), findsWidgets);
    final context = tester.element(find.text('Книги'));
    expect(Theme.of(context).brightness, Brightness.dark);
    expect(context.tokens.bg, AppColors.bg);
    final materialApp = tester.widget<MaterialApp>(find.byType(MaterialApp));
    expect(materialApp.themeMode, ThemeMode.dark);
    expect(materialApp.theme!.brightness, Brightness.light);
    await shutdown(tester, s);
  });

  testWidgets('English device locale is honoured', (tester) async {
    tester.platformDispatcher.localesTestValue = const [Locale('en', 'US')];
    addTearDown(tester.platformDispatcher.clearLocalesTestValue);
    final s = await boot(tester);
    expect(find.text('Music'), findsWidgets);
    await shutdown(tester, s);
  });
}
