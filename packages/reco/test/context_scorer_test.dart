import 'package:oxwald_core/oxwald_core.dart';
import 'package:oxwald_reco/oxwald_reco.dart';
import 'package:oxwald_stats/oxwald_stats.dart';
import 'package:test/test.dart';

import 'helpers.dart';

void main() {
  List<PlayEvent> listens(int track, ListeningContext c, int n) => [
    for (var i = 0; i < n; i++) play(track, i * h, context: c),
  ];

  test('own profile: higher in its usual context, lower elsewhere, in [0,1]', () {
    final profiles = buildContextProfiles(listens(1, ctxEveningHome, 20));
    final s = LiftContextScorer(profiles);
    final pe = s.finishProbability(1, ctxEveningHome);
    final pm = s.finishProbability(1, ctxMorningWork);
    expect(pe, greaterThan(0.6));
    expect(pm, lessThan(0.5));
    expect(pe, inInclusiveRange(0, 1));
    expect(pm, inInclusiveRange(0, 1));
  });

  test('no data → 0.5; more listens → more confident', () {
    final s = LiftContextScorer({});
    expect(s.finishProbability(1, ctxEveningHome), 0.5);
    expect(LiftContextScorer.probabilityFor(ContextProfile.empty, ctxEveningHome), 0.5);
    final few = ContextProfile.fromEvents(listens(1, ctxEveningHome, 3));
    final many = ContextProfile.fromEvents(listens(1, ctxEveningHome, 50));
    expect(
      LiftContextScorer.probabilityFor(many, ctxEveningHome),
      greaterThan(LiftContextScorer.probabilityFor(few, ctxEveningHome)),
    );
  });

  test('profile without any feature known in the context → 0.5', () {
    // Only weather/place observed, current context has neither.
    const p = ContextProfile({
      ContextFeature.place: [5, 0, 0, 0, 0, 0],
    }, total: 5);
    const c = ListeningContext(
      dayPart: DayPart.day,
      hour: 12,
      dayType: DayType.weekend,
      season: Season.summer,
      dayOfYear: 1,
    );
    expect(LiftContextScorer.probabilityFor(p, c), 0.5);
  });

  test('track without history borrows from nearest neighbours', () {
    final vectors = {
      1: TrackVectors.of([1, 0], [1, 0]),
      2: TrackVectors.of([0.9, 0.1], [1, 0]),
      3: TrackVectors.of([0, 1], [0, 1]),
      4: TrackVectors.of([0.95, 0.05], [1, 0]), // no history
      5: TrackVectors.of([1, 0], [1, 0]), // own history too thin (1 listen)
    };
    final events = [
      ...listens(1, ctxEveningHome, 10),
      ...listens(2, ctxEveningHome, 10),
      ...listens(3, ctxMorningWork, 10),
      ...listens(5, ctxMorningWork, 1),
    ];
    final s = LiftContextScorer(buildContextProfiles(events), vectors: vectors, neighbours: 2);
    expect(s.finishProbability(4, ctxEveningHome), greaterThan(0.55));
    expect(s.finishProbability(4, ctxMorningWork), lessThan(s.finishProbability(4, ctxEveningHome) - 0.1));
    expect(s.profileOf(5).total, greaterThan(1)); // blended from 1 and 2
    expect(identical(s.profileOf(4), s.profileOf(4)), isTrue); // cached
    // Unknown track without vectors: empty / own thin profile.
    expect(s.profileOf(99).total, 0);
  });

  test('neighbours all dissimilar → falls back to own profile', () {
    final vectors = {
      1: TrackVectors.of([1, 0], [1, 0]),
      2: TrackVectors.of([-1, 0], [-1, 0]),
    };
    final events = [...listens(1, ctxEveningHome, 10), ...listens(2, ctxMorningWork, 1)];
    final s = LiftContextScorer(buildContextProfiles(events), vectors: vectors);
    expect(s.profileOf(2).total, 1);
  });

  test('neutral scorer', () => expect(const NeutralContextScorer().finishProbability(1, ctxEveningHome), 0.5));
}
