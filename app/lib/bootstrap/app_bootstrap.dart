import 'dart:async';

import 'package:dynamic_color/dynamic_color.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:oxwald_infra/oxwald_infra.dart';

import '../app.dart';
import '../features/equalizer/eq_providers.dart';
import '../features/onboarding/onboarding_screen.dart';
import '../features/player/background/mood_providers.dart';
import '../features/settings/settings_ports.dart';
import '../features/updates/update_checker.dart' show UpdateCheckStatus;
import '../features/updates/update_providers.dart';
import '../integration/ecosystem/account_providers.dart';
import '../integration/ecosystem/pass_account.dart';
import '../integration/ecosystem/player_activity.dart';
import '../integration/ecosystem/player_pulse.dart';
import '../integration/ecosystem/player_sync.dart';
import '../integration/ecosystem/player_updates.dart';
import '../integration/ecosystem/sync_data.dart';
import '../l10n/l10n.dart';
import '../integration/ui_callbacks/ui_callbacks.dart' show rootNavigatorKeyProvider;
import '../integration/ecosystem_intents/player_integration.dart';
import '../router/app_router.dart';
import '../ui/theme/app_colors.dart';
import 'app_services.dart';
import 'feature_wiring.dart';

export 'app_services.dart';

/// Builds the services; [AppServices.start] in production.
typedef ServicesStarter = Future<AppServices> Function();

/// Root widget: a minimal splash while [AppServices] start, then the app with every provider bound.
class AppBootstrap extends StatefulWidget {
  const AppBootstrap({super.key, this.start = AppServices.start, this.requireAccount = false});

  final ServicesStarter start;
  final bool requireAccount;

  @override
  State<AppBootstrap> createState() => _AppBootstrapState();
}

class _AppBootstrapState extends State<AppBootstrap> {
  late Future<AppServices> _services = widget.start();

  void _retry() => setState(() {
    _services = widget.start();
  });

  @override
  Widget build(BuildContext context) => FutureBuilder<AppServices>(
    future: _services,
    builder: (context, snap) {
      final services = snap.data;
      if (services != null) return OxwaldRoot(services: services, requireAccount: widget.requireAccount);
      final failed = snap.connectionState == ConnectionState.done && snap.hasError;
      return BootSplash(error: failed ? snap.error : null, onRetry: failed ? _retry : null);
    },
  );
}

/// Dark splash (matches the launch theme): app name and a spinner, or the startup error.
class BootSplash extends StatelessWidget {
  const BootSplash({super.key, this.error, this.onRetry});

  final Object? error;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) => MaterialApp(
    debugShowCheckedModeBanner: false,
    theme: ThemeData(brightness: Brightness.dark, scaffoldBackgroundColor: AppColors.bg),
    home: Scaffold(
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text('OxwaldPlayer', style: TextStyle(fontSize: 22, fontWeight: FontWeight.w600)),
              const SizedBox(height: 24),
              if (error == null)
                const SizedBox.square(dimension: 28, child: CircularProgressIndicator(strokeWidth: 2.5))
              else ...[
                Text('$error', textAlign: TextAlign.center),
                const SizedBox(height: 16),
                if (onRetry != null) TextButton(onPressed: onRetry, child: const Text('Retry')),
              ],
            ],
          ),
        ),
      ),
    ),
  );
}

/// The app over started [services]: provider overrides, first-launch onboarding, lifecycle hooks.
class OxwaldRoot extends StatefulWidget {
  const OxwaldRoot({super.key, required this.services, this.requireAccount = false});

  final AppServices services;
  final bool requireAccount;

  @override
  State<OxwaldRoot> createState() => _OxwaldRootState();
}

class _OxwaldRootState extends State<OxwaldRoot> {
  late final PlayerAccount? _account = widget.requireAccount ? PlayerAccount() : null;
  late final PlayerSyncController? _sync = _account == null
      ? null
      : PlayerSyncController(account: _account, engine: PlayerSyncEngine(PlayerSyncStore(widget.services.db)));
  late final ProviderContainer _container = ProviderContainer(
    overrides: [
      ...widget.services.overrides,
      playerAccountProvider.overrideWithValue(_account),
      playerSyncProvider.overrideWithValue(_sync),
      if (_account case final account?)
        playerUpdatesProvider.overrideWith((ref) => PlayerUpdates(account, ref.read(updateKvProvider))),
      settingsCallbacksProvider.overrideWithValue(SettingsCallbacks(onCheckUpdates: _checkUpdates)),
    ],
  );
  late final AppLifecycleListener _lifecycle;
  PlayerPulse? _pulse;
  PlayerActivity? _activity;
  bool _wasOnline = false;
  final _subs = <StreamSubscription<Object?>>[];
  MoodBinding? _mood;
  PlayerIntegrationBinding? _integration;

  @override
  void initState() {
    super.initState();
    final s = widget.services;
    if (s.needsOnboarding) _container.read(appRouterProvider).go(OnboardingScreen.location);
    _bindMoodBackground(s);
    try {
      _container.read(equalizerControllerProvider); // attaches the equalizer to the audio session
    } catch (e) {
      debugPrint('Equalizer: $e');
    }
    final account = _account;
    if (account != null) {
      s.playback.setAccountPlaybackAllowed(false);
      _pulse = PlayerPulse(account, s.db, s.playback.recordedPlays);
      _activity = PlayerActivity(account, s.db, s.playback, s.bookPlayback, s.settings);
      account.addListener(_authenticationChanged);
      account.setForeground(true);
      _sync?.setForeground(true);
      _subs.add(s.scan.indexed.listen((_) => unawaited(_sync?.synchronize())));
      unawaited(account.restore());
    }
    _integration = PlayerIntegrationBinding(
      account: account,
      db: s.db,
      settings: s.settings,
      scan: s.scan,
      playback: s.playback,
      navigate: (location) => _container.read(appRouterProvider).go(location),
      confirm: _confirmIntegrationAction,
    )..start();
    _lifecycle = AppLifecycleListener(
      onResume: () {
        account?.setForeground(true);
        _sync?.setForeground(true);
      },
      onPause: () {
        account?.setForeground(false);
        _sync?.setForeground(false);
        unawaited(widget.services.flush().then((_) => _sync?.synchronize()));
      },
    );
  }

  void _authenticationChanged() {
    final account = _account!;
    widget.services.playback.setAccountPlaybackAllowed(account.isAuthenticated);
    if (account.isOnline != _wasOnline) {
      _wasOnline = account.isOnline;
      _container.invalidate(availableUpdateProvider);
    }
  }

  Future<bool> _confirmIntegrationAction(PlayerIntegrationPrompt prompt, String name) async {
    await WidgetsBinding.instance.endOfFrame;
    if (!mounted) return false;
    final context = _container.read(rootNavigatorKeyProvider).currentContext;
    if (context == null || !context.mounted) return false;
    final russian = Localizations.localeOf(context).languageCode == 'ru';
    final title = switch (prompt) {
      PlayerIntegrationPrompt.play => russian ? 'Воспроизвести аудио?' : 'Play audio?',
      PlayerIntegrationPrompt.importDirectory => russian ? 'Импортировать папку как аудиокнигу?' : 'Import as audiobook?',
      PlayerIntegrationPrompt.allowTorrent =>
        russian ? 'Разрешить импорт книг из OxwaldTorrent?' : 'Allow audiobook imports from OxwaldTorrent?',
    };
    final labels = MaterialLocalizations.of(context);
    return await showDialog<bool>(
          context: context,
          builder: (context) => AlertDialog(
            title: Text(title),
            content: name.isEmpty ? null : Text(name),
            actions: [
              TextButton(onPressed: () => Navigator.pop(context, false), child: Text(labels.cancelButtonLabel)),
              TextButton(onPressed: () => Navigator.pop(context, true), child: Text(labels.okButtonLabel)),
            ],
          ),
        ) ??
        false;
  }

  void _bindMoodBackground(AppServices s) {
    var enabled = AppSettings.dynamicBackground.defaultValue;
    var intensity = AppSettings.backgroundIntensity.defaultValue;
    void push() => _container
        .read(moodBackgroundSettingsProvider.notifier)
        .set(MoodBackgroundSettings(enabled: enabled, intensity: intensity.clamp(0.0, 1.0)));
    _subs
      ..add(
        s.settings.watch(AppSettings.dynamicBackground).listen((v) {
          enabled = v;
          push();
        }, onError: (Object _) {}),
      )
      ..add(
        s.settings.watch(AppSettings.backgroundIntensity).listen((v) {
          intensity = v;
          push();
        }, onError: (Object _) {}),
      );
    _mood = MoodBinding(
      db: s.db,
      snapshots: s.playback.snapshots,
      sink: (input) => _container.read(moodInputProvider.notifier).set(input),
      extractCover: s.platform.extractCover,
    );
  }

  /// Settings «Проверить обновления»: forced check, result as a snack bar (download action when available).
  Future<void> _checkUpdates() async {
    final result = await _container.read(manualUpdateCheckProvider)();
    final ctx = _container.read(rootNavigatorKeyProvider).currentContext;
    if (ctx == null || !ctx.mounted) return;
    final messenger = ScaffoldMessenger.maybeOf(ctx);
    final info = result.info;
    final l = ctx.l10n;
    final text = switch (result.status) {
      UpdateCheckStatus.available when info != null => l.updateSnackAvailable(info.version),
      UpdateCheckStatus.upToDate => l.updateSnackUpToDate,
      _ => l.updateSnackFailed,
    };
    messenger?.showSnackBar(
      SnackBar(
        content: Text(text),
        action: info == null
            ? null
            : SnackBarAction(
                label: l.updateDownload,
                onPressed: () => unawaited(_container.read(installUpdateProvider)(info.apkUrl)),
              ),
      ),
    );
  }

  @override
  void dispose() {
    for (final s in _subs) {
      unawaited(s.cancel());
    }
    unawaited(_mood?.dispose());
    _integration?.dispose();
    _lifecycle.dispose();
    _pulse?.dispose();
    unawaited(_activity?.dispose());
    _sync?.dispose();
    _account?.removeListener(_authenticationChanged);
    _account?.dispose();
    _container.dispose();
    // An Android activity can detach while the cached Flutter engine still owns this root.
    unawaited(widget.services.dispose());
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => UncontrolledProviderScope(
    container: _container,
    child: SettingsThemedApp(settings: widget.services.settings),
  );
}

/// [OxwaldApp] following the appearance settings live: theme mode, Material You, locale.
class SettingsThemedApp extends StatefulWidget {
  const SettingsThemedApp({super.key, required this.settings});

  final AppSettings settings;

  @override
  State<SettingsThemedApp> createState() => _SettingsThemedAppState();
}

class _SettingsThemedAppState extends State<SettingsThemedApp> {
  final _subs = <StreamSubscription<Object?>>[];
  AppThemeMode _theme = AppSettings.themeMode.defaultValue;
  bool _materialYou = AppSettings.materialYou.defaultValue;
  String _locale = AppSettings.locale.defaultValue;

  @override
  void initState() {
    super.initState();
    final s = widget.settings;
    _subs
      ..add(s.watch(AppSettings.themeMode).listen((v) => setState(() => _theme = v), onError: (Object _) {}))
      ..add(s.watch(AppSettings.materialYou).listen((v) => setState(() => _materialYou = v), onError: (Object _) {}))
      ..add(s.watch(AppSettings.locale).listen((v) => setState(() => _locale = v), onError: (Object _) {}));
  }

  @override
  void dispose() {
    for (final s in _subs) {
      s.cancel();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => DynamicColorBuilder(
    builder: (light, dark) => OxwaldApp(
      themeMode: themeModeOf(_theme),
      useDynamicColor: _materialYou && (light != null || dark != null),
      dynamicLightScheme: _materialYou ? light : null,
      dynamicDarkScheme: _materialYou ? dark : null,
      locale: localeOf(_locale),
    ),
  );
}

ThemeMode themeModeOf(AppThemeMode m) => switch (m) {
  AppThemeMode.system => ThemeMode.system,
  AppThemeMode.light => ThemeMode.light,
  AppThemeMode.dark => ThemeMode.dark,
};

/// `system` (or empty) follows the device; otherwise a BCP-47 tag such as `ru` / `en-US`.
Locale? localeOf(String tag) {
  if (tag.isEmpty || tag == 'system') return null;
  final parts = tag.split(RegExp('[-_]'));
  return Locale(parts.first, parts.length > 1 ? parts[1] : null);
}
