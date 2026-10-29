import 'package:oxwald_library/oxwald_library.dart';
import 'package:test/test.dart';

void main() {
  group('PathNormalizer', () {
    const n = PathNormalizer();
    test('collapses slashes, dots and trailing slash', () {
      expect(n.normalize('/storage//emulated/0/./Music/../Music/a.mp3'), '/storage/emulated/0/Music/a.mp3');
      expect(n.normalize(r'\storage\1234-ABCD\x.mp3'), '/storage/1234-ABCD/x.mp3');
      expect(n.normalize('/a/b/'), '/a/b');
      expect(n.normalize('/../a'), '/a');
      expect(n.normalize(''), '/');
    });
    test('maps primary storage aliases on whole segments', () {
      expect(n.normalize('/sdcard/Music/a.mp3'), '/storage/emulated/0/Music/a.mp3');
      expect(n.normalize('/sdcard'), '/storage/emulated/0');
      expect(n.normalize('/storage/self/primary/Download/x.mp3'), '/storage/emulated/0/Download/x.mp3');
      expect(n.normalize('/mnt/sdcard/x.mp3'), '/storage/emulated/0/x.mp3');
      expect(n.normalize('/sdcard2/x.mp3'), '/sdcard2/x.mp3');
      expect(const PathNormalizer(aliases: {}).normalize('/sdcard/x'), '/sdcard/x');
    });
  });

  test('isSameOrUnder', () {
    expect(isSameOrUnder('/a/b/c.mp3', '/a/b'), isTrue);
    expect(isSameOrUnder('/a/b', '/a/b'), isTrue);
    expect(isSameOrUnder('/a/bc/x.mp3', '/a/b'), isFalse);
    expect(isSameOrUnder('/x', '/a'), isFalse);
    expect(isSameOrUnder('/x', '/'), isTrue);
  });

  test('path parts', () {
    expect(parentDir('/a/b.mp3'), '/a');
    expect(parentDir('/b.mp3'), '/');
    expect(parentDir('b.mp3'), '/');
    expect(baseName('/a/b.mp3'), 'b.mp3');
    expect(extensionOf('/a/B.FLAC'), 'flac');
    expect(extensionOf('/a/.nomedia'), '');
    expect(extensionOf('/a/noext'), '');
    expect(stem('/a/song.v2.mp3'), 'song.v2');
    expect(stem('/a/.hidden'), '.hidden');
  });

  group('AudioFormats', () {
    test('categorize all §3.2 extensions', () {
      for (final e in [
        'mp3', 'aac', 'm4a', 'flac', 'ogg', 'opus', 'wav', 'amr', 'mka', 'm4b', //
        'ape', 'wv', 'wma', 'ac3', 'eac3', 'dts', 'tta', 'aiff', 'aif', 'dsf', 'dff', 'mpc', 'm4p',
      ]) {
        expect(AudioFormats.categorize('/x/a.${e.toUpperCase()}'), FileCategory.audio, reason: e);
        expect(AudioFormats.audioExtensions, contains(e));
      }
      expect(AudioFormats.categorize('/x/a.m3u'), FileCategory.playlist);
      expect(AudioFormats.categorize('/x/a.M3U8'), FileCategory.playlist);
      expect(AudioFormats.categorize('/x/a.jpg'), FileCategory.other);
      expect(AudioFormats.categorize('/x/a'), FileCategory.other);
    });
    test('engines', () {
      expect(AudioFormats.engineFor('/a.mp3'), DecoderEngine.exoPlayer);
      expect(AudioFormats.engineFor('/a.m4a', codec: 'aac'), DecoderEngine.exoPlayer);
      expect(AudioFormats.engineFor('/a.m4a', codec: 'ALAC'), DecoderEngine.ffmpeg);
      expect(AudioFormats.engineFor('/a.ac3'), DecoderEngine.ffmpeg);
      expect(AudioFormats.engineFor('/a.mp4', codec: 'TrueHD'), DecoderEngine.ffmpeg);
      for (final e in AudioFormats.mediaKitExtensions) {
        expect(AudioFormats.engineFor('/a.$e'), DecoderEngine.mediaKit, reason: e);
        expect(AudioFormats.categorize('/a.$e'), FileCategory.audio);
      }
      expect(AudioFormats.engineFor('/a.m4p'), DecoderEngine.none);
      expect(AudioFormats.isDrmProtected('/a.M4P'), isTrue);
      expect(AudioFormats.isDrmProtected('/a.m4a'), isFalse);
    });
    test('pickCover', () {
      expect(AudioFormats.pickCover(['a.mp3', 'FRONT.JPG', 'Folder.jpg']), 'Folder.jpg');
      expect(AudioFormats.pickCover(['front.jpg', 'COVER.jpg']), 'COVER.jpg');
      expect(AudioFormats.pickCover(['cover.png']), isNull);
    });
  });

  test('ScanResult and ScanProgress helpers', () {
    const r = ScanResult(mode: ScanMode.full, skippedExcluded: 2, skippedTooShort: 3);
    expect(r.skipped, 5);
    expect(r.toString(), contains('full'));
    expect(const ScanProgress(ScanPhase.processing, 1, 4).fraction, 0.25);
    expect(const ScanProgress(ScanPhase.done, 0, 0) == const ScanProgress(ScanPhase.done, 0, 1), isFalse);
    expect(const ScanError('/p', 'm').toString(), 'ScanError(/p: m)');
  });
}
