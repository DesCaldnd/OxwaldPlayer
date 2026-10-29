import 'package:oxwald_core/oxwald_core.dart';
import 'package:oxwald_library/oxwald_library.dart';
import 'package:test/test.dart';

import 'helpers.dart';

const day = 24 * 60 * 60 * 1000;
const now = 1000 * day;

PlayEvent play(int trackId, int startedAt, {bool counted = true}) => PlayEvent(
  id: '$trackId-$startedAt-$counted',
  trackId: trackId,
  startedAt: startedAt,
  endedAt: startedAt + 1000,
  playedMs: counted ? 60000 : 1000,
  durationMs: 200000,
  endReason: EndReason.completed,
  source: PlaySource.library,
);

void main() {
  const eval = AutoPlaylistEvaluator();
  List<int> ids(List<Track> l) => [for (final x in l) x.id];

  group('AutoRule serialization', () {
    test('defaults per kind', () {
      expect(AutoRule.defaults(AutoPlaylistKind.liked).limit, isNull);
      final recent = AutoRule.defaults(AutoPlaylistKind.recentlyAdded);
      expect((recent.days, recent.limit), (30, 200));
      final freq = AutoRule.defaults(AutoPlaylistKind.frequent);
      expect((freq.days, freq.minPlays, freq.limit), (90, 3, 100));
      expect(freq.needsEvents, isTrue);
      expect(freq.needsMoods, isFalse);
      expect(AutoRule.defaults(AutoPlaylistKind.neverPlayed).limit, isNull);
      final calm = AutoRule.defaults(AutoPlaylistKind.moodCalm);
      expect(calm.limit, 100);
      expect(calm.needsMoods, isTrue);
      expect(calm.needsEvents, isFalse);
    });

    test('round trip of every kind', () {
      for (final k in AutoPlaylistKind.values) {
        final r = AutoRule.defaults(k);
        expect(AutoRule.decode(r.encode()), r);
        expect(AutoRule.decode(r.encode()).hashCode, r.hashCode);
      }
      const custom = AutoRule(AutoPlaylistKind.frequent, days: 7, minPlays: 1, limit: 5);
      expect(custom.encode(), '{"v":1,"type":"frequent","days":7,"min_plays":1,"limit":5}');
      expect(AutoRule.decode(custom.encode()), custom);
      expect(custom.toString(), contains('"frequent"'));
      expect(AutoRule.defaults(AutoPlaylistKind.liked).encode(), '{"v":1,"type":"liked"}');
    });

    test('decoding fills defaults, keeps explicit nulls, missing v = 1', () {
      expect(AutoRule.decode('{"type":"recent"}'), AutoRule.defaults(AutoPlaylistKind.recentlyAdded));
      expect(AutoRule.decode('{"v":1,"type":"recent","limit":null}')!.limit, isNull);
    });

    test('invalid input, unknown type and newer versions decode to null', () {
      for (final s in [
        null,
        '',
        '  ',
        'not json',
        '[1]',
        '{"v":2,"type":"liked"}',
        '{"v":0,"type":"liked"}',
        '{"v":"1","type":"liked"}',
        '{"v":1,"type":"smart"}',
        '{"v":1,"type":5}',
        '{"v":1}',
        '{"v":1,"type":"recent","days":"x"}',
      ]) {
        expect(AutoRule.decode(s), isNull, reason: s);
      }
    });

    test('kind ids and moods', () {
      expect(AutoPlaylistKind.byId('mood_sad'), AutoPlaylistKind.moodSad);
      expect(AutoPlaylistKind.byId('nope'), isNull);
      expect(AutoPlaylistKind.moodEnergetic.mood, MoodKind.energetic);
      expect(AutoPlaylistKind.liked.mood, isNull);
      expect(AutoPlaylistKind.values.map((k) => k.id).toSet(), hasLength(AutoPlaylistKind.values.length));
    });
  });

  group('evaluation', () {
    final tracks = [
      t(1, '/1', addedAt: now - 1 * day),
      t(2, '/2', addedAt: now - 10 * day),
      t(3, '/3', addedAt: now - 31 * day),
      t(4, '/4', addedAt: now - 1 * day, hidden: true),
      t(5, '/5', addedAt: now - 2 * day, kind: TrackKind.book),
      t(6, '/6', addedAt: now - 30 * day),
      t(7, '/7', addedAt: now - 1 * day),
    ];

    test('liked: newest like first, undated likes last by newest added', () {
      final r = eval.evaluate(
        AutoRule.defaults(AutoPlaylistKind.liked),
        AutoPlaylistInputs(
          tracks: tracks,
          nowMs: now,
          ratings: {
            1: Rating.like,
            2: Rating.like,
            3: Rating.like,
            4: Rating.like,
            5: Rating.like,
            6: Rating.dislike,
            7: Rating.like,
          },
          likedAt: {3: now - day, 2: now - 2 * day},
        ),
      );
      expect(ids(r), [3, 2, 7, 1]);
    });

    test('recently added: window and limit, newest first, ties by id desc', () {
      final rule = AutoRule.defaults(AutoPlaylistKind.recentlyAdded);
      final inputs = AutoPlaylistInputs(tracks: tracks, nowMs: now);
      expect(ids(eval.evaluate(rule, inputs)), [7, 1, 2, 6]);
      expect(ids(eval.evaluate(const AutoRule(AutoPlaylistKind.recentlyAdded, days: 5, limit: 1), inputs)), [7]);
      // days null → 30.
      expect(ids(eval.evaluate(const AutoRule(AutoPlaylistKind.recentlyAdded), inputs)), [7, 1, 2, 6]);
    });

    test('frequent: counted listens in last 90 days, min 3, ties by last play then id', () {
      final events = [
        for (var i = 0; i < 5; i++) play(1, now - i * day),
        for (var i = 0; i < 3; i++) play(2, now - (i + 1) * day),
        for (var i = 0; i < 3; i++) play(3, now - i * day),
        for (var i = 0; i < 3; i++) play(6, now - i * day),
        play(7, now), play(7, now - day), play(7, now - 100 * day), // old one outside window
        play(7, now - 2 * day, counted: false),
        play(7, now + day), // future events are ignored
        for (var i = 0; i < 9; i++) play(4, now), // hidden
        for (var i = 0; i < 9; i++) play(5, now), // book
      ];
      final inputs = AutoPlaylistInputs(tracks: tracks, nowMs: now, events: events);
      expect(ids(eval.evaluate(AutoRule.defaults(AutoPlaylistKind.frequent), inputs)), [1, 3, 6, 2]);
      expect(ids(eval.evaluate(const AutoRule(AutoPlaylistKind.frequent), inputs)), [1, 3, 6, 2]);
      expect(ids(eval.evaluate(const AutoRule(AutoPlaylistKind.frequent, days: 1, minPlays: 1, limit: 3), inputs)), [
        1,
        3,
        6,
      ]);
    });

    test('never played: music only, no stats plays and no counted events', () {
      final r = eval.evaluate(
        AutoRule.defaults(AutoPlaylistKind.neverPlayed),
        AutoPlaylistInputs(
          tracks: tracks,
          nowMs: now,
          playCounts: {1: 2, 2: 0},
          events: [play(3, now), play(6, now, counted: false)],
        ),
      );
      expect(ids(r), [7, 2, 6]);
    });

    test('moods: gated, ranked by score, capped', () {
      final moods = {
        1: const MoodProfile(valence: 5, arousal: 2, relaxed: 0.9, aggressive: 0.1, party: 0.1),
        2: const MoodProfile(valence: 5, arousal: 3, relaxed: 0.7),
        3: const MoodProfile(valence: 6, arousal: 8, party: 0.8, relaxed: 0.1),
        6: const MoodProfile(valence: 2, arousal: 3, sad: 0.9, happy: 0.1, relaxed: 0.6),
        7: const MoodProfile(valence: 7, arousal: 7, aggressive: 0.2, party: 0.2),
        4: const MoodProfile(valence: 5, arousal: 1, relaxed: 1), // hidden
      };
      final inputs = AutoPlaylistInputs(tracks: tracks, nowMs: now, moods: moods);
      expect(ids(eval.evaluate(AutoRule.defaults(AutoPlaylistKind.moodCalm), inputs)), [1, 2, 6]);
      expect(ids(eval.evaluate(AutoRule.defaults(AutoPlaylistKind.moodEnergetic), inputs)), [3, 7]);
      expect(ids(eval.evaluate(AutoRule.defaults(AutoPlaylistKind.moodSad), inputs)), [6]);
      expect(ids(eval.evaluate(const AutoRule(AutoPlaylistKind.moodCalm, limit: 1), inputs)), [1]);
    });

    test('mood ties broken by id', () {
      const m = MoodProfile(valence: 5, arousal: 2, relaxed: 0.8);
      final r = eval.evaluate(
        AutoRule.defaults(AutoPlaylistKind.moodCalm),
        AutoPlaylistInputs(tracks: tracks, nowMs: now, moods: {7: m, 1: m, 2: m}),
      );
      expect(ids(r), [1, 2, 7]);
    });
  });
}
