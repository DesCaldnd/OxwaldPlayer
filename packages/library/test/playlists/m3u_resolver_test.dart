import 'package:oxwald_library/oxwald_library.dart';
import 'package:test/test.dart';

import 'helpers.dart';

void main() {
  const root = '/storage/emulated/0';
  final library = [
    t(1, '$root/Music/Кино/01 Группа крови.mp3', title: 'Группа крови', artist: 'Кино', durationMs: 285000),
    t(2, '$root/Music/Кино/02 Закрой за мной дверь.mp3', title: 'Закрой за мной дверь', artist: 'Кино'),
    t(3, '$root/Music/Rock/track.mp3', title: 'Song A', artist: 'Band', durationMs: 180000),
    t(4, '$root/Download/track.mp3', title: 'Song B', artist: 'Other', durationMs: 240000),
    t(5, '/storage/1234-ABCD/Music/Ёлка.FLAC', title: 'Ёлка', artist: 'Ёлка', albumArtist: 'Ёлка feat.'),
    t(6, '$root/Music/Mixed/Case.mp3', title: 'Unique Title', artist: 'X', durationMs: 100000),
    t(7, '$root/Music/a/dup.mp3', title: 'Dup', artist: 'D', durationMs: 100000),
    t(8, '$root/Music/b/dup.mp3', title: 'Dup', artist: 'D', durationMs: 101500),
    t(9, '$root/Music/no-title.mp3'),
    t(10, '$root/Music/x/case.MP3', title: 'Lower', durationMs: 50000),
    t(11, '$root/Music/x/CASE.mp3', title: 'Upper', durationMs: 50000),
  ];
  final resolver = M3uResolver(library);

  M3uResolution resolve(String text, {String at = '$root/Playlists/list.m3u8'}) =>
      resolver.resolve(M3uParser.parse(text), playlistPath: at);

  test('exact absolute path, with /sdcard alias and file:// URI', () {
    final r = resolve(
      '#EXTM3U\n$root/Music/Rock/track.mp3\n/sdcard/Download/track.mp3\n'
      'file:///storage/emulated/0/Music/%D0%9A%D0%B8%D0%BD%D0%BE/01%20%D0%93%D1%80%D1%83%D0%BF%D0%BF%D0%B0%20'
      '%D0%BA%D1%80%D0%BE%D0%B2%D0%B8.mp3\n',
    );
    expect(r.trackIds, [3, 4, 1]);
    expect(r.matches.map((m) => m.kind), everyElement(M3uMatchKind.exactPath));
    expect(r.unresolved, isEmpty);
    expect(r.total, 3);
  });

  test('case-insensitive path only when unambiguous', () {
    final r = resolve('$root/music/mixed/case.MP3\n$root/Music/x/Case.mp3\n');
    expect(r.matches.first.track.id, 6);
    expect(r.matches.first.kind, M3uMatchKind.exactPath);
    // x/case.MP3 and x/CASE.mp3 both match case-insensitively → falls through
    // to the file-name step, which picks by shared suffix then id.
    expect(r.matches[1].kind, M3uMatchKind.fileName);
    expect(r.matches[1].track.id, 10);
  });

  test('relative paths: subfolder, .., Windows separators, ./', () {
    final r = resolve(
      r'..\Music\Rock\track.mp3'
      '\n../Music/Кино/02 Закрой за мной дверь.mp3\n./../Download/track.mp3\n',
    );
    expect(r.trackIds, [3, 2, 4]);
    expect(r.matches.map((m) => m.kind), everyElement(M3uMatchKind.relativePath));
    final next = resolve('Rock/track.mp3\n', at: '$root/Music/list.m3u');
    expect(next.trackIds, [3]);
    expect(next.matches.single.kind, M3uMatchKind.relativePath);
  });

  test('playlist at a /sdcard alias path resolves relative entries canonically', () {
    final r = resolve('Rock/track.mp3', at: '/sdcard/Music/list.m3u');
    expect(r.trackIds, [3]);
  });

  test('file name + duration within ±2 s, ranked by shared path suffix', () {
    final r = resolve(
      '#EXTINF:181,Whatever\nC:\\Users\\me\\Music\\Rock\\track.mp3\n'
      '#EXTINF:239,Whatever\nD:\\Old\\track.mp3\n'
      '#EXTINF:100,x\n/old/phone/a/dup.mp3\n'
      '#EXTINF:101,x\n/old/phone/b/dup.mp3\n'
      '#EXTINF:101,x\n/old/phone/c/dup.mp3\n',
    );
    expect(r.trackIds, [3, 4, 7, 8, 8]);
    expect(r.matches.map((m) => m.kind), everyElement(M3uMatchKind.fileName));
  });

  test('file name with a known duration outside the tolerance does not match', () {
    final r = resolve('#EXTINF:300,Nope - Nope\nC:\\track.mp3\n');
    expect(r.matches, isEmpty);
    expect(r.unresolved.single.reason, M3uUnresolvedReason.notFound);
    expect(r.unresolved.single.index, 0);
  });

  test('file name without duration: best suffix, then lowest id', () {
    final r = resolve('X:\\Rock\\track.mp3\nX:\\nowhere\\track.mp3\nelsewhere/Ёлка.flac\n');
    expect(r.trackIds, [3, 3, 5]);
  });

  test('artist + title from EXTINF (normalized), ranked by duration', () {
    final r = resolve(
      '#EXTINF:286,КИНО - группа  крови!\nhttp://nowhere/x.mp3.missing\n'
      '#EXTINF:286,КИНО - группа  крови!\n/gone/zzz.mp3\n'
      '#EXTINF:-1,ёлка - елка\n/gone/y.mp3\n'
      '#EXTINF:-1,Ёлка feat. - Ёлка\n/gone/y2.mp3\n'
      '#EXTINF:101,D - Dup\n/gone/dd.mp3\n'
      '#EXTINF:100,D - Dup\n/gone/dd.mp3\n',
    );
    expect(r.unresolved.single.reason, M3uUnresolvedReason.url);
    expect(r.trackIds, [1, 5, 5, 8, 7]);
    expect(r.matches.map((m) => m.kind), everyElement(M3uMatchKind.tags));
    expect(r.matches.first.index, 1);
  });

  test('title only needs a matching duration and a unique track', () {
    final r = resolve(
      '#EXTINF:100,Unique Title\n/gone/1.mp3\n'
      '#EXTINF:-1,Unique Title\n/gone/2.mp3\n'
      '#EXTINF:100,Dup\n/gone/3.mp3\n'
      '#EXTINF:150,Unique Title\n/gone/4.mp3\n'
      '#EXTINF:100,Wrong - Unique Title\n/gone/5.mp3\n'
      '#EXTINF:100,!!!\n/gone/6.mp3\n',
    );
    expect(r.matches.map((m) => (m.index, m.track.id)), [(0, 6), (4, 6)]);
    expect(r.unresolved.map((u) => u.index), [1, 2, 3, 5]);
  });

  test('artist + title outside the tolerance is not a match', () {
    final r = resolve('#EXTINF:100,Кино - Группа крови\n/gone/z.mp3\n');
    expect(r.matches, isEmpty);
  });

  test('URLs and empty-name entries are unresolved', () {
    final r = resolve('http://radio/live\ncontent://media/1\nfile://host/\n');
    expect(r.unresolved.map((u) => u.reason), [
      M3uUnresolvedReason.url,
      M3uUnresolvedReason.url,
      M3uUnresolvedReason.notFound,
    ]);
    expect(r.trackIds, isEmpty);
  });

  test('repeats are kept in order', () {
    final r = resolve('$root/Music/Rock/track.mp3\n$root/Music/Rock/track.mp3\n');
    expect(r.trackIds, [3, 3]);
  });

  test('custom tolerance and normalizeTag', () {
    final strict = M3uResolver(library, toleranceMs: 0);
    final r = strict.resolve(M3uParser.parse('#EXTINF:181,x\nC:\\track.mp3\n'), playlistPath: '/p.m3u');
    expect(r.matches, isEmpty);
    expect(M3uResolver.normalizeTag('  Ёж,  и   ЁЛКА!  '), 'еж и елка');
  });
}
