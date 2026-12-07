import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:oxwald_app/domain/providers.dart';
import 'package:oxwald_app/integration/ecosystem/account_page.dart';
import 'package:oxwald_app/integration/ecosystem/pass_account.dart';
import 'package:oxwald_infra/oxwald_infra.dart';

import '../../helpers.dart';
import 'settings_harness.dart';

void main() {
  testWidgets('a failed settings row leaves the Settings screen usable and can be retried', (tester) async {
    final settings = _ReadFailureSettings(AppSettings.scanRoots.key);
    final harness = SettingsHarness(settings: settings);
    await harness.pump(tester, locale: const Locale('en'));

    expect(tester.takeException(), isNull);
    expect(find.byType(ErrorWidget), findsNothing);
    expect(find.text('Settings'), findsOneWidget);
    expect(find.text('Use MediaStore'), findsOneWidget);
    expect(find.text('Could not load this setting'), findsOneWidget);

    settings.fail = false;
    await tester.tap(find.text('Retry'));
    await harness.settle(tester);
    expect(find.text('Could not load this setting'), findsNothing);
    expect(find.text('Folders'), findsOneWidget);
    await harness.dispose(tester);
  });

  testWidgets('account controls stay visible when the activity preference cannot be loaded', (tester) async {
    final settings = _ReadFailureSettings(AppSettings.shareActivityCard.key, throwSynchronously: true);
    final account = PlayerAccount();
    addTearDown(account.dispose);
    final harness = SettingsHarness(settings: settings);
    await pumpApp(
      tester,
      ProviderScope(
        overrides: [appSettingsProvider.overrideWithValue(settings)],
        child: PlayerAccountPage(account: account),
      ),
      locale: const Locale('en'),
      wrapInScaffold: false,
    );
    await harness.settle(tester);

    expect(tester.takeException(), isNull);
    expect(find.byType(ErrorWidget), findsNothing);
    expect(find.text('OxwaldPass account'), findsOneWidget);
    expect(find.text('Sign out'), findsOneWidget);
    expect(find.text('Could not load this setting'), findsOneWidget);

    settings.fail = false;
    await tester.tap(find.text('Retry'));
    await harness.settle(tester);
    expect(find.text('Continue on OxwaldPass'), findsOneWidget);
    expect(find.text('Could not load this setting'), findsNothing);
    await harness.dispose(tester);
  });
}

class _ReadFailureSettings extends AppSettings {
  _ReadFailureSettings(this._readKey, {this.throwSynchronously = false}) : super(memorySettings().db);

  final String _readKey;
  final bool throwSynchronously;
  bool fail = true;

  @override
  Stream<T> watch<T>(Setting<T> setting) {
    if (fail && setting.key == _readKey) {
      final error = StateError('settings read failed');
      if (throwSynchronously) throw error;
      return Stream<T>.error(error);
    }
    return super.watch(setting);
  }
}
