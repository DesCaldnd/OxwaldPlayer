import 'dart:async';

import 'package:dynamic_color/dynamic_color.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:oxwald_infra/oxwald_infra.dart';

import '../app.dart';
import '../features/onboarding/onboarding_screen.dart';
import '../router/app_router.dart';
import '../ui/theme/app_colors.dart';
import 'app_services.dart';

export 'app_services.dart';

/// Builds the services; [AppServices.start] in production.
typedef ServicesStarter = Future<AppServices> Function();

/// Root widget: a minimal splash while [AppServices] start, then the app with every provider bound.
class AppBootstrap extends StatefulWidget {
  const AppBootstrap({super.key, this.start = AppServices.start});

  final ServicesStarter start;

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
      if (services != null) return OxwaldRoot(services: services);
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
  const OxwaldRoot({super.key, required this.services});

  final AppServices services;

  @override
  State<OxwaldRoot> createState() => _OxwaldRootState();
}

class _OxwaldRootState extends State<OxwaldRoot> {
  late final ProviderContainer _container = ProviderContainer(overrides: widget.services.overrides);
  late final AppLifecycleListener _lifecycle;

  @override
  void initState() {
    super.initState();
    if (widget.services.needsOnboarding) _container.read(appRouterProvider).go(OnboardingScreen.location);
    _lifecycle = AppLifecycleListener(
      onPause: () => unawaited(widget.services.flush()),
      onDetach: () => unawaited(widget.services.dispose()),
    );
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    _container.dispose();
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
