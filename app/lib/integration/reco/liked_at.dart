import 'dart:convert';

import 'package:oxwald_core/oxwald_core.dart';
import 'package:oxwald_data/oxwald_data.dart';
import 'package:oxwald_infra/oxwald_infra.dart' show PlaylistService;

/// Like times (track id → ms) kept by `PlaylistService` in settings under [key]. The recommender decays likes by age
/// (taste vector), so every like needs a time, whichever screen set the rating.
class LikedAtStore {
  const LikedAtStore(this.db);

  /// Same row `PlaylistService.rate` writes and the «Понравившиеся» autoplaylist reads.
  static const key = PlaylistService.likedAtKey;

  final OxwaldDatabase db;

  Future<Map<int, int>> load() async {
    final raw = await db.settingsDao.getString(key);
    if (raw == null) return {};
    try {
      final m = jsonDecode(raw) as Map<String, Object?>;
      return {
        for (final e in m.entries)
          if ((int.tryParse(e.key), e.value) case (final id?, final int at)) id: at,
      };
    } catch (_) {
      return {};
    }
  }

  /// Aligns the stored times with the current ratings: an unseen like gets the current time, entries of tracks that
  /// are no longer liked go. Writes only on change. Returns the up-to-date map.
  Future<Map<int, int>> sync({Map<int, Rating>? ratings}) async {
    final now = db.clock.nowMs();
    final r =
        ratings ??
        {
          for (final s in await db.statsDao.allStats())
            if (s.rating != Rating.none) s.trackId: s.rating,
        };
    final map = await load();
    var changed = false;
    for (final e in r.entries) {
      if (e.value == Rating.like && !map.containsKey(e.key)) {
        map[e.key] = now;
        changed = true;
      }
    }
    final before = map.length;
    map.removeWhere((id, _) => r[id] != Rating.like);
    if (changed || map.length != before) {
      await db.settingsDao.setString(key, jsonEncode({for (final e in map.entries) '${e.key}': e.value}));
    }
    return map;
  }
}
