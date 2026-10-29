import 'package:oxwald_core/oxwald_core.dart';

const min = 60 * 1000;

Track track(
  int id,
  String path, {
  int durationMs = 4 * min,
  String title = '',
  String genre = '',
  String album = '',
  String artist = '',
  String albumArtist = '',
  TrackKind kind = TrackKind.music,
  bool kindManual = false,
}) => Track(
  id: id,
  path: path,
  size: 1000,
  mtime: 0,
  durationMs: durationMs,
  title: title,
  genre: genre,
  album: album,
  artist: artist,
  albumArtist: albumArtist,
  kind: kind,
  kindManual: kindManual,
  addedAt: 0,
);
