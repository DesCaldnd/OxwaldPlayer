// drift is a dependency of oxwald_data (same pub workspace); only the test imports it directly.
// ignore_for_file: depend_on_referenced_packages
import 'dart:async';

import 'package:drift/drift.dart' show DatabaseConnection, driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:oxwald_app/domain/providers.dart';
import 'package:oxwald_app/features/onboarding/onboarding_screen.dart';
import 'package:oxwald_app/features/settings/me_tab_placeholder.dart';
import 'package:oxwald_app/features/settings/settings_screen.dart';
import 'package:oxwald_app/features/settings/settings_widgets.dart' show PushedHeader;
import 'package:oxwald_app/l10n/l10n.dart';
import 'package:oxwald_app/ui/theme/app_theme.dart';
import 'package:oxwald_data/oxwald_data.dart';
import 'package:oxwald_infra/oxwald_infra.dart';
import 'package:oxwald_library/oxwald_library.dart';
import 'package:oxwald_platform/oxwald_platform.dart';

/// [AppSettings] over an in-memory database.
AppSettings memorySettings() {
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
  return AppSettings(OxwaldDatabase(DatabaseConnection(NativeDatabase.memory(), closeStreamsSynchronously: true)));
}

class FakeFolderPicker implements FolderPicker {
  String? next;
  int calls = 0;

  @override
  Future<String?> pickFolder() async {
    calls++;
    return next;
  }
}

class FakeScanController implements ScanController {
  final controller = StreamController<ScanProgress>.broadcast(sync: true);
  Completer<ScanResult>? _pending;
  int rescans = 0;
  ({int tracks, int books}) counts = (tracks: 2190, books: 7);

  void emit(ScanProgress p) => controller.add(p);

  /// Completes the running [rescan].
  void finish([ScanResult result = const ScanResult(mode: ScanMode.full)]) => _pending!.complete(result);

  /// Fails the running [rescan].
  void fail() => _pending!.completeError(StateError('scan failed'));

  @override
  Stream<ScanProgress> get progress => controller.stream;

  @override
  Future<ScanResult> rescan() {
    rescans++;
    // Created here (inside the widget test zone) so completion is delivered by fake-async pumps.
    return (_pending = Completer<ScanResult>()).future;
  }

  @override
  Future<({int tracks, int books})> libraryCounts() async => counts;
}

class FakeAnalysisController implements AnalysisController, AnalysisDiagnostics {
  String? debug = 'Анализ: 120 треков, 1.42 с/трек, ошибок 2';
  String log = '2026-05-01 12:00:00.000 [worker.now] job_start: x';
  int clears = 0;

  @override
  Future<String?> debugLine() async => debug;

  @override
  Future<String> logText() async => log;

  @override
  Future<void> clearLog() async {
    clears++;
    log = '';
  }

  final controller = StreamController<AnalysisProgress>.broadcast(sync: true);
  AnalysisProgress? initial;
  int runs = 0;

  @override
  Stream<AnalysisProgress> watch() async* {
    if (initial != null) yield initial!;
    yield* controller.stream;
  }

  bool failRun = false;

  @override
  Future<void> runNow() async {
    runs++;
    if (failRun) throw StateError('cannot start');
  }
}

class FakePermissions implements PermissionsPort {
  FakePermissions(this.current);

  StoragePermissionStatus current;
  StoragePermissionStatus? afterRequest;
  int requests = 0;
  bool? requestedNotifications;
  int allFilesOpened = 0;
  int appSettingsOpened = 0;

  /// Channel failures (no activity, busy).
  bool statusError = false;

  @override
  Future<StoragePermissionStatus> status() async {
    if (statusError) throw StateError('no channel');
    return current;
  }

  @override
  Future<StoragePermissionStatus> request({bool notifications = false}) async {
    if (statusError) throw StateError('busy');
    requests++;
    requestedNotifications = notifications;
    return current = afterRequest ?? current;
  }

  @override
  Future<bool> openManageAllFilesSettings() async {
    allFilesOpened++;
    return true;
  }

  @override
  Future<bool> openAppSettings() async {
    appSettingsOpened++;
    return true;
  }
}

StoragePermissionStatus perms({
  PermissionState audio = PermissionState.granted,
  PermissionState notifications = PermissionState.granted,
  PermissionState manageAllFiles = PermissionState.denied,
}) => StoragePermissionStatus(audio: audio, notifications: notifications, manageAllFiles: manageAllFiles);

/// Everything a settings / onboarding test needs.
class SettingsHarness {
  SettingsHarness({AppSettings? settings}) : settings = settings ?? memorySettings();

  final AppSettings settings;
  final picker = FakeFolderPicker();
  final scan = FakeScanController();
  final analysis = FakeAnalysisController();
  final permissions = FakePermissions(perms());
  int updateChecks = 0;
  late GoRouter router;

  List<Override> get overrides => [
    appSettingsProvider.overrideWithValue(settings),
    folderPickerProvider.overrideWithValue(picker),
    scanControllerProvider.overrideWithValue(scan),
    analysisControllerProvider.overrideWithValue(analysis),
    permissionsPortProvider.overrideWithValue(permissions),
    settingsCallbacksProvider.overrideWithValue(SettingsCallbacks(onCheckUpdates: () => updateChecks++)),
    appVersionProvider.overrideWithValue('0.1.0'),
  ];

  Future<T> read<T>(WidgetTester tester, Setting<T> s) => settings.get(s);

  Future<void> write<T>(WidgetTester tester, Setting<T> s, T v) async {
    await settings.set(s, v);
    await settle(tester);
  }

  /// Lets drift deliver stream updates and rebuilds.
  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 4; i++) {
      await tester.pump();
    }
    await tester.pump(const Duration(milliseconds: 400));
  }

  Future<void> pump(
    WidgetTester tester, {
    String initial = SettingsScreen.location,
    double textScale = 1,
    Locale locale = const Locale('ru'),
    Size size = const Size(390, 844),
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    router = GoRouter(
      initialLocation: initial,
      routes: [
        GoRoute(
          path: '/music',
          builder: (_, _) => const Scaffold(body: Text('MUSIC')),
        ),
        GoRoute(
          path: '/me',
          builder: (_, _) => const Scaffold(body: Text('ME')),
        ),
        GoRoute(path: '/me-tab', builder: (_, _) => const MeTabPlaceholder()),
        GoRoute(path: SettingsScreen.location, builder: (_, _) => const SettingsScreen()),
        GoRoute(
          path: SettingsScreen.transferLocation,
          builder: (context, _) => Scaffold(
            body: PushedHeader(title: 'TRANSFER', onBack: () => Navigator.of(context).maybePop()),
          ),
        ),
        GoRoute(path: OnboardingScreen.location, builder: (_, _) => const OnboardingScreen()),
      ],
    );
    addTearDown(router.dispose);
    await tester.pumpWidget(
      ProviderScope(
        overrides: overrides,
        child: MaterialApp.router(
          routerConfig: router,
          theme: buildDarkTheme(),
          locale: locale,
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(textScale)),
            child: child!,
          ),
        ),
      ),
    );
    await settle(tester);
  }

  /// Unmounts the tree and closes the database.
  Future<void> dispose(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    await tester.pump();
    unawaited(settings.dispose());
    unawaited(settings.db.close());
    await tester.pump(const Duration(seconds: 1));
  }
}
