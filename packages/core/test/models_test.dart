import 'package:oxwald_core/oxwald_core.dart';
import 'package:test/test.dart';

Track _t({int id = 1, String artist = 'A', String albumArtist = 'AA'}) => Track(
      id: id,
      path: '/music/Artist/song.mp3',
      size: 100,
      mtime: 1,
      durationMs: 200000,
      title: 'Song',
      artist: artist,
      albumArtist: albumArtist,
      addedAt: 0,
    );

void main() {
  group('Track', () {
    test('derived getters', () {
      final t = _t();
      expect(t.fileName, 'song.mp3');
      expect(t.directory, '/music/Artist');
      expect(t.displayArtist, 'A');
      expect(_t(artist: '').displayArtist, 'AA');
      expect(t.isBook, isFalse);
      expect(t.copyWith(kind: TrackKind.book).isBook, isTrue);
      expect(t.copyWith(path: 'x').fileName, 'x');
      expect(t.copyWith(path: '/x').directory, '/');
      expect(t.toString(), contains('Song'));
    });
    test('equality and copyWith', () {
      expect(_t(), _t());
      expect(_t().hashCode, _t().hashCode);
      expect(_t(), isNot(_t(id: 2)));
      final c = _t().copyWith(
        id: 9, path: '/p', size: 2, mtime: 3, headHash: 'h', durationMs: 4, title: 't',
        artist: 'a', albumArtist: 'b', album: 'c', year: 2000, genre: 'g', trackNo: 1,
        discNo: 1, format: 'mp3', bitrate: 320, sampleRate: 44100, coverRef: 'cv',
        folderId: 5, kindManual: true, hidden: true, drmProtected: true, addedAt: 7,
        rgTrackGain: -6.5, rgAlbumGain: -5, rgTrackPeak: 0.9, rgAlbumPeak: 1,
      );
      expect([c.rgTrackGain, c.rgAlbumGain, c.rgTrackPeak, c.rgAlbumPeak], [-6.5, -5, 0.9, 1]);
      expect(c, isNot(c.copyWith(rgAlbumPeak: 0.5)));
      expect(c, isNot(c.copyWith(rgTrackPeak: 0.5)));
      expect(c, isNot(c.copyWith(rgAlbumGain: 0.5)));
      expect(c, isNot(c.copyWith(rgTrackGain: 0.5)));
      expect(c.id, 9);
      expect(c.headHash, 'h');
      expect(c.hidden && c.kindManual && c.drmProtected, isTrue);
      expect(c, c.copyWith());
    });
  });

  group('counted listen', () {
    test('30 s or 50%, whichever is smaller', () {
      expect(isCountedListen(playedMs: 30000, durationMs: 200000), isTrue);
      expect(isCountedListen(playedMs: 29999, durationMs: 200000), isFalse);
      expect(isCountedListen(playedMs: 10000, durationMs: 20000), isTrue);
      expect(isCountedListen(playedMs: 9999, durationMs: 20000), isFalse);
      expect(isCountedListen(playedMs: 30000, durationMs: 0), isTrue);
    });
    test('play event flags', () {
      const e = PlayEvent(
        id: 'u', trackId: 1, startedAt: 0, endedAt: 10000, playedMs: 10000,
        durationMs: 200000, endReason: EndReason.next, source: PlaySource.library,
      );
      expect(e.counted, isFalse);
      expect(e.quickSkip, isTrue);
      const e2 = PlayEvent(
        id: 'u', trackId: 1, startedAt: 0, endedAt: 10000, playedMs: 10000,
        durationMs: 200000, endReason: EndReason.completed, source: PlaySource.library,
      );
      expect(e2.quickSkip, isFalse);
    });
  });

  group('Rating', () {
    test('toggle and fromValue', () {
      expect(Rating.none.toggle(Rating.like), Rating.like);
      expect(Rating.like.toggle(Rating.like), Rating.none);
      expect(Rating.like.toggle(Rating.dislike), Rating.dislike);
      expect(Rating.fromValue(-1), Rating.dislike);
      expect(Rating.fromValue(7), Rating.none);
    });
  });

  group('Book', () {
    const b = Book(id: 1, title: 'B', totalMs: 1000, positionMs: 470, updatedAt: 0);
    test('progress and remaining', () {
      expect(b.progress, closeTo(0.47, 1e-9));
      expect(b.remainingMsAt(1.0), 530);
      expect(b.remainingMsAt(1.25), 424);
      expect(b.remainingMsAt(0), 0);
      expect(const Book(id: 1, title: 'B', totalMs: 0, updatedAt: 0).progress, 0);
      final c = b.copyWith(
        title: 'C', author: 'a', cover: 'c', totalMs: 2000, speed: 1.5,
        status: BookStatus.finished, positionMs: 1, chapterIdx: 2, updatedAt: 3,
      );
      expect(c.status, BookStatus.finished);
      expect(c.chapterIdx, 2);
      expect(b.copyWith().title, 'B');
    });
    test('chapter and bookmark', () {
      const ch = BookChapter(bookId: 1, idx: 0, title: 'x', startMs: 100, endMs: 600);
      expect(ch.durationMs, 500);
      const bm = Bookmark(id: 1, bookId: 1, positionMs: 5, createdAt: 0);
      expect(bm.note, '');
    });
  });

  group('ListeningContext', () {
    const c = ListeningContext(
      dayPart: DayPart.evening, hour: 20, dayType: DayType.workday,
      season: Season.autumn, dayOfYear: 300,
    );
    test('copyWith and equality', () {
      final d = c.copyWith(weather: Weather.rain, temperatureBucket: 2, isDark: true,
          place: Place.home, output: AudioOutput.car);
      expect(d.weather, Weather.rain);
      expect(d, d.copyWith());
      expect(d.hashCode, d.copyWith().hashCode);
      expect(c == d, isFalse);
    });
  });
}
