import 'package:oxwald_core/oxwald_core.dart';

Track t(
  int id,
  String path, {
  String title = '',
  String artist = '',
  String albumArtist = '',
  String album = '',
  int durationMs = 200000,
  String? coverRef,
  TrackKind kind = TrackKind.music,
  bool hidden = false,
  int addedAt = 0,
}) => Track(
  id: id,
  path: path,
  size: 1,
  mtime: 1,
  durationMs: durationMs,
  title: title,
  artist: artist,
  albumArtist: albumArtist,
  album: album,
  coverRef: coverRef,
  kind: kind,
  hidden: hidden,
  addedAt: addedAt,
);
