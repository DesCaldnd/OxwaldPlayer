import 'dart:convert';

import 'package:oxwald_core/oxwald_core.dart';
import 'package:oxwald_platform/oxwald_platform.dart' show OutputDevice;

import 'eq_model.dart';

/// Profile key of [device]: its stable id, or `kind:<kind>` when the id is unknown.
String profileKey(OutputDevice device, {bool books = false}) {
  final base = device.id == OutputDevice.unknown.id || device.id.isEmpty ? kindKey(device.kind) : device.id;
  return books ? 'book:$base' : base;
}

/// Fallback key shared by every device of [kind].
String kindKey(AudioOutput kind) => 'kind:${kind.name}';

/// All stored equalizer data: per-output profiles (music and books), user presets, books default.
///
/// Immutable; every mutator returns a new state. Profile lookup order for a device:
/// `[book:]<device id>` → `[book:]kind:<kind>` → default (music: off+flat; books: «Речь» or off).
class EqState {
  const EqState({
    this.profiles = const {},
    this.userPresets = const [],
    this.booksSpeechByDefault = true,
    this.nextPresetId = 1,
  });

  static const int version = 1;

  final Map<String, EqSettings> profiles;
  final List<UserPreset> userPresets;

  /// Books default when no books profile exists: «Речь» (true) or equalizer off.
  final bool booksSpeechByDefault;
  final int nextPresetId;

  /// Default settings of a device that has no profile yet.
  EqSettings defaultFor({required bool books}) =>
      books && booksSpeechByDefault ? EqSettings.fromPreset(EqPreset.speech) : EqSettings.off;

  /// Whether [device] (in [books] mode) has its own profile, or only a kind/default fallback.
  bool hasOwnProfile(OutputDevice device, {bool books = false}) =>
      profiles.containsKey(profileKey(device, books: books));

  EqSettings resolve(OutputDevice device, {bool books = false}) {
    final own = profiles[profileKey(device, books: books)];
    if (own != null) return own;
    final kind = profiles[_prefixed(kindKey(device.kind), books)];
    return kind ?? defaultFor(books: books);
  }

  static String _prefixed(String key, bool books) => books ? 'book:$key' : key;

  EqState withProfile(OutputDevice device, EqSettings settings, {bool books = false}) => _copy(
    profiles: {
      ...profiles,
      profileKey(device, books: books): settings,
    },
  );

  /// Stores [settings] as the profile shared by every device of [kind].
  EqState withKindProfile(AudioOutput kind, EqSettings settings, {bool books = false}) =>
      _copy(profiles: {...profiles, _prefixed(kindKey(kind), books): settings});

  EqState withoutProfile(OutputDevice device, {bool books = false}) =>
      _copy(profiles: {...profiles}..remove(profileKey(device, books: books)));

  EqState withBooksSpeech(bool value) => _copy(booksSpeechByDefault: value);

  UserPreset? presetById(String id) => userPresets.where((p) => p.id == id).firstOrNull;

  /// Adds a preset from [settings] named [name] (trimmed; blank → null, state unchanged).
  (EqState, UserPreset?) savePreset(String name, EqSettings settings) {
    final trimmed = name.trim();
    if (trimmed.isEmpty) return (this, null);
    final preset = UserPreset(id: '$nextPresetId', name: trimmed, gains: settings.gains, preampDb: settings.preampDb);
    return (_copy(userPresets: [...userPresets, preset], nextPresetId: nextPresetId + 1), preset);
  }

  EqState renamePreset(String id, String name) {
    final trimmed = name.trim();
    if (trimmed.isEmpty) return this;
    return _copy(userPresets: [for (final p in userPresets) p.id == id ? p.copyWith(name: trimmed) : p]);
  }

  /// Removes the preset; profiles that used it keep their curve but become custom.
  EqState deletePreset(String id) {
    final key = '$userPresetPrefix$id';
    return _copy(
      userPresets: [
        for (final p in userPresets)
          if (p.id != id) p,
      ],
      profiles: {
        for (final e in profiles.entries) e.key: e.value.presetId == key ? e.value.copyWith(custom: true) : e.value,
      },
    );
  }

  EqState _copy({
    Map<String, EqSettings>? profiles,
    List<UserPreset>? userPresets,
    bool? booksSpeechByDefault,
    int? nextPresetId,
  }) => EqState(
    profiles: profiles ?? this.profiles,
    userPresets: userPresets ?? this.userPresets,
    booksSpeechByDefault: booksSpeechByDefault ?? this.booksSpeechByDefault,
    nextPresetId: nextPresetId ?? this.nextPresetId,
  );

  Map<String, Object?> toJson() => {
    'v': version,
    'booksSpeech': booksSpeechByDefault,
    'nextPresetId': nextPresetId,
    'presets': [for (final p in userPresets) p.toJson()],
    'profiles': {for (final e in profiles.entries) e.key: e.value.toJson()},
  };

  String encode() => jsonEncode(toJson());

  /// Lenient decode: null/garbage → empty state, bad entries skipped.
  static EqState decode(String? source) {
    if (source == null || source.isEmpty) return const EqState();
    Object? raw;
    try {
      raw = jsonDecode(source);
    } on FormatException {
      return const EqState();
    }
    if (raw is! Map) return const EqState();
    final presets = <UserPreset>[
      if (raw['presets'] case final List l)
        for (final p in l) ?UserPreset.fromJson(p),
    ];
    final profiles = <String, EqSettings>{
      if (raw['profiles'] case final Map m)
        for (final e in m.entries)
          if (e.key is String) e.key as String: EqSettings.fromJson(e.value),
    };
    final next = raw['nextPresetId'];
    final maxId = presets.map((p) => int.tryParse(p.id) ?? 0).fold(0, (a, b) => a > b ? a : b);
    return EqState(
      profiles: profiles,
      userPresets: presets,
      booksSpeechByDefault: raw['booksSpeech'] != false,
      nextPresetId: next is int && next > maxId ? next : maxId + 1,
    );
  }
}
