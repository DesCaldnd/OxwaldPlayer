import 'dart:async';
import 'dart:typed_data';

import 'package:oxwald_core/oxwald_core.dart';
import 'package:oxwald_library/oxwald_library.dart';
import 'package:test/test.dart';

import 'fakes.dart';

const root = Harness.root;

void main() {
  late Harness h;
  setUp(() => h = Harness());

  group('first scan', () {
    test('adds walked files with tags, folder ids, hashes', () async {
      h.fs.addFile('$root/A/01.mp3');
      h.fs.addFile('$root/A/02.flac');
      h.fs.addFile('$root/B/x.opus');
      h.fs.addFile('$root/B/notes.txt');
      h.tags.tags['$root/A/01.mp3'] = const TagData(
        title: 'One',
        artist: 'Art',
        albumArtist: 'AA',
        album: 'Alb',
        year: 2001,
        genre: 'Rock',
        trackNo: 1,
        discNo: 1,
        durationMs: 200 * sec,
        bitrate: 320,
        sampleRate: 44100,
        codec: 'mp3',
        chapters: [EmbeddedChapter(title: 'c1', startMs: 0)],
      );
      final r = await h.scan();
      expect(r.added, 3);
      expect(r.mode, ScanMode.incremental);
      expect(r.updated + r.moved + r.removed + r.unchanged, 0);
      expect(r.errors, isEmpty);
      final t = h.store.byPath('$root/A/01.mp3');
      expect(t.title, 'One');
      expect(t.artist, 'Art');
      expect(t.albumArtist, 'AA');
      expect(t.album, 'Alb');
      expect(t.year, 2001);
      expect(t.genre, 'Rock');
      expect(t.trackNo, 1);
      expect(t.discNo, 1);
      expect(t.durationMs, 200 * sec);
      expect(t.bitrate, 320);
      expect(t.sampleRate, 44100);
      expect(t.format, 'mp3');
      expect(t.size, '$root/A/01.mp3'.length);
      expect(t.headHash, headHashOf('$root/A/01.mp3'.codeUnits));
      expect(t.addedAt, DateTime.utc(2026, 10, 1).millisecondsSinceEpoch);
      expect(t.folderId, h.store.folders['$root/A']!.$1);
      expect(t.kind, TrackKind.music);
      expect(h.store.chapters[t.id], hasLength(1));
      final x = h.store.byPath('$root/B/x.opus');
      expect(x.title, 'x', reason: 'falls back to file stem');
      expect(x.format, 'opus');
      expect(h.store.folders.keys, containsAll([root, '$root/A', '$root/B']));
      expect(h.store.folders[root]!.$2, h.fs.dirs[root]);
    });

    test('head hash covers only the first 64 KiB', () async {
      final big = List<int>.generate(headHashBytes + 100, (i) => i % 251);
      h.fs.addFile('$root/big.flac', bytes: big);
      await h.scan();
      expect(h.store.byPath('$root/big.flac').headHash, headHashOf(big.sublist(0, headHashBytes)));
    });

    test('MediaStore-only entries are added with MediaStore fallbacks', () async {
      const p = '/storage/emulated/0/Ringtones/../Podcasts/ep.mp3';
      h.fs.addFile('/storage/emulated/0/Podcasts/ep.mp3');
      h.media!.index(h.fs, '/storage/emulated/0/Podcasts/ep.mp3', alias: p, title: 'MS Title');
      h.tags.fallback = const TagData();
      final r = await h.scan();
      expect(r.added, 1);
      final t = h.store.byPath('/storage/emulated/0/Podcasts/ep.mp3');
      expect(t.title, 'MS Title');
      expect(t.artist, 'MS Artist');
      expect(t.album, 'MS Album');
      expect(t.durationMs, 3 * minute, reason: 'duration falls back to MediaStore');
      expect(h.fs.statCalls, 1, reason: 'only the (missing) root; MediaStore gives size/mtime');
    });

    test('works without MediaStore and with useMediaStore off', () async {
      final noMs = Harness(withMediaStore: false);
      noMs.fs.addFile('$root/a.mp3');
      expect((await noMs.scan()).added, 1);

      h.fs.addFile('/other/x.mp3');
      h.media!.index(h.fs, '/other/x.mp3');
      final r = await h.scan(cfg: const ScanConfig(roots: [root], useMediaStore: false));
      expect(r.added, 0);
    });
  });

  group('dedupe', () {
    test('MediaStore and walk find the same file once (alias paths normalized)', () async {
      h.fs.addFile('$root/a.mp3');
      h.media!.index(h.fs, '$root/a.mp3', alias: '/sdcard/Music//a.mp3');
      final r = await h.scan(cfg: const ScanConfig(roots: ['/sdcard/Music/']));
      expect(r.added, 1);
      expect(h.store.present.single.path, '$root/a.mp3');
      expect(h.tags.reads, ['$root/a.mp3']);
    });

    test('overlapping roots are walked once', () async {
      h.fs.addFile('$root/sub/a.mp3');
      final r = await h.scan(cfg: const ScanConfig(roots: [root, '$root/sub']));
      expect(r.added, 1);
    });
  });

  group('rescan', () {
    setUp(() async {
      h.fs.addFile('$root/A/01.mp3');
      h.fs.addFile('$root/A/02.mp3');
      h.fs.addFile('$root/B/03.mp3');
      h.fs.addFile('/storage/emulated/0/Download/d.mp3');
      h.media!.index(h.fs, '/storage/emulated/0/Download/d.mp3');
      await h.scan();
      h.tags.reads.clear();
      h.fs.statCalls = 0;
      h.fs.headCalls = 0;
      h.store.batchSizes.clear();
    });

    test('unchanged incremental rescan: no tag reads, no hashing, no file stats', () async {
      final r = await h.scan();
      expect(r.unchanged, 4);
      expect(r.added + r.updated + r.moved + r.removed, 0);
      expect(h.tags.reads, isEmpty);
      expect(h.fs.headCalls, 0);
      expect(h.fs.statCalls, 3, reason: 'only the 3 walked folders are stat-ed');
      expect(h.store.batchSizes, isEmpty);
    });

    test('unchanged full rescan stats files but reads no tags', () async {
      final r = await h.scan(mode: ScanMode.full);
      expect(r.unchanged, 4);
      expect(r.mode, ScanMode.full);
      expect(h.tags.reads, isEmpty);
      expect(h.fs.statCalls, 6);
    });

    test('reread: unchanged files get their tags re-read once; ids, stats and hashes stay', () async {
      final before = {for (final t in h.store.present) t.path: t};
      h.tags.tags['$root/A/01.mp3'] = const TagData(
        title: 'New title',
        durationMs: 3 * minute,
        hasEmbeddedCover: true,
        rgTrackGain: -6.5,
        codec: 'mp3',
      );
      final events = <ScanProgress>[];
      final sub = h.scanner.progress.listen(events.add);
      final r = await h.scan(mode: ScanMode.reread);
      await Future<void>.delayed(Duration.zero);
      await sub.cancel();
      expect(r.mode, ScanMode.reread);
      expect(r.updated, 4);
      expect(r.added + r.moved + r.removed + r.unchanged, 0);
      expect(h.tags.reads, hasLength(4));
      expect(h.fs.headCalls, 0, reason: 'unchanged keys are not hashed again');
      expect(
        events.where((e) => e.phase == ScanPhase.processing).last,
        ScanProgress(ScanPhase.processing, 4, 4, events.where((e) => e.phase == ScanPhase.processing).last.currentPath),
      );
      final a = h.store.byPath('$root/A/01.mp3');
      expect(a.coverRef, embeddedCoverRef);
      expect(a.title, 'New title');
      expect(a.rgTrackGain, -6.5);
      expect(a.format, 'mp3');
      for (final t in h.store.present) {
        final b = before[t.path]!;
        expect((t.id, t.addedAt, t.headHash, t.size, t.mtime), (b.id, b.addedAt, b.headHash, b.size, b.mtime));
      }
      expect(h.store.present, hasLength(4));

      h.tags.reads.clear();
      expect((await h.scan()).updated, 0, reason: 'a normal scan afterwards stays quiet');
      expect(h.tags.reads, isEmpty);
    });

    test('reread fills external covers and is batched', () async {
      h.fs.addFile('$root/B/cover.jpg');
      await h.scan(
        mode: ScanMode.reread,
        cfg: const ScanConfig(roots: [root], batchSize: 3),
      );
      expect(h.store.batchSizes, [3, 1]);
      expect(h.store.byPath('$root/B/03.mp3').coverRef, '$root/B/cover.jpg');
    });

    test('a file modified in place is caught by a full rescan and keeps its id', () async {
      final before = h.store.byPath('$root/A/01.mp3');
      h.fs.rewrite('$root/A/01.mp3', 'new content!'.codeUnits);
      h.tags.tags['$root/A/01.mp3'] = const TagData(title: 'Retagged', durationMs: 4 * minute);
      expect((await h.scan()).updated, 0, reason: 'folder mtime unchanged → trusted in incremental mode');
      final r = await h.scan(mode: ScanMode.full);
      expect(r.updated, 1);
      expect(h.tags.reads, ['$root/A/01.mp3']);
      final after = h.store.byPath('$root/A/01.mp3');
      expect(after.id, before.id);
      expect(after.addedAt, before.addedAt);
      expect(after.title, 'Retagged');
      expect(after.headHash, headHashOf('new content!'.codeUnits));
      expect(h.store.changes.last, ScanChange.updated);
    });

    test('a MediaStore file modified in place is caught incrementally', () async {
      h.fs.rewrite('/storage/emulated/0/Download/d.mp3', 'changed'.codeUnits);
      h.media!.entries.clear();
      h.media!.index(h.fs, '/storage/emulated/0/Download/d.mp3');
      final r = await h.scan();
      expect(r.updated, 1);
      expect(h.tags.reads, ['/storage/emulated/0/Download/d.mp3']);
    });

    test('new file in a changed folder is added; siblings are not re-read', () async {
      h.fs.addFile('$root/A/04.mp3');
      final r = await h.scan();
      expect(r.added, 1);
      expect(r.unchanged, 4);
      expect(h.tags.reads, ['$root/A/04.mp3']);
    });

    test('rename keeps the id (statistics survive)', () async {
      final before = h.store.byPath('$root/A/01.mp3');
      h.fs.rename('$root/A/01.mp3', '$root/B/renamed.mp3');
      h.tags.move('$root/A/01.mp3', '$root/B/renamed.mp3');
      final r = await h.scan();
      expect(r.moved, 1);
      expect(r.added, 0);
      expect(r.removed, 0);
      final after = h.store.byPath('$root/B/renamed.mp3');
      expect(after.id, before.id);
      expect(after.addedAt, before.addedAt);
      expect(after.folderId, h.store.folders['$root/B']!.$1);
      expect(h.store.maybeByPath('$root/A/01.mp3'), isNull);
      expect(h.store.markedMissing, isEmpty);
      expect(h.store.changes.last, ScanChange.moved);
    });

    test('a copy (old path still exists) is a new track, not a move', () async {
      final bytes = h.fs.files['$root/A/01.mp3']!.bytes;
      h.fs.addFile('$root/B/copy.mp3', bytes: bytes);
      final r = await h.scan();
      expect(r.added, 1);
      expect(r.moved, 0);
    });

    test('rename to a path with a different duration is not a move', () async {
      h.fs.rename('$root/A/01.mp3', '$root/A/other.mp3');
      h.tags.tags['$root/A/other.mp3'] = const TagData(durationMs: 3 * minute + 1500);
      final r = await h.scan();
      expect(r.moved, 0);
      expect(r.added, 1);
      expect(r.removed, 1);
    });

    test('a move matches a track whose old path still exists only if it is gone', () async {
      // Old path exists on disk but was not walked (outside roots, not in MediaStore).
      final t = h.store.byPath('$root/B/03.mp3');
      h.store.tracks[t.id] = t.copyWith(path: '/elsewhere/03.mp3');
      final bytes = h.fs.files['$root/B/03.mp3']!.bytes;
      h.fs.rename('$root/B/03.mp3', '/elsewhere/03.mp3');
      h.fs.addFile('$root/B/dup.mp3', bytes: bytes);
      final r = await h.scan();
      expect(r.moved, 0);
      expect(r.added, 1);
    });

    test('two identical new files claim one moved track at most', () async {
      final before = h.store.byPath('$root/A/02.mp3');
      final bytes = h.fs.files['$root/A/02.mp3']!.bytes;
      h.fs.remove('$root/A/02.mp3');
      h.fs.addFile('$root/C/x1.mp3', bytes: bytes);
      h.fs.addFile('$root/C/x2.mp3', bytes: bytes);
      final r = await h.scan();
      expect(r.moved, 1);
      expect(r.added, 1);
      expect(h.store.byPath('$root/C/x1.mp3').id, before.id);
    });

    test('deleted files are marked missing', () async {
      final gone = h.store.byPath('$root/A/02.mp3');
      final goneMs = h.store.byPath('/storage/emulated/0/Download/d.mp3');
      h.fs.remove('$root/A/02.mp3');
      h.media!.entries.clear();
      final r = await h.scan();
      expect(r.removed, 2);
      expect(h.store.markedMissing, [gone.id, goneMs.id]..sort());
    });

    test('a file listed but gone at stat time is removed', () async {
      final t = h.store.byPath('$root/B/03.mp3');
      // Listing still shows it but stat says it is gone (race with deletion).
      h.fs.dirs['$root/B'] = h.fs.dirs['$root/B']! + 1;
      final fs = _VanishingFs(h.fs, '$root/B/03.mp3');
      final s = LibraryScanner(store: h.store, fileSystem: fs, tagReader: h.tags, mediaStore: h.media);
      final r = await s.scan(h.config);
      expect(r.removed, 1);
      expect(h.store.markedMissing, [t.id]);
    });

    test('a missing track that reappears at the same path is restored with its id', () async {
      final t = h.store.byPath('$root/A/02.mp3');
      final bytes = h.fs.files['$root/A/02.mp3']!.bytes;
      h.fs.remove('$root/A/02.mp3');
      await h.scan();
      expect(h.store.missing, contains(t.id));
      h.fs.addFile('$root/A/02.mp3', bytes: bytes);
      final r = await h.scan();
      expect(r.moved, 1);
      expect(h.store.byPath('$root/A/02.mp3').id, t.id);
    });

    test('an unmounted root keeps its tracks', () async {
      h.fs.dirs.remove(root);
      final r = await h.scan();
      expect(r.removed, 0);
      expect(r.unchanged, 1);
    });

    test('a root that cannot be listed keeps its tracks and reports an error', () async {
      h.fs.failList.add(root);
      final r = await h.scan();
      expect(r.removed, 0);
      expect(r.errors.single.path, root);
    });

    test('a MediaStore failure keeps MediaStore-only tracks', () async {
      h.media!.fail = true;
      final r = await h.scan();
      expect(r.removed, 0);
      expect(r.unchanged, 3);
      expect(r.errors.single.path, 'mediastore:');
    });

    test('folder blacklist added later removes its tracks', () async {
      final r = await h.scan(
        cfg: const ScanConfig(roots: [root], blacklist: ['$root/A', '/storage/emulated/0/Download']),
      );
      expect(r.removed, 3);
      expect(r.skippedExcluded, 1);
      expect(r.unchanged, 1);
    });

    test('raising the minimum duration drops known short tracks', () async {
      final r = await h.scan(
        cfg: const ScanConfig(roots: [root], minDurationMs: 5 * minute),
      );
      expect(r.skippedTooShort, 4);
      expect(r.removed, 4);
    });

    test('an external cover added later updates unchanged tracks of that folder', () async {
      h.fs.addFile('$root/B/Folder.JPG');
      final r = await h.scan();
      expect(r.updated, 1);
      expect(h.tags.reads, isEmpty);
      expect(h.store.byPath('$root/B/03.mp3').coverRef, '$root/B/Folder.JPG');
      h.fs.remove('$root/B/Folder.JPG');
      await h.scan();
      expect(h.store.byPath('$root/B/03.mp3').coverRef, isNull);
    });
  });

  group('exclusions', () {
    test('blacklist matches whole path segments', () async {
      h.fs.addFile('$root/Voice/a.mp3');
      h.fs.addFile('$root/Voice Recorder/b.mp3');
      h.fs.addFile('$root/Voices/c.mp3');
      h.fs.addFile('/storage/emulated/0/WhatsApp/n.opus');
      h.media!.index(h.fs, '/storage/emulated/0/WhatsApp/n.opus');
      final r = await h.scan(
        cfg: const ScanConfig(roots: [root], blacklist: ['$root/Voice', '/sdcard/WhatsApp/']),
      );
      expect(r.added, 2);
      expect(r.skippedExcluded, 1, reason: 'the walk prunes; only the MediaStore entry is counted');
      expect(h.store.present.map((t) => t.path), containsAll(['$root/Voice Recorder/b.mp3', '$root/Voices/c.mp3']));
    });

    test('a blacklisted root is not walked at all', () async {
      h.fs.addFile('$root/a.mp3');
      final r = await h.scan(
        cfg: const ScanConfig(roots: [root], blacklist: [root]),
      );
      expect(r.added, 0);
      expect(h.fs.listCalls, 0);
    });

    test('.nomedia folders are skipped unless selected as a root', () async {
      h.fs.addFile('$root/Hidden/.nomedia');
      h.fs.addFile('$root/Hidden/a.mp3');
      h.fs.addFile('$root/Hidden/deep/b.mp3');
      h.fs.addFile('/storage/emulated/0/Telegram/.nomedia');
      h.fs.addFile('/storage/emulated/0/Telegram/t.mp3');
      final r = await h.scan(cfg: const ScanConfig(roots: [root, '/storage/emulated/0/Telegram']));
      expect(h.store.present.map((t) => t.path), ['/storage/emulated/0/Telegram/t.mp3']);
      expect(r.added, 1);
      final r2 = await h.scan(cfg: const ScanConfig(roots: [root], respectNoMedia: false));
      expect(r2.added, 2);
    });

    test('minimum duration: MediaStore duration avoids reading tags; tag duration also checked', () async {
      h.fs.addFile('/storage/emulated/0/Notifications/ding.ogg');
      h.media!.index(h.fs, '/storage/emulated/0/Notifications/ding.ogg', durationMs: 3 * sec);
      h.fs.addFile('$root/voice.amr');
      h.tags.tags['$root/voice.amr'] = const TagData(durationMs: 29 * sec);
      h.fs.addFile('$root/song.mp3');
      h.tags.tags['$root/song.mp3'] = const TagData(durationMs: 30 * sec);
      h.fs.addFile('$root/unknown.wav');
      h.tags.tags['$root/unknown.wav'] = const TagData();
      final r = await h.scan();
      expect(r.skippedTooShort, 2);
      expect(r.skipped, 2);
      expect(r.added, 2, reason: 'exactly 30 s and unknown duration are kept');
      expect(h.tags.reads, isNot(contains('/storage/emulated/0/Notifications/ding.ogg')));
    });

    test('configurable minimum duration', () async {
      h.fs.addFile('$root/short.mp3');
      h.tags.tags['$root/short.mp3'] = const TagData(durationMs: 10 * sec);
      final r = await h.scan(
        cfg: const ScanConfig(roots: [root], minDurationMs: 5 * sec),
      );
      expect(r.added, 1);
    });

    test('a known track that becomes too short after re-read is removed', () async {
      h.fs.addFile('$root/a.mp3');
      await h.scan();
      h.fs.rewrite('$root/a.mp3', 'trimmed'.codeUnits);
      h.tags.tags['$root/a.mp3'] = const TagData(durationMs: 5 * sec);
      final r = await h.scan(mode: ScanMode.full);
      expect(r.skippedTooShort, 1);
      expect(r.removed, 1);
    });
  });

  group('formats', () {
    test('m4p is included but DRM-protected; playlists and unknown files are not tracks', () async {
      h.fs.addFile('$root/itunes.m4p');
      h.fs.addFile('$root/lists/mix.m3u8');
      h.fs.addFile('$root/lists/old.M3U');
      h.fs.addFile('$root/video.mp4');
      h.fs.addFile('$root/a.ape');
      h.fs.addFile('$root/b.dsf');
      final r = await h.scan();
      expect(r.added, 3);
      expect(h.store.byPath('$root/itunes.m4p').drmProtected, isTrue);
      expect(h.store.byPath('$root/a.ape').drmProtected, isFalse);
      expect(r.playlistPaths, ['$root/lists/mix.m3u8', '$root/lists/old.M3U']);
    });

    test('tag reader DRM flag is honoured', () async {
      h.fs.addFile('$root/x.m4a');
      h.tags.tags['$root/x.m4a'] = const TagData(durationMs: minute, drmProtected: true, codec: 'alac');
      await h.scan();
      final t = h.store.byPath('$root/x.m4a');
      expect(t.drmProtected, isTrue);
      expect(t.format, 'alac');
    });

    test('ReplayGain tags are carried onto the track', () async {
      h.fs.addFile('$root/rg.mp3');
      h.tags.tags['$root/rg.mp3'] = const TagData(
        durationMs: minute,
        rgTrackGain: -6.5,
        rgAlbumGain: -4,
        rgTrackPeak: 0.97,
        rgAlbumPeak: 1,
      );
      await h.scan();
      final t = h.store.byPath('$root/rg.mp3');
      expect([t.rgTrackGain, t.rgAlbumGain, t.rgTrackPeak, t.rgAlbumPeak], [-6.5, -4.0, 0.97, 1.0]);
    });

    test('MediaStore entries that are not audio files are ignored', () async {
      h.fs.addFile('/storage/emulated/0/DCIM/v.3gp');
      h.media!.index(h.fs, '/storage/emulated/0/DCIM/v.3gp');
      expect((await h.scan()).added, 0);
    });
  });

  group('covers', () {
    test('embedded beats external; external is case-insensitive with priority', () async {
      h.fs.addFile('$root/A/a.mp3');
      h.fs.addFile('$root/A/FRONT.jpg');
      h.fs.addFile('$root/A/Cover.Jpg');
      h.fs.addFile('$root/B/b.mp3');
      h.fs.addFile('$root/B/folder.jpg');
      h.fs.addFile('$root/C/c.mp3');
      h.tags.tags['$root/C/c.mp3'] = const TagData(durationMs: minute, hasEmbeddedCover: true);
      h.fs.addFile('$root/C/cover.jpg');
      h.fs.addFile('$root/D/d.mp3');
      h.fs.addFile('$root/D/back.jpg');
      await h.scan();
      expect(h.store.byPath('$root/A/a.mp3').coverRef, '$root/A/Cover.Jpg');
      expect(h.store.byPath('$root/B/b.mp3').coverRef, '$root/B/folder.jpg');
      expect(h.store.byPath('$root/C/c.mp3').coverRef, embeddedCoverRef);
      expect(h.store.byPath('$root/D/d.mp3').coverRef, isNull);
    });

    test('MediaStore-only files get covers from a listing of their folder', () async {
      h.fs.addFile('/storage/emulated/0/Podcasts/p.mp3');
      h.fs.addFile('/storage/emulated/0/Podcasts/cover.jpg');
      h.fs.addFile('/storage/emulated/0/Gone/q.mp3');
      h.media!.index(h.fs, '/storage/emulated/0/Podcasts/p.mp3');
      h.media!.index(h.fs, '/storage/emulated/0/Gone/q.mp3');
      h.fs.failList.add('/storage/emulated/0/Gone');
      await h.scan();
      expect(h.store.byPath('/storage/emulated/0/Podcasts/p.mp3').coverRef, '/storage/emulated/0/Podcasts/cover.jpg');
      expect(h.store.byPath('/storage/emulated/0/Gone/q.mp3').coverRef, isNull);
    });
  });

  group('errors', () {
    test('one bad file does not stop the scan', () async {
      for (var i = 0; i < 10; i++) {
        h.fs.addFile('$root/f$i.mp3');
      }
      h.tags.failing.add('$root/f3.mp3');
      h.fs.failHead.add('$root/f5.mp3');
      h.fs.addFile('$root/sub/s.mp3');
      h.fs.failStat.add('$root/f7.mp3');
      h.fs.failList.add('$root/sub');
      final r = await h.scan();
      expect(r.added, 7);
      expect(r.errors.map((e) => e.path), containsAll(['$root/f3.mp3', '$root/f5.mp3', '$root/f7.mp3', '$root/sub']));
      expect(r.errors.first.toString(), contains('ScanError('));
      expect(r.toString(), contains('+7'));
    });

    test('a file that failed is retried on the next incremental scan', () async {
      h.fs.addFile('$root/a.mp3');
      h.tags.failing.add('$root/a.mp3');
      await h.scan();
      h.tags.failing.clear();
      expect((await h.scan()).added, 1);
    });

    test('a store failure propagates and the scanner can run again', () async {
      h.fs.addFile('$root/a.mp3');
      final s = LibraryScanner(store: _FailingStore(), fileSystem: h.fs, tagReader: h.tags);
      await expectLater(s.scan(h.config), throwsStateError);
      expect(s.isScanning, isFalse);
    });

    test('concurrent scan() on one scanner is rejected', () async {
      h.fs.addFile('$root/a.mp3');
      final f = h.scan();
      expect(h.scanner.isScanning, isTrue);
      await expectLater(h.scan(), throwsStateError);
      await f;
    });
  });

  group('batching and progress', () {
    test('upserts are batched by batchSize and removals too', () async {
      for (var i = 0; i < 23; i++) {
        h.fs.addFile('$root/f${i.toString().padLeft(2, '0')}.mp3');
      }
      final cfg = const ScanConfig(roots: [root], batchSize: 5, concurrency: 3);
      final r = await h.scan(cfg: cfg);
      expect(r.added, 23);
      expect(h.store.batchSizes, [5, 5, 5, 5, 3]);
      for (var i = 0; i < 12; i++) {
        h.fs.remove('$root/f${i.toString().padLeft(2, '0')}.mp3');
      }
      h.store.markedMissing.clear();
      final calls = <int>[];
      final s = LibraryScanner(store: _CountingStore(h.store, calls), fileSystem: h.fs, tagReader: h.tags);
      expect((await s.scan(cfg)).removed, 12);
      expect(calls, [5, 5, 2]);
    });

    test('default batch size is 500', () async {
      for (var i = 0; i < 1203; i++) {
        h.fs.addFile('$root/d${i ~/ 100}/f$i.mp3');
      }
      final r = await h.scan();
      expect(r.added, 1203);
      expect(h.store.batchSizes, [500, 500, 203]);
    });

    test('progress: enumerating → processing (counter) → finishing → done', () async {
      h.fs.addFile('$root/a.mp3');
      h.fs.addFile('$root/b.mp3');
      h.fs.addFile('$root/c.mp3');
      final events = <ScanProgress>[];
      final sub = h.scanner.progress.listen(events.add);
      await h.scan();
      await Future<void>.delayed(Duration.zero);
      await sub.cancel();
      expect(events.first, const ScanProgress(ScanPhase.enumerating, 0, 0));
      expect(events.first.fraction, isNull);
      final processing = events.where((e) => e.phase == ScanPhase.processing).toList();
      expect(processing.map((e) => e.processed), [0, 1, 2, 3]);
      expect(processing.last, const ScanProgress(ScanPhase.processing, 3, 3, '$root/c.mp3'));
      expect(processing.last.fraction, 1.0);
      expect(processing.last.toString(), contains('processing 3/3'));
      expect(processing.last.hashCode, const ScanProgress(ScanPhase.processing, 3, 3, '$root/c.mp3').hashCode);
      expect(events.any((e) => e.phase == ScanPhase.enumerating && e.currentPath == root), isTrue);
      expect(events[events.length - 2].phase, ScanPhase.finishing);
      expect(events.last, const ScanProgress(ScanPhase.done, 3, 3));
    });

    test('10 000 unchanged files: rescan reads nothing', () async {
      for (var i = 0; i < 10000; i++) {
        h.fs.addFile('$root/d${i ~/ 50}/f$i.mp3');
      }
      final sw = Stopwatch()..start();
      expect((await h.scan()).added, 10000);
      h.tags.reads.clear();
      h.fs.headCalls = 0;
      final r = await h.scan();
      sw.stop();
      expect(r.unchanged, 10000);
      expect(h.tags.reads, isEmpty);
      expect(h.fs.headCalls, 0);
      expect(sw.elapsed, lessThan(const Duration(seconds: 30)));
    });

    test('dispose closes the progress stream', () async {
      final done = Completer<void>();
      h.scanner.progress.listen(null, onDone: done.complete);
      await h.scanner.dispose();
      await done.future;
      h.fs.addFile('$root/a.mp3');
      expect((await h.scan()).added, 1, reason: 'still works, just no progress');
    });
  });
}

class _VanishingFs implements FileSystemPort {
  _VanishingFs(this.inner, this.vanished);
  final FakeFileSystem inner;
  final String vanished;

  @override
  Future<bool> exists(String path) => inner.exists(path);
  @override
  Future<List<FsChild>> listDir(String dir) => inner.listDir(dir);
  @override
  Future<Uint8List> readHead(String path, int maxBytes) => inner.readHead(path, maxBytes);
  @override
  Future<FsStat?> stat(String path) async => path == vanished ? null : inner.stat(path);
}

class _FailingStore extends InMemoryScanStore {
  @override
  Future<void> upsertTracks(List<ScannedTrack> batch) async => throw StateError('disk full');
}

class _CountingStore extends InMemoryScanStore {
  _CountingStore(this.inner, this.calls);
  final InMemoryScanStore inner;
  final List<int> calls;

  @override
  Future<List<Track>> loadTracks() => inner.loadTracks();
  @override
  Future<Map<String, int>> loadFolderMtimes() => inner.loadFolderMtimes();
  @override
  Future<Map<String, int>> ensureFolders(Map<String, int?> m) => inner.ensureFolders(m);
  @override
  Future<void> markMissing(List<int> ids) {
    calls.add(ids.length);
    return inner.markMissing(ids);
  }
}
