import 'package:oxwald_library/oxwald_library.dart';
import 'package:test/test.dart';

import 'helpers.dart';

void main() {
  const root = '/storage/emulated/0';
  final tracks = [
    t(1, '$root/Music/Кино/01.mp3', title: 'Группа крови', artist: 'Кино', durationMs: 285400),
    t(2, '$root/Download/x.flac', title: 'Line\nBreak', albumArtist: 'AA', durationMs: 0),
    t(3, '/sdcard/Music/no-tags.ogg'),
  ];

  test('relative export', () {
    final out = M3uWriter.write(tracks, name: 'Мой\nсписок', exportDir: '$root/Playlists');
    expect(
      out,
      '#EXTM3U\n#PLAYLIST:Мой список\n'
      '#EXTINF:285,Кино - Группа крови\n../Music/Кино/01.mp3\n'
      '#EXTINF:-1,AA - Line Break\n../Download/x.flac\n'
      '#EXTINF:200,no-tags\n../Music/no-tags.ogg\n',
    );
  });

  test('absolute export, no name', () {
    final out = M3uWriter.write(tracks, mode: M3uPathMode.absolute);
    expect(out.split('\n').take(3), ['#EXTM3U', '#EXTINF:285,Кино - Группа крови', '$root/Music/Кино/01.mp3']);
    expect(out, contains('$root/Music/no-tags.ogg'));
    expect(out, isNot(contains('#PLAYLIST')));
  });

  test('relative mode requires exportDir', () {
    expect(() => M3uWriter.write(tracks), throwsArgumentError);
  });

  test('round trip: export then import resolves every track', () {
    for (final mode in M3uPathMode.values) {
      final text = M3uWriter.write(tracks, name: 'X', mode: mode, exportDir: '$root/Playlists');
      final r = M3uResolver(tracks).resolve(M3uParser.parse(text), playlistPath: '$root/Playlists/X.m3u8');
      expect(r.trackIds, [1, 2, 3], reason: '$mode');
      expect(r.unresolved, isEmpty);
    }
  });

  test('relativePath', () {
    expect(relativePath('/a/b', '/a/b/c.mp3'), 'c.mp3');
    expect(relativePath('/a/b', '/a/x/c.mp3'), '../x/c.mp3');
    expect(relativePath('/', '/a/c.mp3'), 'a/c.mp3');
    expect(relativePath('/a/b/c', '/d.mp3'), '../../../d.mp3');
  });

  test('fileNameFor', () {
    expect(M3uWriter.fileNameFor('Rock: best/of?'), 'Rock_ best_of_.m3u8');
    expect(M3uWriter.fileNameFor('  '), 'playlist.m3u8');
    expect(M3uWriter.fileNameFor('...hidden'), 'hidden.m3u8');
    expect(M3uWriter.fileNameFor('Плейлист'), 'Плейлист.m3u8');
    expect(M3uWriter.fileNameFor('a' * 300), '${'a' * 120}.m3u8');
  });
}
