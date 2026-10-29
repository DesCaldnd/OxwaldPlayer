import 'dart:async';
import 'dart:io';

import 'package:oxwald_data/oxwald_data.dart';
import 'package:oxwald_infra/oxwald_infra.dart';
import 'package:oxwald_platform/oxwald_platform.dart';

import '../domain/lyrics.dart';
import '../features/lyrics/data/io_ports.dart';
import '../features/lyrics/logic/lyrics_service.dart';

/// Negative-cache store for [LyricsService] in the `settings` table (`lyrics.cache.*`).
class SettingsLyricsKv implements LyricsKv {
  SettingsLyricsKv(this._db);

  final OxwaldDatabase _db;
  static const prefix = 'lyrics.cache.';

  @override
  Future<String?> get(String key) => _db.settingsDao.getString('$prefix$key');

  @override
  Future<void> set(String key, String value) => _db.settingsDao.setString('$prefix$key', value);
}

/// Network reachability: a DNS lookup of [host] within [timeout].
Future<bool> dnsReachable({String host = 'lrclib.net', Duration timeout = const Duration(seconds: 3)}) async {
  try {
    final r = await InternetAddress.lookup(host).timeout(timeout);
    return r.isNotEmpty && r.first.rawAddress.isNotEmpty;
  } catch (_) {
    return false;
  }
}

/// Wi-Fi heuristic without a connectivity plugin: an up `wlan*` interface with an address.
Future<bool> onWifiInterface() async {
  try {
    final list = await NetworkInterface.list();
    return list.any((i) => i.name.startsWith('wlan') && i.addresses.isNotEmpty);
  } catch (_) {
    return false;
  }
}

/// [LyricsService] (embedded tags → sidecar `.lrc` → LRCLIB) bound to the platform tag reader and settings.
LyricsRepository buildLyricsRepository({
  required OxwaldDatabase db,
  required AppSettings settings,
  TagReaderPlatform? tags,
  LyricsFiles files = const IoLyricsFiles(),
  HttpGetPort http = const IoHttpGet(),
  Future<bool> Function() isOnline = dnsReachable,
  Future<bool> Function() onWifi = onWifiInterface,
}) => LyricsService(
  embedded: (path) async {
    if (tags == null) return null;
    final r = await tags.readFull(path);
    return (lyrics: r.lyrics, synced: r.lyricsSynced);
  },
  files: files,
  http: http,
  isOnline: isOnline,
  autoOnWifi: () async => await settings.get(AppSettings.autoLyricsOnWifi) && await onWifi(),
  kv: SettingsLyricsKv(db),
);
