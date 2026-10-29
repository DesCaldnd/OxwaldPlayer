import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:oxwald_app/features/updates/update_checker.dart';

class FakeHttp implements HttpGetPort {
  FakeHttp(this.res);
  HttpResult? res;
  Object? error;
  int calls = 0;
  Map<String, String>? lastHeaders;
  @override
  Future<HttpResult> get(Uri url, {Map<String, String> headers = const {}}) async {
    calls++;
    lastHeaders = headers;
    if (error != null) throw error!;
    return res!;
  }
}

String release({String tag = 'v1.3.0', List<String>? names}) => jsonEncode({
  'tag_name': tag,
  'body': 'notes',
  'assets': [
    for (final n in names ?? ['app-release.apk', 'app-arm64-v8a-release.apk', 'app-armeabi-v7a-release.apk', 'x.aab'])
      {'name': n, 'browser_download_url': 'https://x/$n', 'size': n.length},
  ],
});

void main() {
  var t = DateTime(2026, 1, 1);
  UpdateChecker make(FakeHttp h, {String cur = '1.2.0', List<String> abis = const ['arm64-v8a'], MemoryUpdateKv? kv}) =>
      UpdateChecker(http: h, kv: kv ?? MemoryUpdateKv(), currentVersion: cur, abis: abis, now: () => t);

  test('semver parse/compare', () {
    expect(SemVer.tryParse('v1.2.3+4').toString(), '1.2.3');
    expect(SemVer.tryParse('2').toString(), '2.0.0');
    expect(SemVer.tryParse('abc'), isNull);
    expect(SemVer.tryParse('1.10.0')!.compareTo(SemVer.tryParse('1.9.9')!), greaterThan(0));
    expect(SemVer.tryParse('2.0.0')!.compareTo(SemVer.tryParse('1.9.9')!), greaterThan(0));
    expect(SemVer.tryParse('1.0.1')!.compareTo(SemVer.tryParse('1.0.0')!), greaterThan(0));
    expect(SemVer.tryParse('1.0.0')!.compareTo(SemVer.tryParse('1.0.0')!), 0);
  });

  test('available: picks ABI asset, sends headers', () async {
    final h = FakeHttp(HttpResult(200, release()));
    final r = await make(h).check();
    expect(r.status, UpdateCheckStatus.available);
    expect(r.info!.version, '1.3.0');
    expect(r.info!.apkUrl.toString(), 'https://x/app-arm64-v8a-release.apk');
    expect(r.info!.notes, 'notes');
    expect(r.info!.size, greaterThan(0));
    expect(h.lastHeaders!['User-Agent'], 'OxwaldPlayer');
    expect(h.lastHeaders!['Accept'], 'application/vnd.github+json');
    expect(UpdateChecker.defaultFeedUrl().host, 'api.github.com');
  });

  test('ABI fallback order and universal', () async {
    var r = await make(FakeHttp(HttpResult(200, release())), abis: ['x86_64', 'armeabi-v7a']).check();
    expect(r.info!.apkUrl.path, contains('armeabi-v7a'));
    r = await make(FakeHttp(HttpResult(200, release())), abis: ['x86_64']).check();
    expect(r.info!.apkUrl.path, '/app-release.apk');
    r = await make(FakeHttp(HttpResult(200, release(names: ['app-x86_64-release.apk']))), abis: ['arm64-v8a']).check();
    expect(r.status, UpdateCheckStatus.noInfo);
  });

  test('up to date / unparsable current', () async {
    expect((await make(FakeHttp(HttpResult(200, release())), cur: '1.3.0').check()).status, UpdateCheckStatus.upToDate);
    expect((await make(FakeHttp(HttpResult(200, release())), cur: '2.0.0').check()).status, UpdateCheckStatus.upToDate);
    expect((await make(FakeHttp(HttpResult(200, release())), cur: 'dev').check()).status, UpdateCheckStatus.available);
  });

  test('404, errors and bad json are noInfo', () async {
    expect((await make(FakeHttp(const HttpResult(404, '{}'))).check()).status, UpdateCheckStatus.noInfo);
    final h = FakeHttp(null)..error = Exception('offline');
    expect((await make(h).check()).status, UpdateCheckStatus.noInfo);
    for (final b in [
      'nope',
      '[]',
      '{}',
      '{"tag_name":"zzz"}',
      '{"tag_name":"v2.0.0"}',
      '{"tag_name":"v2","assets":[{"name":"a.apk"}]}',
    ]) {
      expect((await make(FakeHttp(HttpResult(200, b))).check()).status, UpdateCheckStatus.noInfo, reason: b);
    }
  });

  test('rate limit 24h, force and disabled', () async {
    final kv = MemoryUpdateKv();
    final h = FakeHttp(const HttpResult(404, ''));
    final c = make(h, kv: kv);
    await c.check();
    expect((await c.check()).status, UpdateCheckStatus.skipped);
    expect(h.calls, 1);
    await c.check(force: true);
    expect(h.calls, 2);
    t = t.add(const Duration(hours: 25));
    await c.check();
    expect(h.calls, 3);
    await c.setDisabled(true);
    expect(await c.disabled, isTrue);
    t = t.add(const Duration(days: 2));
    expect((await c.check()).status, UpdateCheckStatus.skipped);
    await c.setDisabled(false);
    expect(await c.disabled, isFalse);
  });
}
