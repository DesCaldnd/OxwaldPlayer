import 'dart:convert';

import 'package:oxwald_library/oxwald_library.dart';
import 'package:test/test.dart';

void main() {
  group('M3uParser.parse', () {
    test('extended playlist with EXTINF, BOM and CRLF', () {
      const text =
          '\uFEFF#EXTM3U\r\n#PLAYLIST:Дорога\r\n#EXTINF:215,Кино - Группа крови\r\nMusic/Кино/01.mp3\r\n'
          '\r\n#EXTINF:-1,Just Title\r\n/storage/emulated/0/a.flac\r\n';
      final p = M3uParser.parse(text);
      expect(p.extended, isTrue);
      expect(p.name, 'Дорога');
      expect(p.entries, hasLength(2));
      final a = p.entries[0];
      expect(a.location, 'Music/Кино/01.mp3');
      expect(a.kind, M3uLocationKind.relative);
      expect(a.durationMs, 215000);
      expect(a.artist, 'Кино');
      expect(a.title, 'Группа крови');
      expect(a.fileName, '01.mp3');
      expect(a.toString(), contains('01.mp3'));
      final b = p.entries[1];
      expect(b.kind, M3uLocationKind.absolute);
      expect(b.durationMs, isNull);
      expect(b.title, 'Just Title');
      expect(b.artist, isNull);
    });

    test('plain M3U: no header, comments, CR-only line ends, trailing spaces', () {
      final p = M3uParser.parse('# my list\r a.mp3  \r\r#random comment\r  sub\\b.mp3\r');
      expect(p.extended, isFalse);
      expect(p.name, isNull);
      expect(p.entries.map((e) => e.location), ['a.mp3', 'sub/b.mp3']);
      expect(p.entries.every((e) => e.durationMs == null && e.title == null), isTrue);
    });

    test('#EXTM3U not on the first line does not mark the file extended', () {
      expect(M3uParser.parse('a.mp3\n#EXTM3U\n').extended, isFalse);
      expect(M3uParser.parse('\n\n#extm3u\na.mp3').extended, isTrue);
    });

    test('EXTINF info applies only to the next entry; last EXTINF wins', () {
      final p = M3uParser.parse('#EXTINF:10,A - B\n#EXTINF:20,C - D\n#EXTALB:Alb\nx.mp3\ny.mp3\n');
      expect(p.entries[0].durationMs, 20000);
      expect(p.entries[0].artist, 'C');
      expect(p.entries[0].album, 'Alb');
      expect(p.entries[1].durationMs, isNull);
      expect(p.entries[1].artist, isNull);
      expect(p.entries[1].album, isNull);
    });

    test('EXTINF variants: decimals, attributes with commas, no comma, dashes, EXTART', () {
      final p = M3uParser.parse(
        '#EXTINF:183.6 tvg-id="a,b" group-title="x",Artist – Song, Part 2\n1.mp3\n'
        '#EXTINF:0\n2.mp3\n'
        '#EXTINF:abc,Only — Dash\n3.mp3\n'
        '#EXTART:Solo\n#EXTINF:5,Title Only\n4.mp3\n'
        '#EXTINF:5, - Lonely\n5.mp3\n'
        '#EXTINF:5,Semi-colon-Title\n6.mp3\n'
        '#EXTINF:5,  \n7.mp3\n'
        '#EXTART:  \n8.mp3\n',
      );
      final e = p.entries;
      expect(e[0].durationMs, 183600);
      expect(e[0].artist, 'Artist');
      expect(e[0].title, 'Song, Part 2');
      expect(e[1].durationMs, isNull);
      expect(e[1].title, isNull);
      expect(e[2].durationMs, isNull);
      expect(e[2].artist, 'Only');
      expect(e[2].title, 'Dash');
      expect(e[3].artist, 'Solo');
      expect(e[3].title, 'Title Only');
      expect(e[4].artist, isNull);
      expect(e[4].title, '- Lonely');
      expect(e[5].title, 'Semi-colon-Title');
      expect(e[5].artist, isNull);
      expect(e[6].title, isNull);
      expect(e[7].artist, isNull);
    });

    test('empty and comment-only content', () {
      expect(M3uParser.parse('').entries, isEmpty);
      expect(M3uParser.parse('#EXTM3U\n#EXTINF:1,a\n').entries, isEmpty);
      expect(M3uParser.parse('#PLAYLIST:  \n').name, isNull);
    });
  });

  group('M3uParser.parseLocation', () {
    (M3uLocationKind, String) loc(String s) => M3uParser.parseLocation(s);

    test('POSIX and relative paths', () {
      expect(loc('/a/b.mp3'), (M3uLocationKind.absolute, '/a/b.mp3'));
      expect(loc('b.mp3'), (M3uLocationKind.relative, 'b.mp3'));
      expect(loc(r'..\x\b.mp3'), (M3uLocationKind.relative, '../x/b.mp3'));
      expect(loc('./b.mp3'), (M3uLocationKind.relative, './b.mp3'));
    });

    test('Windows drive and UNC paths are foreign', () {
      expect(loc(r'C:\Music\a.mp3'), (M3uLocationKind.foreign, 'C:/Music/a.mp3'));
      expect(loc('d:/x.mp3'), (M3uLocationKind.foreign, 'd:/x.mp3'));
      expect(loc(r'\\nas\share\a.mp3'), (M3uLocationKind.foreign, '//nas/share/a.mp3'));
    });

    test('file:// URIs', () {
      expect(loc('file:///storage/emulated/0/My%20Song.mp3'), (
        M3uLocationKind.absolute,
        '/storage/emulated/0/My Song.mp3',
      ));
      expect(loc('FILE://localhost/sdcard/a.mp3'), (M3uLocationKind.absolute, '/sdcard/a.mp3'));
      expect(loc('file:/sdcard/%D0%BA.mp3'), (M3uLocationKind.absolute, '/sdcard/к.mp3'));
      expect(loc('file:///C:/Music/a.mp3'), (M3uLocationKind.foreign, 'C:/Music/a.mp3'));
      expect(loc('file:rel/a.mp3'), (M3uLocationKind.relative, 'rel/a.mp3'));
      expect(loc('file://host'), (M3uLocationKind.absolute, '/'));
      // Broken escapes are kept verbatim.
      expect(loc('file:///a%zz.mp3'), (M3uLocationKind.absolute, '/a%zz.mp3'));
      expect(loc('file:///a%FF.mp3'), (M3uLocationKind.absolute, '/a%FF.mp3'));
    });

    test('other schemes are URLs', () {
      expect(loc('http://radio/stream'), (M3uLocationKind.url, 'http://radio/stream'));
      expect(loc('content://media/external/audio/1').$1, M3uLocationKind.url);
      expect(loc('https://x.y/a.mp3').$1, M3uLocationKind.url);
    });
  });

  group('M3uParser.decode', () {
    test('UTF-8 with and without BOM', () {
      final bytes = utf8.encode('#EXTM3U\nПесня.mp3');
      expect(M3uParser.decode(bytes), '#EXTM3U\nПесня.mp3');
      expect(M3uParser.decode([0xEF, 0xBB, 0xBF, ...bytes]), '#EXTM3U\nПесня.mp3');
    });

    test('UTF-16 LE/BE with BOM', () {
      const s = 'Ёж.mp3';
      final le = <int>[0xFF, 0xFE];
      final be = <int>[0xFE, 0xFF];
      for (final u in s.codeUnits) {
        le.addAll([u & 0xFF, u >> 8]);
        be.addAll([u >> 8, u & 0xFF]);
      }
      expect(M3uParser.decode(le), s);
      expect(M3uParser.decode(be), s);
    });

    test('Windows-1251 fallback for invalid UTF-8', () {
      // "Привет ёЁ №" in cp1251.
      final bytes = [0xCF, 0xF0, 0xE8, 0xE2, 0xE5, 0xF2, 0x20, 0xB8, 0xA8, 0x20, 0xB9];
      expect(M3uParser.decode(bytes), 'Привет ёЁ №');
    });

    test('cp1251 table covers all 128 high bytes', () {
      final all = decodeCp1251([for (var b = 0x80; b <= 0xFF; b++) b]);
      expect(all.length, 128);
      expect(all[0xC0 - 0x80], 'А');
      expect(all[0xFF - 0x80], 'я');
      expect(all[0x88 - 0x80], '€');
      expect(all[0x98 - 0x80], '\uFFFD');
      expect(decodeCp1251('abc'.codeUnits), 'abc');
    });
  });
}
