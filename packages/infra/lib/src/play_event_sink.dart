import 'package:oxwald_core/oxwald_core.dart';
import 'package:oxwald_data/oxwald_data.dart';
import 'package:oxwald_player/oxwald_player.dart';

/// [PlayEventSink] writing to `play_event` (+ `track_stats`) via
/// [PlayEventsDao.insert].
///
/// Events of a track that no longer exists (deleted while playing) and
/// duplicates of an already stored event id are dropped silently.
class DbPlayEventSink implements PlayEventSink {
  DbPlayEventSink(this.db);

  final OxwaldDatabase db;

  @override
  Future<void> add(PlayEvent event) async {
    if (await db.tracksDao.byId(event.trackId) == null) return;
    if (await db.playEventsDao.byId(event.id) != null) return;
    await db.playEventsDao.insert(event);
  }
}
