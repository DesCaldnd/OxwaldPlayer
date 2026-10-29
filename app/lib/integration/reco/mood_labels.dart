import 'package:oxwald_ml/oxwald_ml.dart';

/// One of the 56 MTG-Jamendo mood/theme classes (manifest order, `MoodVector.themeOffset + index` in the raw vector).
class JamendoTag {
  const JamendoTag(this.id, this.ru, {this.isMood = true});

  /// Class label of the manifest (`dark`, `epic`…), also the English label.
  final String id;

  /// Short Russian label in the neuter form that agrees with «настроение» («тёмное · эпичное»); themes are nouns.
  final String ru;

  /// A mood (adjective-like) rather than a theme/usage (`film`, `advertising`, `sport`…). The badge ranks moods only.
  final bool isMood;

  String label(String language) => language == 'ru' ? ru : id;
}

/// The 56 classes in `mtg_jamendo_moodtheme` manifest order.
const List<JamendoTag> jamendoTags = [
  JamendoTag('action', 'экшн', isMood: false),
  JamendoTag('adventure', 'приключенческое', isMood: false),
  JamendoTag('advertising', 'реклама', isMood: false),
  JamendoTag('background', 'фоновое', isMood: false),
  JamendoTag('ballad', 'балладное'),
  JamendoTag('calm', 'спокойное'),
  JamendoTag('children', 'детское', isMood: false),
  JamendoTag('christmas', 'рождественское', isMood: false),
  JamendoTag('commercial', 'коммерческое', isMood: false),
  JamendoTag('cool', 'клёвое'),
  JamendoTag('corporate', 'корпоративное', isMood: false),
  JamendoTag('dark', 'тёмное'),
  JamendoTag('deep', 'глубокое'),
  JamendoTag('documentary', 'документальное', isMood: false),
  JamendoTag('drama', 'драма', isMood: false),
  JamendoTag('dramatic', 'драматичное'),
  JamendoTag('dream', 'мечтательное'),
  JamendoTag('emotional', 'эмоциональное'),
  JamendoTag('energetic', 'энергичное'),
  JamendoTag('epic', 'эпичное'),
  JamendoTag('fast', 'быстрое'),
  JamendoTag('film', 'кино', isMood: false),
  JamendoTag('fun', 'весёлое'),
  JamendoTag('funny', 'смешное'),
  JamendoTag('game', 'игровое', isMood: false),
  JamendoTag('groovy', 'грувовое'),
  JamendoTag('happy', 'радостное'),
  JamendoTag('heavy', 'тяжёлое'),
  JamendoTag('holiday', 'праздничное', isMood: false),
  JamendoTag('hopeful', 'обнадёживающее'),
  JamendoTag('inspiring', 'вдохновляющее'),
  JamendoTag('love', 'любовное'),
  JamendoTag('meditative', 'медитативное'),
  JamendoTag('melancholic', 'меланхоличное'),
  JamendoTag('melodic', 'мелодичное'),
  JamendoTag('motivational', 'мотивирующее'),
  JamendoTag('movie', 'киношное', isMood: false),
  JamendoTag('nature', 'природное', isMood: false),
  JamendoTag('party', 'танцевальное', isMood: false),
  JamendoTag('positive', 'позитивное'),
  JamendoTag('powerful', 'мощное'),
  JamendoTag('relaxing', 'расслабляющее'),
  JamendoTag('retro', 'ретро'),
  JamendoTag('romantic', 'романтичное'),
  JamendoTag('sad', 'грустное'),
  JamendoTag('sexy', 'чувственное'),
  JamendoTag('slow', 'медленное'),
  JamendoTag('soft', 'мягкое'),
  JamendoTag('soundscape', 'звуковая картина', isMood: false),
  JamendoTag('space', 'космическое', isMood: false),
  JamendoTag('sport', 'спортивное', isMood: false),
  JamendoTag('summer', 'летнее', isMood: false),
  JamendoTag('trailer', 'трейлерное', isMood: false),
  JamendoTag('travel', 'дорожное', isMood: false),
  JamendoTag('upbeat', 'бодрое'),
  JamendoTag('uplifting', 'приподнятое'),
];

/// A scored tag of a track.
class MoodTag {
  const MoodTag(this.index, this.probability);

  /// Index into [jamendoTags] (the theme number of [TrackEmbedding.themeProbability]).
  final int index;
  final double probability;

  JamendoTag get tag => jamendoTags[index];
  String get id => tag.id;

  @override
  String toString() => 'MoodTag($id, ${probability.toStringAsFixed(3)})';
}

/// The [count] most probable mood/theme tags of [e] (descending; ties by manifest order), dropping tags below
/// [minProbability]. [moodsOnly] ranks only [JamendoTag.isMood] classes: usage tags such as `film` or `advertising`
/// say little about how a track feels.
List<MoodTag> topMoodTags(TrackEmbedding e, {int count = 2, double minProbability = 0.05, bool moodsOnly = true}) {
  final all =
      <MoodTag>[
        for (var i = 0; i < jamendoTags.length; i++)
          if ((!moodsOnly || jamendoTags[i].isMood) && e.themeProbability(i) >= minProbability)
            MoodTag(i, e.themeProbability(i)),
      ]..sort(
        (a, b) => b.probability != a.probability ? b.probability.compareTo(a.probability) : a.index.compareTo(b.index),
      );
  return all.take(count).toList();
}

/// «тёмное · эпичное» (ru) / «dark · epic» (any other language); null when no tag is probable enough.
String? moodLabelOf(TrackEmbedding e, {String language = 'ru', int count = 2, double minProbability = 0.05}) {
  final tags = topMoodTags(e, count: count, minProbability: minProbability);
  return tags.isEmpty ? null : tags.map((t) => t.tag.label(language)).join(' · ');
}
