import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:oxwald_app/integration/ecosystem_intents/player_links.dart';
import 'package:oxwald_core/oxwald_core.dart';

void main() {
  String action(String actionId, Object value) => Uri(
    scheme: 'oxwald-player',
    host: 'action',
    pathSegments: [actionId],
    queryParameters: {'payload': base64UrlEncode(utf8.encode(jsonEncode(value)))},
  ).toString();

  test('book links survive database IDs and a changed listening position', () {
    const first = Book(id: 1, title: 'Война и мир', author: 'Толстой', totalMs: 2000, updatedAt: 0);
    const second = Book(id: 9, title: 'война и мир', author: 'Толстой', totalMs: 2000, updatedAt: 0);
    final link = playerBookLink(first);
    expect(playerBookLink(second.copyWith(positionMs: 300)), link);
    expect(parsePlayerLink(link.toString()), (kind: PlayerLinkKind.openBook, value: link.pathSegments.last));
  });

  test('track link follows audio hash across renamed files, tags and local IDs', () {
    const first = Track(
      id: 2,
      path: '/first/audio.mp3',
      size: 2000,
      mtime: 1,
      durationMs: 200000,
      title: 'Song',
      headHash: 'abcdefg',
      addedAt: 1,
    );
    final link = playerTrackLink(first);
    expect(playerTrackLink(first.copyWith(id: 3, path: '/second/renamed.mp3', title: 'Custom name')), link);
    expect(parsePlayerLink(link.toString())?.kind, PlayerLinkKind.openTrack);
  });

  test('decodes OxwaldIntents directory and file actions', () {
    const folder = '/storage/emulated/0/Download/OxwaldTorrent/Большая книга';
    final delivery = parsePlayerLink(action('player.import_audio_dir', {'path': folder}));
    expect(delivery, (kind: PlayerLinkKind.importAudioDirectory, value: folder));
    final uri = Uri.file('$folder/Chapter.mp3').toString();
    expect(parsePlayerLink(action('player.play_uri', {'uri': uri})), (kind: PlayerLinkKind.playFile, value: uri));
    expect(localPath(uri), '$folder/Chapter.mp3');
  });

  test('rejects remote sources, malformed payloads and unrelated actions', () {
    for (final uri in ['https://example.test/a.mp3', 'file://example.test/a.mp3', 'content://other/a.mp3', 'a.mp3']) {
      expect(parsePlayerLink(action('player.play_uri', {'uri': uri})), isNull, reason: uri);
    }
    expect(
      parsePlayerLink(
        action('player.play_uri', [
          {'uri': '/a.mp3'},
        ]),
      ),
      isNull,
    );
    expect(parsePlayerLink(action('other.import', {'path': '/folder'})), isNull);
    expect(parsePlayerLink('oxwald-player://action/player.play_uri?payload=%3F'), isNull);
    expect(parsePlayerLink('https://open/book/2'), isNull);
  });
}
