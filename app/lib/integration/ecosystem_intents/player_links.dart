import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:oxwald_core/oxwald_core.dart';
import 'package:oxwald_data/oxwald_data.dart' show normalizeForSearch;

import '../ecosystem/player_identity.dart';

enum PlayerLinkKind { openBook, openTrack, importAudioDirectory, playFile }

typedef PlayerLink = ({PlayerLinkKind kind, String value});

Uri playerBookLink(Book book) => _openLink('book', _stableId('b', [book.title, book.author]));

Uri playerTrackLink(Track track) => _openLink(
  'track',
  _stableId('t', [
    if (track.headHash case final hash? when hash.isNotEmpty) hash else ...[track.artist, track.title, track.album],
    '${track.durationMs}',
  ]),
);

String _stableId(String kind, List<String> identity) =>
    '$kind-${sha256.convert(utf8.encode(jsonEncode(identity.map(normalizeForSearch).toList())))}';

Uri _openLink(String entity, String id) => Uri(scheme: playerUriScheme, host: 'open', pathSegments: [entity, id]);

PlayerLink? parsePlayerLink(String value) {
  if (value.length > 16384) return null;
  final uri = Uri.tryParse(value);
  if (uri == null || uri.scheme != playerUriScheme || uri.userInfo.isNotEmpty || uri.hasPort || uri.hasFragment) {
    return null;
  }
  return switch ((uri.host, uri.pathSegments)) {
    ('open', ['book', final id]) when _bookId.hasMatch(id) => (kind: PlayerLinkKind.openBook, value: id),
    ('open', ['track', final id]) when _trackId.hasMatch(id) => (kind: PlayerLinkKind.openTrack, value: id),
    ('action', ['player.import_audio_dir']) => _actionPayload(uri, PlayerLinkKind.importAudioDirectory),
    ('action', ['player.play_uri']) => _actionPayload(uri, PlayerLinkKind.playFile),
    _ => null,
  };
}

final _bookId = RegExp(r'^(?:b-[0-9a-f]{64}|[1-9][0-9]*)$');
final _trackId = RegExp(r'^(?:t-[0-9a-f]{64}|[1-9][0-9]*)$');

PlayerLink? _actionPayload(Uri uri, PlayerLinkKind kind) {
  final encoded = uri.queryParameters['payload'];
  if (encoded == null || encoded.length > 8192) return null;
  try {
    final payload = jsonDecode(utf8.decode(base64Url.decode(encoded)));
    if (payload is! Map<String, Object?>) return null;
    final path = switch (kind) {
      PlayerLinkKind.importAudioDirectory => payload['path'],
      _ => payload['uri'] ?? payload['path'],
    };
    return path is String && localPath(path) != null ? (kind: kind, value: path) : null;
  } on FormatException {
    return null;
  }
}

String? localPath(String value) {
  if (value.length > 2048) return null;
  final uri = Uri.tryParse(value);
  if (value.startsWith('/') && !value.contains('\u0000')) return value;
  if (uri == null ||
      uri.scheme != 'file' ||
      uri.hasAuthority && uri.host.isNotEmpty ||
      uri.hasQuery ||
      uri.hasFragment) {
    return null;
  }
  try {
    final path = uri.toFilePath(windows: false);
    return path.startsWith('/') && !path.contains('\u0000') ? path : null;
  } on UnsupportedError {
    return null;
  }
}
