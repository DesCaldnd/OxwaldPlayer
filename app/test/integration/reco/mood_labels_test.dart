import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:oxwald_app/integration/reco/mood_labels.dart';
import 'package:oxwald_ml/oxwald_ml.dart';

import 'reco_fixture.dart';

void main() {
  test('the 56 classes match the manifest order and every one has a Russian label', () {
    final manifestFile = File('assets/models/manifest.json');
    if (manifestFile.existsSync()) {
      final manifest = jsonDecode(manifestFile.readAsStringSync());
      List<String>? classes;
      void walk(Object? o) {
        if (o is Map) {
          if (o['id'] == MoodVector.themeHead) classes = [for (final c in o['classes'] as List) c as String];
          o.values.forEach(walk);
        } else if (o is List) {
          o.forEach(walk);
        }
      }

      walk(manifest);
      expect(jamendoTags.map((t) => t.id).toList(), classes);
    }
    expect(jamendoTags, hasLength(MoodVector.themeCount));
    expect(jamendoTags.every((t) => t.ru.isNotEmpty && RegExp('^[а-яё ]+\$').hasMatch(t.ru)), isTrue);
    expect({for (final t in jamendoTags) t.ru}, hasLength(56), reason: 'labels are distinct');
    expect(jamendoTags.where((t) => t.isMood).length, inInclusiveRange(25, 45));
  });

  final dark = jamendoTags.indexWhere((t) => t.id == 'dark');
  final epic = jamendoTags.indexWhere((t) => t.id == 'epic');
  final film = jamendoTags.indexWhere((t) => t.id == 'film');

  test('top tags are ranked by probability; themes are skipped unless asked for', () {
    final e = embedding(1, themes: {for (var i = 0; i < 56; i++) i: 0.01, dark: 0.6, epic: 0.5, film: 0.9});
    final tags = topMoodTags(e);
    expect(tags.map((t) => t.id), ['dark', 'epic']);
    expect(tags.first.probability, closeTo(0.6, 1e-2));
    expect(tags.first.toString(), contains('dark'));
    expect(topMoodTags(e, moodsOnly: false).map((t) => t.id), ['film', 'dark']);
    expect(topMoodTags(e, count: 3), hasLength(2), reason: 'the rest is below minProbability');
  });

  test('label is «a · b» in Russian, tag ids otherwise; null when nothing is probable', () {
    final e = embedding(2, themes: {for (var i = 0; i < 56; i++) i: 0.01, dark: 0.6, epic: 0.5});
    expect(moodLabelOf(e), 'тёмное · эпичное');
    expect(moodLabelOf(e, language: 'en'), 'dark · epic');
    expect(moodLabelOf(e, count: 1), 'тёмное');
    final flat = embedding(3, themes: {for (var i = 0; i < 56; i++) i: 0.01});
    expect(moodLabelOf(flat), isNull);
  });

  test('equal probabilities fall back to manifest order', () {
    final e = embedding(4, themes: {for (var i = 0; i < 56; i++) i: 0.01, epic: 0.4, dark: 0.4});
    expect(topMoodTags(e).map((t) => t.id), ['dark', 'epic']);
  });
}
