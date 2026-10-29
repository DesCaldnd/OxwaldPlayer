import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:oxwald_app/domain/tag_editor.dart';
import 'package:oxwald_app/features/tag_editor/logic/file_name_pattern.dart';
import 'package:oxwald_app/features/tag_editor/logic/tag_form.dart';
import 'package:oxwald_app/features/tag_editor/logic/tag_values.dart';

import '../../fakes/fakes.dart';

void main() {
  group('values', () {
    test('normalize / text / number parsing', () {
      expect(normalizeTagValue(TagKey.title, '  a '), 'a');
      expect(normalizeTagValue(TagKey.title, '  '), isNull);
      expect(normalizeTagValue(TagKey.title, 5), isNull);
      expect(normalizeTagValue(TagKey.year, 0), isNull);
      expect(normalizeTagValue(TagKey.year, 1999), 1999);
      expect(normalizeTagValue(TagKey.year, 'x'), isNull);
      expect(tagText(TagKey.trackNo, 3, pad: 2), '03');
      expect(tagText(TagKey.trackNo, 3), '3');
      expect(tagText(TagKey.title, 'x', pad: 3), 'x');
      expect(tagText(TagKey.year, null), '');
      expect(parseNumber(' 12 '), 12);
      expect(parseNumber('1a'), isNull);
      expect(parseNumber(''), isNull);
      expect(parseNumber('1234567890'), isNull);
    });

    test('baseNameOf strips directory and a plausible extension', () {
      expect(baseNameOf('/a/b/Song.mp3'), 'Song');
      expect(baseNameOf('/a/b/Mr. Brightside.flac'), 'Mr. Brightside');
      expect(baseNameOf('Song'), 'Song');
      expect(baseNameOf('/a/.hidden'), '.hidden');
      expect(baseNameOf('/a/Song.verylongext'), 'Song.verylongext');
      expect(baseNameOf('/a/a.b.c.ogg'), 'a.b.c');
    });

    test('applyTagFields maps removed values to empty / null and falls back for a blank title', () {
      final t = fakeTrack(1, title: 'Old', artist: 'A', year: 2000, trackNo: 4, path: '/m/file.mp3');
      final n = applyTagFields(t, {
        TagKey.title: ' ',
        TagKey.artist: null,
        TagKey.year: 0,
        TagKey.genre: 'Rock',
        TagKey.discNo: 2,
      });
      expect(n.title, 'file');
      expect(n.artist, '');
      expect(n.year, isNull);
      expect(n.genre, 'Rock');
      expect(n.discNo, 2);
      expect(n.trackNo, 4);
      expect(n.album, t.album);
      expect(n.path, t.path);
    });
  });

  group('form from tracks', () {
    test('common values are shown, differing ones are mixed and untouched', () {
      final f = TagFormState.fromTracks([
        fakeTrack(1, artist: 'A', album: 'X', year: 2020),
        fakeTrack(2, artist: 'A', album: 'Y', year: 2020),
      ]);
      expect(f.field(TagKey.artist).mixed, isFalse);
      expect(f.field(TagKey.artist).text, 'A');
      expect(f.field(TagKey.album).mixed, isTrue);
      expect(f.field(TagKey.album).text, '');
      expect(f.field(TagKey.album).showMixedHint, isTrue);
      expect(f.field(TagKey.album).edited, isFalse);
      expect(f.field(TagKey.year).text, '2020');
      expect(f.field(TagKey.trackNo).text, '');
      expect(f.field(TagKey.trackNo).mixed, isFalse);
      expect(f.changedFieldCount, 0);
      expect(f.preview(), isEmpty);
      expect(f.toEdits(), isEmpty);
    });

    test('a field empty for some tracks and filled for others is mixed', () {
      final f = TagFormState.fromTracks([fakeTrack(1, year: 2000), fakeTrack(2)]);
      expect(f.field(TagKey.year).mixed, isTrue);
    });

    test('whitespace-only differences are not mixed', () {
      final f = TagFormState.fromTracks([fakeTrack(1, artist: 'A'), fakeTrack(2, artist: ' A ')]);
      expect(f.field(TagKey.artist).mixed, isFalse);
    });

    test('empty selection builds an empty form', () {
      final f = TagFormState.fromTracks(const []);
      expect(f.field(TagKey.artist).text, '');
      expect(f.preview(), isEmpty);
    });
  });

  group('editing', () {
    final tracks = [
      fakeTrack(1, title: 'One', artist: 'A', album: 'X'),
      fakeTrack(2, title: 'Two', artist: 'A', album: 'Y'),
      fakeTrack(3, title: 'Three', artist: 'B', album: 'Y'),
    ];

    test('typing into a mixed field edits it; clearing it again reverts to untouched', () {
      var f = TagFormState.fromTracks(tracks).withText(TagKey.artist, 'Z');
      expect(f.field(TagKey.artist).edited, isTrue);
      expect(f.changedKeys, [TagKey.artist]);
      expect(f.changedFieldCount, 1);
      f = f.withText(TagKey.artist, '  ');
      expect(f.field(TagKey.artist).edited, isFalse);
      expect(f.changedFieldCount, 0);
    });

    test('changing a common field and restoring it is untouched; blanking it removes the tag', () {
      final f = TagFormState.fromTracks([fakeTrack(1, artist: 'A'), fakeTrack(2, artist: 'A')]);
      expect(f.withText(TagKey.artist, 'B').field(TagKey.artist).edited, isTrue);
      expect(f.withText(TagKey.artist, 'B').withText(TagKey.artist, 'A').field(TagKey.artist).edited, isFalse);
      final cleared = f.withText(TagKey.artist, '');
      expect(cleared.field(TagKey.artist).edited, isTrue);
      expect(cleared.toEdits().map((e) => e.fields), [
        {TagKey.artist: null},
        {TagKey.artist: null},
      ]);
    });

    test('the same value as already stored is no change for that track', () {
      final f = TagFormState.fromTracks(tracks).withText(TagKey.artist, 'A');
      final edits = f.toEdits();
      expect(edits.map((e) => e.trackId), [3]);
      expect(f.preview().single.track.id, 3);
      expect(f.preview().single.lines.single.oldText, 'B');
      expect(f.preview().single.lines.single.newText, 'A');
    });

    test('invalid numbers are flagged and excluded', () {
      final f = TagFormState.fromTracks(tracks).withText(TagKey.year, '20x1').withText(TagKey.genre, 'Rock');
      expect(f.field(TagKey.year).invalid, isTrue);
      expect(f.hasInvalid, isTrue);
      expect(f.changedKeys, [TagKey.genre]);
      expect(f.toEdits().first.fields.keys, [TagKey.genre]);
    });

    test('numeric field: value is an int; blank removes', () {
      final f = TagFormState.fromTracks([fakeTrack(1, year: 1999)]).withText(TagKey.year, '2001');
      expect(f.toEdits().single.fields, {TagKey.year: 2001});
      expect(TagFormState.fromTracks([fakeTrack(1, year: 1999)]).withText(TagKey.year, '').toEdits().single.fields, {
        TagKey.year: null,
      });
    });

    test('cover ops count as a changed field and make every track part of the batch', () {
      var f = TagFormState.fromTracks(tracks);
      expect(f.coverChanged, isFalse);
      f = f.withCover(CoverOp.remove);
      expect(f.coverChanged, isTrue);
      expect(f.changedFieldCount, 1);
      expect(f.toEdits(), hasLength(3));
      expect(f.toEdits().first.cover, isA<CoverRemoved>());
      expect(f.preview().first.lines, isEmpty);
      f = f.withCover(CoverOpSet(Uint8List.fromList([1, 2])));
      expect((f.toEdits().first.cover as CoverReplaced).bytes, [1, 2]);
      expect(f.withCover(CoverOp.keep).toEdits(), isEmpty);
    });

    test('preview lists only changed fields, in field order', () {
      final f = TagFormState.fromTracks(tracks).withText(TagKey.genre, 'Jazz').withText(TagKey.title, 'Z');
      final p = f.preview();
      expect(p, hasLength(3));
      expect(p.first.lines.map((l) => l.key), [TagKey.title, TagKey.genre]);
      expect(p.first.lines.first.oldText, 'One');
      expect(p.first.lines.first.newText, 'Z');
      expect(p.first.lines.last.oldText, '');
    });
  });

  group('number sequentially', () {
    final tracks = [
      for (final id in [7, 3, 9]) fakeTrack(id, trackNo: 50),
    ];

    test('numbers follow selection order, not ids', () {
      final f = TagFormState.fromTracks(tracks).numberSequentially();
      expect(f.field(TagKey.trackNo).edited, isTrue);
      expect(f.field(TagKey.trackNo).showMixedHint, isTrue);
      expect({for (final e in f.toEdits()) e.trackId: e.fields[TagKey.trackNo]}, {7: 1, 3: 2, 9: 3});
    });

    test('start and zero padding (preview text only)', () {
      final f = TagFormState.fromTracks(tracks).numberSequentially(start: 8, pad: 2);
      final lines = f.preview().map((p) => p.lines.single.newText).toList();
      expect(lines, ['08', '09', '10']);
      expect(f.toEdits().map((e) => e.fields[TagKey.trackNo]), [8, 9, 10]);
    });

    test('typing afterwards replaces the per-track values', () {
      final f = TagFormState.fromTracks(tracks).numberSequentially().withText(TagKey.trackNo, '5');
      expect(f.field(TagKey.trackNo).hasPerTrack, isFalse);
      expect(f.toEdits().map((e) => e.fields[TagKey.trackNo]), [5, 5, 5]);
    });

    test('tracks that already have the right number are skipped', () {
      final f = TagFormState.fromTracks([fakeTrack(1, trackNo: 1), fakeTrack(2, trackNo: 5)]).numberSequentially();
      expect(f.toEdits().map((e) => e.trackId), [2]);
    });
  });

  group('FileNamePattern', () {
    Map<TagKey, Object?>? m(String pattern, String path) => FileNamePattern.tryParse(pattern)!.match(path);

    test('artist - title ignores directory and extension', () {
      expect(m('%artist% - %title%', '/music/Queen - Bohemian Rhapsody.mp3'), {
        TagKey.artist: 'Queen',
        TagKey.title: 'Bohemian Rhapsody',
      });
    });

    test('hyphens inside names without spaces are kept; the first " - " splits', () {
      expect(m('%artist% - %title%', '/a/AC-DC - Back In Black.flac'), {
        TagKey.artist: 'AC-DC',
        TagKey.title: 'Back In Black',
      });
      expect(m('%artist% - %title%', '/a/Artist - Title - Live.mp3'), {
        TagKey.artist: 'Artist',
        TagKey.title: 'Title - Live',
      });
    });

    test('track, year, disc and album placeholders', () {
      expect(m('%track% - %artist% - %title%', '/a/07 - Muse - Uprising.mp3'), {
        TagKey.trackNo: 7,
        TagKey.artist: 'Muse',
        TagKey.title: 'Uprising',
      });
      expect(m('%album% (%year%) %track%. %title%', '/a/Abbey Road (1969) 03. Something.mp3'), {
        TagKey.album: 'Abbey Road',
        TagKey.year: 1969,
        TagKey.trackNo: 3,
        TagKey.title: 'Something',
      });
      expect(m('%disc%-%track% %title%', '/a/2-05 Name.ogg'), {
        TagKey.discNo: 2,
        TagKey.trackNo: 5,
        TagKey.title: 'Name',
      });
    });

    test('tokens are case-insensitive; unknown tokens and a lone percent sign are literal', () {
      expect(m('%ARTIST% - %Title%', '/a/X - Y.mp3'), {TagKey.artist: 'X', TagKey.title: 'Y'});
      expect(m('%artist% %foo% %title%', '/a/X %foo% Y.mp3'), {TagKey.artist: 'X', TagKey.title: 'Y'});
      expect(m('100% %title%', '/a/100% Pure.mp3'), {TagKey.title: 'Pure'});
      expect(m('%title% 50%%', '/a/Sale 50%.mp3'), {TagKey.title: 'Sale'});
      expect(m('%title%%', '/a/Sale%.mp3'), {TagKey.title: 'Sale'});
    });

    test('regex metacharacters in literals are escaped; whitespace is flexible', () {
      expect(m('[%track%] %title% (live)', '/a/[12] Song (live).mp3'), {TagKey.trackNo: 12, TagKey.title: 'Song'});
      expect(m('%artist% - %title%', '/a/A   -   B.mp3'), {TagKey.artist: 'A', TagKey.title: 'B'});
      expect(m('%artist%  -  %title%', '/a/A - B.mp3'), {TagKey.artist: 'A', TagKey.title: 'B'});
    });

    test('non-matching names and bad numbers give null', () {
      expect(m('%artist% - %title%', '/a/NoSeparator.mp3'), isNull);
      expect(m('%track% %title%', '/a/Song.mp3'), isNull);
      expect(m('%year% %title%', '/a/99 Problems.mp3'), isNull);
    });

    test('dots inside names and files without extension', () {
      expect(m('%artist% - %title%', '/a/Mr. Oizo - Flat Beat'), {
        TagKey.artist: 'Mr. Oizo',
        TagKey.title: 'Flat Beat',
      });
      expect(m('%title%', '/a/Song v2.0.mp3'), {TagKey.title: 'Song v2.0'});
    });

    test('values are trimmed; unicode works', () {
      expect(m('%artist% - %title%', '/a/Кино - Группа крови.mp3'), {
        TagKey.artist: 'Кино',
        TagKey.title: 'Группа крови',
      });
    });

    test('a pattern without placeholders is rejected; repeated placeholders keep the last value', () {
      expect(FileNamePattern.tryParse(''), isNull);
      expect(FileNamePattern.tryParse('just text'), isNull);
      expect(FileNamePattern.tryParse('%%x%%'), isNull);
      expect(m('%title% - %title%', '/a/A - B.mp3'), {TagKey.title: 'B'});
      expect(FileNamePattern.tryParse('%artist%')!.keys, [TagKey.artist]);
    });
  });

  group('fromFileName template', () {
    final tracks = [
      fakeTrack(1, title: 't1', artist: 'x', path: '/m/Queen - Bohemian.mp3'),
      fakeTrack(2, title: 't2', artist: 'x', path: '/m/garbage.mp3'),
      fakeTrack(3, title: 't3', artist: 'x', path: '/m/Muse - Uprising.mp3'),
    ];

    test('matched tracks get values, others keep theirs', () {
      final r = TagFormState.fromTracks(tracks).fromFileName(FileNamePattern.tryParse('%artist% - %title%')!);
      expect(r.matched, 2);
      expect(r.total, 3);
      final edits = {for (final e in r.state.toEdits()) e.trackId: e.fields};
      expect(edits.keys, unorderedEquals([1, 3]));
      expect(edits[1], {TagKey.artist: 'Queen', TagKey.title: 'Bohemian'});
      expect(r.state.field(TagKey.artist).edited, isTrue);
      expect(r.state.field(TagKey.album).edited, isFalse);
      expect(r.state.changedFieldCount, 2);
    });

    test('nothing matches: the form is unchanged', () {
      final r = TagFormState.fromTracks(tracks).fromFileName(FileNamePattern.tryParse('%track% %title%')!);
      expect(r.matched, 0);
      expect(r.state.changedFieldCount, 0);
    });
  });
}
