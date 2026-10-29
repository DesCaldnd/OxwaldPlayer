import 'package:flutter/material.dart';
import 'package:oxwald_app/l10n/l10n.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:oxwald_app/features/updates/update_banner.dart';
import 'package:oxwald_app/features/updates/update_checker.dart';
import 'package:oxwald_app/features/updates/update_providers.dart';

class _Http implements HttpGetPort {
  _Http(this.res);
  final HttpResult res;
  @override
  Future<HttpResult> get(Uri url, {Map<String, String> headers = const {}}) async => res;
}

const _json =
    '{"tag_name":"v1.3.0","body":"n","assets":[{"name":"app-arm64-v8a-release.apk",'
    '"browser_download_url":"https://x/a.apk","size":5}]}';

Widget app(HttpResult r, List<Uri> opened, {String cur = '1.0.0', bool custom = false}) => ProviderScope(
  overrides: [
    updateHttpProvider.overrideWithValue(_Http(r)),
    currentVersionProvider.overrideWithValue(cur),
    urlOpenerProvider.overrideWithValue((u) async {
      opened.add(u);
      return true;
    }),
  ],
  child: MaterialApp(
    locale: const Locale('ru'),
    localizationsDelegates: AppLocalizations.localizationsDelegates,
    supportedLocales: AppLocalizations.supportedLocales,
    home: Scaffold(
      body: custom ? const UpdateBanner(titleBuilder: _t, actionLabel: 'Get') : const UpdateBanner(),
    ),
  ),
);

String _t(String v) => 'New $v';

void main() {
  testWidgets('shows banner, opens url, dismisses', (tester) async {
    final opened = <Uri>[];
    await tester.pumpWidget(app(const HttpResult(200, _json), opened));
    await tester.pumpAndSettle();
    expect(find.text('Доступна версия 1.3.0 — скачать'), findsOneWidget);
    await tester.tap(find.text('Скачать'));
    expect(opened.single.toString(), 'https://x/a.apk');
    await tester.tap(find.byIcon(Icons.close));
    await tester.pump();
    expect(find.byType(UpdateBannerView), findsNothing);
  });

  testWidgets('custom strings', (tester) async {
    await tester.pumpWidget(app(const HttpResult(200, _json), [], custom: true));
    await tester.pumpAndSettle();
    expect(find.text('New 1.3.0'), findsOneWidget);
    expect(find.text('Get'), findsOneWidget);
  });

  testWidgets('hidden on 404 and when up to date', (tester) async {
    await tester.pumpWidget(app(const HttpResult(404, ''), []));
    await tester.pumpAndSettle();
    expect(find.byType(UpdateBannerView), findsNothing);
    await tester.pumpWidget(app(const HttpResult(200, _json), [], cur: '1.3.0'));
    await tester.pumpAndSettle();
    expect(find.byType(UpdateBannerView), findsNothing);
  });

  testWidgets('manual check ignores rate limit', (tester) async {
    final c = ProviderContainer(overrides: [updateHttpProvider.overrideWithValue(_Http(const HttpResult(200, _json)))]);
    addTearDown(c.dispose);
    expect((await c.read(manualUpdateCheckProvider)()).status, UpdateCheckStatus.available);
    expect((await c.read(manualUpdateCheckProvider)()).status, UpdateCheckStatus.available);
    expect(await c.read(urlOpenerProvider)(Uri.parse('https://x')), isFalse);
    expect(c.read(deviceAbisProvider), isNotEmpty);
  });
}
