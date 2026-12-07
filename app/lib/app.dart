import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'integration/ecosystem/account_page.dart';
import 'integration/ecosystem/account_providers.dart';
import 'l10n/l10n.dart';
import 'router/app_router.dart';
import 'ui/theme/app_theme.dart';

/// Root widget: router, themes and localization.
class OxwaldApp extends ConsumerWidget {
  const OxwaldApp({
    super.key,
    this.themeMode = ThemeMode.dark,
    this.useDynamicColor = false,
    this.dynamicLightScheme,
    this.dynamicDarkScheme,
    this.locale,
  });

  /// Dark by default (the design is dark-first).
  final ThemeMode themeMode;

  /// Use Material You accent when dynamic schemes are supplied.
  final bool useDynamicColor;
  final ColorScheme? dynamicLightScheme;
  final ColorScheme? dynamicDarkScheme;

  /// Forced locale; `null` follows the device (falls back to Russian).
  final Locale? locale;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final account = ref.watch(playerAccountProvider);
    return MaterialApp.router(
      builder: account == null
          ? null
          : (context, child) => AccountGate(account: account, child: child ?? const SizedBox.shrink()),
      routerConfig: ref.watch(appRouterProvider),
      onGenerateTitle: (context) => context.l10n.appName,
      debugShowCheckedModeBanner: false,
      themeMode: themeMode,
      theme: buildLightTheme(dynamicScheme: dynamicLightScheme, useDynamicColor: useDynamicColor),
      darkTheme: buildDarkTheme(dynamicScheme: dynamicDarkScheme, useDynamicColor: useDynamicColor),
      locale: locale,
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
    );
  }
}
