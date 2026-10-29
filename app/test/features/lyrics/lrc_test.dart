import 'package:flutter_test/flutter_test.dart';
import 'package:oxwald_app/domain/lyrics.dart';
import 'package:oxwald_app/features/lyrics/logic/lrc.dart';

void main() {
  group('parseLrc', () {
    test('basic lines, 2 and 3 digit fractions', () {
      final d = parseLrc('[00:01.50]one\n[01:02.345]two\n[00:03]three');
      expect(d.lyrics.synced, [LyricLine(1500, 'one'), LyricLine(3000, 'three'), LyricLine(62345, 'two')]);
      expect(d.lyrics.isSynced, isTrue);
      expect(d.lyrics.isEmpty, isFalse);
    });

    test('multiple timestamps per line expand and sort', () {
      final d = parseLrc('[00:10.00][00:05.00]chorus\n[00:07.00]verse');
      expect(d.lyrics.synced!.map((l) => (l.timeMs, l.text)), [(5000, 'chorus'), (7000, 'verse'), (10000, 'chorus')]);
    });

    test('metadata tags and length', () {
      final d = parseLrc('[ti:Title]\n[ar:Artist]\n[al:Album]\n[length: 3:21]\n[00:01.00]x');
      expect(d.meta, {'ti': 'Title', 'ar': 'Artist', 'al': 'Album'});
      expect(d.lengthMs, 201000);
      expect(d.lyrics.synced, hasLength(1));
    });

    test('length as plain seconds', () {
      expect(parseLrc('[length:90]\n[00:01.00]x').lengthMs, 90000);
      expect(parseLrc('[length:abc]\n[00:01.00]x').lengthMs, isNull);
    });

    test('offset shifts times earlier, clamped at 0', () {
      final d = parseLrc('[offset:+500]\n[00:00.20]a\n[00:02.00]b');
      expect(d.offsetMs, 500);
      expect(d.lyrics.synced, [LyricLine(0, 'a'), LyricLine(1500, 'b')]);
      final n = parseLrc('[offset:-1000]\n[00:01.00]a');
      expect(n.lyrics.synced!.single.timeMs, 2000);
      expect(parseLrc('[offset:zz]\n[00:01.00]a').offsetMs, 0);
    });

    test('enhanced word timing is stripped', () {
      final d = parseLrc('[00:01.00]<00:01.00>Hel<00:01.30>lo <00:02.00>world');
      expect(d.lyrics.synced!.single.text, 'Hello world');
    });

    test('blank timed lines are kept, blank lines dropped, CRLF and BOM', () {
      final d = parseLrc('﻿[00:01.00]a\r\n\r\n[00:02.00]\r\n[00:03.00]  b   c  \r[00:04.00]d');
      expect(d.lyrics.synced!.map((l) => l.text), ['a', '', 'b c', 'd']);
    });

    test('untimed lines in a synced file are ignored; unknown tags tolerated', () {
      final d = parseLrc('[by:me]\nfree text\n[00:01.00]a\n[zz9]weird');
      expect(d.lyrics.synced!.single.text, 'a');
      expect(d.meta['by'], 'me');
    });

    test('malformed brackets', () {
      final d = parseLrc('[00:01.00 broken\n[00:02.00]ok');
      expect(d.lyrics.synced!.single, LyricLine(2000, 'ok'));
      expect(parseLrc('[00:01.00][ti').lyrics.isEmpty, isFalse);
    });

    test('tag after timestamps ends tag parsing', () {
      final d = parseLrc('[00:01.00][ar:x]text');
      expect(d.lyrics.synced!.single.text, '[ar:x]text');
    });

    test('plain text', () {
      final d = parseLrc('\n Line one\nLine two  \n\n');
      expect(d.lyrics.synced, isNull);
      expect(d.lyrics.plain, 'Line one\nLine two');
      expect(d.lyrics.displayText, 'Line one\nLine two');
    });

    test('empty input', () {
      expect(parseLrc('').lyrics.isEmpty, isTrue);
      expect(parseLrc('[ti:only meta]').lyrics.isEmpty, isTrue);
      expect(const Lyrics().displayText, '');
    });

    test('time parser', () {
      expect(parseLrcTime('01:02.5'), 62500);
      expect(parseLrcTime('01:02:07'), 62070);
      expect(parseLrcTime('x'), isNull);
    });
  });

  group('currentLineIndex', () {
    final lines = [LyricLine(1000, 'a'), LyricLine(2000, 'b'), LyricLine(2000, 'c'), LyricLine(5000, 'd')];
    test('lookup', () {
      expect(currentLineIndex(lines, 0), -1);
      expect(currentLineIndex(lines, 999), -1);
      expect(currentLineIndex(lines, 1000), 0);
      expect(currentLineIndex(lines, 1999), 0);
      expect(currentLineIndex(lines, 2000), 2);
      expect(currentLineIndex(lines, 4999), 2);
      expect(currentLineIndex(lines, 99999), 3);
      expect(currentLineIndex(const [], 5), -1);
    });
  });

  group('serializeLrc', () {
    test('round trip with metadata', () {
      final l = Lyrics(synced: [LyricLine(1500, 'one'), LyricLine(62340, ''), LyricLine(70000, 'two')]);
      final s = serializeLrc(l, title: 'T', artist: 'A', album: 'B', lengthMs: 201000);
      expect(s, startsWith('[ti:T]\n[ar:A]\n[al:B]\n[length:3:21]\n[00:01.50]one\n[01:02.34]\n'));
      expect(parseLrc(s).lyrics.synced, [LyricLine(1500, 'one'), LyricLine(62340, ''), LyricLine(70000, 'two')]);
      expect(parseLrc(s).meta['ti'], 'T');
    });

    test('without metadata and plain', () {
      expect(serializeLrc(Lyrics(synced: [LyricLine(0, 'x')])), '[00:00.00]x\n');
      expect(serializeLrc(const Lyrics(plain: 'abc')), 'abc');
      expect(serializeLrc(const Lyrics()), '');
    });
  });
}
