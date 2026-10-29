import 'package:flutter_test/flutter_test.dart';
import 'package:oxwald_app/features/music/alphabet.dart';
import 'package:oxwald_app/integration/library/library_collation.dart';

void main() {
  List<String> sorted(List<String> input) => List.of(input)..sort((a, b) => collationKey(a).compareTo(collationKey(b)));

  test('symbols and digits, then Cyrillic, then Latin, then other scripts', () {
    expect(sorted(['Zebra', 'apple', 'Яблоко', 'арбуз', '99 Problems', '«Кавычки»', '', '!Bang', 'Ωmega', '東京']), [
      '',
      '!Bang',
      '99 Problems',
      '«Кавычки»',
      '東京',
      'арбуз',
      'Яблоко',
      'apple',
      'Zebra',
      'Ωmega',
    ]);
  });

  test('case-insensitive, ё = е, leading spaces ignored', () {
    expect(collationKey('Ёлка'), collationKey('елка'));
    expect(collationKey('  ABC'), collationKey('abc'));
    expect(sorted(['ёж', 'Еда', 'Жук', 'ель']), ['Еда', 'ёж', 'ель', 'Жук']);
  });

  test('Latin diacritics fold to the base letter; other Cyrillic letters after я', () {
    expect(collationKey('Beyoncé'), collationKey('beyonce'));
    expect(collationKey('Straße'), collationKey('strasse'));
    expect(sorted(['Їжак', 'Яр', 'Zz']), ['Яр', 'Їжак', 'Zz']);
  });

  test('order agrees with the fast-scroll index sections', () {
    const sections = '#АБВГДЕЖЗИЙКЛМНОПРСТУФХЦЧШЩЪЫЬЭЮЯABCDEFGHIJKLMNOPQRSTUVWXYZ';
    final titles = ['Zorro', 'мама', 'Ёжик', '1984', 'Alpha', 'Эхо', '(intro)', 'beta', 'Щука'];
    final letters = [for (final t in sorted(titles)) indexLetter(t)];
    final positions = [for (final l in letters) sections.indexOf(l)];
    expect(positions, orderedEquals(List.of(positions)..sort()));
  });

  test('LibraryCollator caches keys and drops the cache when full', () {
    final c = LibraryCollator(maxEntries: 2);
    expect(c.compare('б', 'a'), lessThan(0));
    expect(c.cacheSize, 2);
    expect(c.key('б'), collationKey('б'));
    expect(c.cacheSize, 2);
    c.key('в');
    expect(c.cacheSize, 1);
  });
}
