import 'package:flutter_test/flutter_test.dart';
import 'package:oxwald_app/features/equalizer/logic/eq_format.dart';
import 'package:oxwald_app/features/equalizer/logic/eq_model.dart';
import 'package:oxwald_app/features/equalizer/logic/eq_state.dart';
import 'package:oxwald_core/oxwald_core.dart';
import 'package:oxwald_platform/oxwald_platform.dart' show OutputDevice;

const sony = OutputDevice(kind: AudioOutput.headphones, id: 'bt:AA', name: 'Sony WH-1000XM4');
const buds = OutputDevice(kind: AudioOutput.headphones, id: 'bt:BB', name: 'Buds');
const unknownHp = OutputDevice(kind: AudioOutput.headphones, id: 'unknown', name: '');

void main() {
  group('interpolation', () {
    test('identity at band centers', () {
      final g = <double>[1, 2, 3, 4, 5, 6, 7, 8, 9, 10];
      expect(interpolateGains(g, eqBandFrequencies), g);
    });

    test('log-midpoint is the mean, outside range is held', () {
      // geometric mean of 125 and 250 → halfway in log frequency
      final g = <double>[0, 0, 0, 8, 0, 0, 0, 0, 0, 0];
      final r = interpolateGains(g, <double>[10, 125 * 1.4142135623730951, 100000]);
      expect(r[0], 0);
      expect(r[1], closeTo(4, 1e-9));
      expect(r[2], 0);
      expect(interpolateGains(<double>[3, ...List.filled(9, 0.0)], <double>[20])[0], 3);
    });

    test('5 legacy bands (60/230/910/3600/14000 Hz)', () {
      final s = EqSettings.fromPreset(EqPreset.bass);
      final r = s.gainsAt(<double>[60, 230, 910, 3600, 14000]);
      expect(r, hasLength(5));
      expect(r[0], closeTo(5.0, 0.2));
      expect(r[0], greaterThan(r[1]));
      expect(r[4], closeTo(0, 1e-9));
      for (final v in r) {
        expect(v, inInclusiveRange(eqMinDb, eqMaxDb));
      }
    });

    test('same frequencies return the gains untouched', () {
      final s = EqSettings.fromPreset(EqPreset.rock);
      expect(identical(s.gainsAt(eqBandFrequencies), s.gains), isTrue);
      expect(s.gainsAt(<double>[31, 62]), hasLength(2));
    });
  });

  group('presets and anti-clip', () {
    test('six presets, 10 bands each, in range', () {
      expect(EqPreset.values.map((p) => p.id), ['flat', 'bass', 'vocal', 'rock', 'electronic', 'speech']);
      for (final p in EqPreset.values) {
        expect(p.gains, hasLength(10));
        expect(p.gains.every((g) => g >= eqMinDb && g <= eqMaxDb), isTrue);
      }
      expect(EqPreset.byId('rock'), EqPreset.rock);
      expect(EqPreset.byId('x'), isNull);
    });

    test('suggestPreamp = -max positive gain', () {
      expect(suggestPreamp([0, 0, 0]), 0);
      expect(suggestPreamp([-3, -5]), 0);
      expect(suggestPreamp([6, 5, -2]), -6);
      expect(suggestPreamp([12.0]), -12);
      expect(EqSettings.fromPreset(EqPreset.bass).preampDb, -6);
      expect(EqSettings.fromPreset(EqPreset.flat).preampDb, 0);
    });

    test('band edit makes the curve custom and clamps; preamp keeps preset', () {
      final s = EqSettings.fromPreset(EqPreset.bass);
      final e = s.withBand(3, 99);
      expect(e.gains[3], eqMaxDb);
      expect(e.presetId, isNull);
      expect(s.gains[3], 1, reason: 'original untouched');
      expect(s.withPreamp(-50).preampDb, eqMinDb);
      expect(s.withPreamp(-2).presetId, 'bass');
      expect(clampDb(double.nan), 0);
      expect(s.isFlat, isFalse);
      expect(EqSettings.off.isFlat, isTrue);
      expect(EqSettings.off.enabled, isFalse);
    });

    test('equality and hashCode', () {
      final a = EqSettings.fromPreset(EqPreset.rock);
      final b = EqSettings.fromPreset(EqPreset.rock);
      expect(a, b);
      expect(a.hashCode, b.hashCode);
      expect(a == a.copyWith(enabled: false), isFalse);
    });
  });

  group('profiles', () {
    test('key: device id, kind fallback for unknown ids, books prefix', () {
      expect(profileKey(sony), 'bt:AA');
      expect(profileKey(unknownHp), 'kind:headphones');
      expect(profileKey(sony, books: true), 'book:bt:AA');
      expect(profileKey(OutputDevice.unknown), 'kind:unknown');
      expect(profileKey(const OutputDevice(kind: AudioOutput.car, id: '', name: '')), 'kind:car');
    });

    test('device profile → kind profile → default', () {
      final bass = EqSettings.fromPreset(EqPreset.bass);
      final rock = EqSettings.fromPreset(EqPreset.rock);
      var st = const EqState();
      expect(st.resolve(sony), EqSettings.off);
      st = st.withKindProfile(AudioOutput.headphones, rock);
      expect(st.resolve(sony), rock);
      expect(st.hasOwnProfile(sony), isFalse);
      st = st.withProfile(sony, bass);
      expect(st.resolve(sony), bass);
      expect(st.resolve(buds), rock);
      expect(st.resolve(const OutputDevice(kind: AudioOutput.car, id: 'c', name: '')), EqSettings.off);
      expect(st.hasOwnProfile(sony), isTrue);
      st = st.withoutProfile(sony);
      expect(st.resolve(sony), rock);
    });

    test('books default: «Речь» or off, own books profile wins, kind books profile', () {
      var st = const EqState();
      expect(st.resolve(sony, books: true).presetId, 'speech');
      expect(st.resolve(sony, books: true).enabled, isTrue);
      expect(st.resolve(sony).enabled, isFalse, reason: 'music is unaffected');
      st = st.withBooksSpeech(false);
      expect(st.resolve(sony, books: true), EqSettings.off);
      final bass = EqSettings.fromPreset(EqPreset.bass);
      st = st.withProfile(sony, bass, books: true);
      expect(st.resolve(sony, books: true), bass);
      expect(st.resolve(sony), EqSettings.off);
      st = st.withKindProfile(AudioOutput.car, bass, books: true);
      expect(st.resolve(const OutputDevice(kind: AudioOutput.car, id: 'c', name: ''), books: true), bass);
    });

    test('user presets: save, rename, delete (profiles become custom)', () {
      var st = const EqState();
      final cur = EqSettings.fromPreset(EqPreset.bass);
      var (s2, none) = st.savePreset('   ', cur);
      expect(none, isNull);
      expect(identical(s2, st), isTrue);
      final (s3, p) = st.savePreset('  Мой  ', cur);
      st = s3;
      expect(p!.name, 'Мой');
      expect(p.gains, cur.gains);
      expect(p.preampDb, -6);
      expect(st.presetById(p.id), isNotNull);
      expect(st.presetById('nope'), isNull);
      final (s4, p2) = st.savePreset('Второй', cur);
      st = s4;
      expect(p2!.id, isNot(p.id));

      st = st.renamePreset(p.id, ' Новый ');
      expect(st.presetById(p.id)!.name, 'Новый');
      expect(identical(st.renamePreset(p.id, ' '), st), isTrue);

      st = st.withProfile(sony, EqSettings.fromUser(p));
      expect(st.resolve(sony).presetId, 'user:${p.id}');
      st = st.deletePreset(p.id);
      expect(st.userPresets.map((e) => e.id), [p2.id]);
      expect(st.resolve(sony).presetId, isNull);
      expect(st.resolve(sony).gains, cur.gains);
    });
  });

  group('JSON', () {
    test('round trip keeps everything', () {
      var st = const EqState();
      st = st.withProfile(sony, EqSettings.fromPreset(EqPreset.bass));
      st = st.withProfile(sony, EqSettings.fromPreset(EqPreset.speech), books: true);
      st = st.withKindProfile(AudioOutput.car, EqSettings.fromPreset(EqPreset.rock).withBand(0, 1.5));
      st = st.savePreset('A', EqSettings.fromPreset(EqPreset.vocal)).$1.withBooksSpeech(false);
      final back = EqState.decode(st.encode());
      expect(back.encode(), st.encode());
      expect(back.resolve(sony), st.resolve(sony));
      expect(back.resolve(sony, books: true), st.resolve(sony, books: true));
      expect(back.booksSpeechByDefault, isFalse);
      expect(back.userPresets.single.name, 'A');
      expect(back.nextPresetId, 2);
    });

    test('lenient decode', () {
      expect(EqState.decode(null).profiles, isEmpty);
      expect(EqState.decode('').profiles, isEmpty);
      expect(EqState.decode('{bad').profiles, isEmpty);
      expect(EqState.decode('[1]').profiles, isEmpty);
      final st = EqState.decode(
        '{"nextPresetId":1,"presets":[{"id":"7","name":"x","gains":[1,"a",99]},5,{"id":1}],'
        '"profiles":{"p":{"enabled":true,"gains":[1,2],"preamp":-99,"preset":3},"q":7}}',
      );
      expect(st.userPresets.single.gains, [1, 0, 12, 0, 0, 0, 0, 0, 0, 0]);
      expect(st.nextPresetId, 8, reason: 'never reuses an existing id');
      final p = st.profiles['p']!;
      expect(p.enabled, isTrue);
      expect(p.gains.take(3), [1, 2, 0]);
      expect(p.preampDb, eqMinDb);
      expect(p.presetId, isNull);
      expect(st.profiles['q'], EqSettings.off);
    });
  });

  test('formatDb', () {
    expect(formatDb(0, 'ru'), '0');
    expect(formatDb(6, 'ru'), '+6');
    expect(formatDb(-3, 'en'), '−3');
    expect(formatDb(1.5, 'ru'), '+1,5');
    expect(formatDb(-12, 'ru'), '−12');
  });
}
