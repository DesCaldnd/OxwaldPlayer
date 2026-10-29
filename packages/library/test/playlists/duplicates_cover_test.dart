import 'package:oxwald_library/oxwald_library.dart';
import 'package:test/test.dart';

import 'helpers.dart';

void main() {
  group('DuplicateCheck', () {
    test('3 of 12 already in', () {
      final c = DuplicateCheck.of({2, 5, 9, 100}, [for (var i = 1; i <= 12; i++) i]);
      expect(c.alreadyIn, [2, 5, 9]);
      expect(c.toAdd, [1, 3, 4, 6, 7, 8, 10, 11, 12]);
      expect(c.total, 12);
      expect(c.hasDuplicates, isTrue);
      expect(c.allPresent, isFalse);
      expect(c.all, [2, 5, 9, 1, 3, 4, 6, 7, 8, 10, 11, 12]);
      expect(c.toString(), 'DuplicateCheck(3 of 12 already in)');
    });

    test('repeats in the input collapse; list input for existing', () {
      final c = DuplicateCheck.of([1, 1], [3, 1, 3, 1, 4]);
      expect(c.alreadyIn, [1]);
      expect(c.toAdd, [3, 4]);
      expect(c.total, 3);
    });

    test('no duplicates / all present / empty', () {
      expect(DuplicateCheck.of(const <int>{}, [1, 2]).hasDuplicates, isFalse);
      final all = DuplicateCheck.of({1, 2}, [2, 1]);
      expect(all.allPresent, isTrue);
      expect(all.alreadyIn, [2, 1]);
      final none = DuplicateCheck.of({1}, const []);
      expect(none.total, 0);
      expect(none.allPresent, isTrue);
    });
  });

  group('selectPlaylistCover', () {
    test('custom cover wins; empty custom is ignored', () {
      final items = [t(1, '/a', coverRef: 'c1')];
      expect(selectPlaylistCover(items, custom: '/img.jpg'), const PlaylistCover.custom('/img.jpg'));
      expect(selectPlaylistCover(items, custom: '/img.jpg').isCustom, isTrue);
      expect(selectPlaylistCover(items, custom: '').refs, ['c1']);
    });

    test('distinct albums first, then other covers of used albums', () {
      final items = [
        t(1, '/1', album: 'A', artist: 'X', coverRef: 'a1'),
        t(2, '/2', album: 'a', artist: 'x', coverRef: 'a2'), // same album, other ref
        t(3, '/3', album: 'A', artist: 'X', coverRef: 'a1'),
        t(4, '/4', album: 'B', albumArtist: 'Y', artist: 'Z', coverRef: 'b'),
        t(5, '/5', coverRef: 'single'), // no album → own album
        t(6, '/6', album: 'C'),
        t(7, '/7', album: 'D', coverRef: ''),
        t(8, '/8', album: 'B', albumArtist: 'Y', coverRef: 'b2'),
      ];
      final c = selectPlaylistCover(items);
      expect(c.refs, ['a1', 'b', 'single', 'a2']);
      expect(c.isCustom, isFalse);
      expect(c.isEmpty, isFalse);
    });

    test('stops after count distinct albums', () {
      final items = [for (var i = 0; i < 10; i++) t(i, '/$i', album: 'al$i', coverRef: 'c$i')];
      expect(selectPlaylistCover(items).refs, ['c0', 'c1', 'c2', 'c3']);
      expect(selectPlaylistCover(items, count: 2).refs, ['c0', 'c1']);
    });

    test('same ref under different albums is used once; leftovers cap at count', () {
      final items = [
        t(1, '/1', album: 'A', coverRef: 'shared'),
        t(2, '/2', album: 'A', coverRef: 'a2'),
        t(3, '/3', album: 'B', coverRef: 'shared'),
        t(4, '/4', album: 'A', coverRef: 'a3'),
        t(5, '/5', album: 'A', coverRef: 'a2'),
      ];
      expect(selectPlaylistCover(items, count: 2).refs, ['shared', 'a2']);
      expect(selectPlaylistCover(items).refs, ['shared', 'a2', 'a3']);
    });

    test('no covers → empty collage', () {
      final c = selectPlaylistCover([t(1, '/1')]);
      expect(c.isEmpty, isTrue);
      expect(c, const PlaylistCover.collage([]));
      expect(c.hashCode, const PlaylistCover.collage([]).hashCode);
      expect(c.toString(), 'PlaylistCover.collage([])');
      expect(const PlaylistCover.custom('x').toString(), 'PlaylistCover.custom(x)');
      expect(const PlaylistCover.collage(['a']) == const PlaylistCover.collage(['b']), isFalse);
      expect(const PlaylistCover.collage(['a']) == const PlaylistCover.collage(['a', 'b']), isFalse);
    });
  });
}
