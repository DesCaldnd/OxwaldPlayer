import 'dart:convert';

/// Minimal HTTP GET abstraction (the only network use in the app, spec §13.7/§14.1).
abstract interface class HttpGetPort {
  Future<HttpResult> get(Uri url, {Map<String, String> headers});
}

class HttpResult {
  const HttpResult(this.status, this.body);
  final int status;
  final String body;
}

/// Tiny string key-value store used for the 24 h rate limit and the "disabled" flag.
abstract interface class UpdateKvPort {
  Future<String?> read(String key);
  Future<void> write(String key, String value);
}

class MemoryUpdateKv implements UpdateKvPort {
  final Map<String, String> data = {};
  @override
  Future<String?> read(String key) async => data[key];
  @override
  Future<void> write(String key, String value) async => data[key] = value;
}

/// Opens an external URL (wired to url_launcher by the integration layer).
typedef UrlOpener = Future<bool> Function(Uri url);

class UpdateInfo {
  const UpdateInfo({required this.version, required this.notes, required this.apkUrl, required this.size});
  final String version;
  final String notes;
  final Uri apkUrl;
  final int size;
}

/// Parsed `X.Y.Z` triple; a leading `v` and any `+build`/`-pre` suffix are ignored.
class SemVer implements Comparable<SemVer> {
  const SemVer(this.major, this.minor, this.patch);
  final int major, minor, patch;

  static final _re = RegExp(r'^[vV]?(\d+)(?:\.(\d+))?(?:\.(\d+))?');

  static SemVer? tryParse(String s) {
    final m = _re.firstMatch(s.trim());
    if (m == null) return null;
    return SemVer(int.parse(m[1]!), int.parse(m[2] ?? '0'), int.parse(m[3] ?? '0'));
  }

  @override
  int compareTo(SemVer o) {
    if (major != o.major) return major.compareTo(o.major);
    if (minor != o.minor) return minor.compareTo(o.minor);
    return patch.compareTo(o.patch);
  }

  @override
  String toString() => '$major.$minor.$patch';
}

enum UpdateCheckStatus { available, upToDate, noInfo, skipped }

class UpdateCheckResult {
  const UpdateCheckResult(this.status, [this.info]);
  final UpdateCheckStatus status;
  final UpdateInfo? info;
}

/// Checks GitHub Releases for a newer version.
///
/// The repository is private, so unauthenticated requests get 404; that (and any network/parse failure) is
/// reported as [UpdateCheckStatus.noInfo], never as an error. A public mirror of the release JSON can be used
/// via `--dart-define=UPDATE_FEED_URL=...` (see [defaultFeedUrl]).
class UpdateChecker {
  UpdateChecker({
    required this.http,
    required this.kv,
    required this.currentVersion,
    required this.abis,
    DateTime Function()? now,
    Uri? feed,
    this.minInterval = const Duration(hours: 24),
  }) : _now = now ?? DateTime.now,
       feed = feed ?? defaultFeedUrl();

  static const _githubFeed = 'https://api.github.com/repos/DesCaldnd/OxwaldPlayer/releases/latest';
  static const _override = String.fromEnvironment('UPDATE_FEED_URL');
  static const lastCheckKey = 'updates.lastCheckMs';
  static const disabledKey = 'updates.disabled';

  static Uri defaultFeedUrl() => Uri.parse(_override.isEmpty ? _githubFeed : _override);

  final HttpGetPort http;
  final UpdateKvPort kv;
  final String currentVersion;

  /// Device ABIs in preference order, e.g. `['arm64-v8a', 'armeabi-v7a']`.
  final List<String> abis;
  final DateTime Function() _now;
  final Uri feed;
  final Duration minInterval;

  Future<bool> get disabled async => (await kv.read(disabledKey)) == '1';
  Future<void> setDisabled(bool v) => kv.write(disabledKey, v ? '1' : '0');

  /// [force] ignores the 24 h limit (manual "Check for updates"); the disabled flag is still honoured
  /// unless [force] is set, since a manual check is an explicit user action.
  Future<UpdateCheckResult> check({bool force = false}) async {
    if (!force) {
      if (await disabled) return const UpdateCheckResult(UpdateCheckStatus.skipped);
      final last = int.tryParse(await kv.read(lastCheckKey) ?? '');
      if (last != null && _now().millisecondsSinceEpoch - last < minInterval.inMilliseconds) {
        return const UpdateCheckResult(UpdateCheckStatus.skipped);
      }
    }
    await kv.write(lastCheckKey, _now().millisecondsSinceEpoch.toString());
    final HttpResult res;
    try {
      res = await http.get(
        feed,
        headers: const {'Accept': 'application/vnd.github+json', 'User-Agent': 'OxwaldPlayer'},
      );
    } catch (_) {
      return const UpdateCheckResult(UpdateCheckStatus.noInfo);
    }
    if (res.status != 200) return const UpdateCheckResult(UpdateCheckStatus.noInfo);
    final info = parse(res.body);
    if (info == null) return const UpdateCheckResult(UpdateCheckStatus.noInfo);
    final cur = SemVer.tryParse(currentVersion);
    final latest = SemVer.tryParse(info.version)!;
    if (cur != null && latest.compareTo(cur) <= 0) return const UpdateCheckResult(UpdateCheckStatus.upToDate);
    return UpdateCheckResult(UpdateCheckStatus.available, info);
  }

  /// Parses a GitHub release JSON; null when it has no usable tag or APK.
  UpdateInfo? parse(String body) {
    try {
      final j = jsonDecode(body);
      if (j is! Map) return null;
      final tag = j['tag_name'];
      if (tag is! String) return null;
      final v = SemVer.tryParse(tag);
      if (v == null) return null;
      final assets = [
        for (final a in (j['assets'] as List? ?? const []))
          if (a is Map && a['name'] is String && (a['name'] as String).endsWith('.apk')) a,
      ];
      Map? pick;
      for (final abi in abis) {
        pick = assets.where((a) => (a['name'] as String).contains(abi)).firstOrNull;
        if (pick != null) break;
      }
      pick ??= assets.where((a) => !_abiNames.any((n) => (a['name'] as String).contains(n))).firstOrNull;
      final url = pick?['browser_download_url'];
      if (pick == null || url is! String) return null;
      return UpdateInfo(
        version: v.toString(),
        notes: (j['body'] as String?) ?? '',
        apkUrl: Uri.parse(url),
        size: (pick['size'] as num?)?.toInt() ?? 0,
      );
    } catch (_) {
      return null;
    }
  }

  static const _abiNames = ['arm64-v8a', 'armeabi-v7a', 'x86_64', 'x86'];
}
