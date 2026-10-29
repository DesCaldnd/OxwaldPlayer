import 'dart:typed_data';

import 'package:oxwald_core/oxwald_core.dart';

import '../../../domain/tag_editor.dart';
import 'file_name_pattern.dart';
import 'tag_values.dart';

/// State of one form field over N tracks.
class FieldState {
  const FieldState({
    required this.key,
    required this.initialText,
    required this.mixed,
    required this.text,
    this.perTrack,
  });

  final TagKey key;

  /// The common value of all tracks as text; empty when they differ (or all are empty).
  final String initialText;

  /// The tracks have differing values (placeholder «‹разные›»).
  final bool mixed;

  /// What the text field holds (empty for a mixed field until edited).
  final String text;

  /// Values set per track id by a template; ids without an entry keep their value.
  final Map<int, Object?>? perTrack;

  bool get hasPerTrack => perTrack != null;

  /// A mixed field (or one filled per track by a template) shows the «разные» hint.
  bool get showMixedHint => (mixed || hasPerTrack) && text.isEmpty;

  /// Highlighted and written. A mixed field stays untouched until something is typed.
  bool get edited {
    if (hasPerTrack) return true;
    final t = text.trim();
    return mixed ? t.isNotEmpty : t != initialText;
  }

  /// A numeric field holding something that is not a number.
  bool get invalid => !hasPerTrack && key.numeric && text.trim().isNotEmpty && parseNumber(text) == null;

  /// The value written to every track (when [edited] and not per-track).
  Object? get uniformValue => key.numeric ? normalizeTagValue(key, parseNumber(text)) : normalizeTagValue(key, text);

  FieldState withText(String value) => FieldState(key: key, initialText: initialText, mixed: mixed, text: value);

  FieldState withPerTrack(Map<int, Object?> values) =>
      FieldState(key: key, initialText: initialText, mixed: mixed, text: '', perTrack: Map.unmodifiable(values));
}

/// The cover operation chosen in the form.
sealed class CoverOp {
  const CoverOp();

  static const keep = CoverOpKeep();
  static const remove = CoverOpRemove();
}

final class CoverOpKeep extends CoverOp {
  const CoverOpKeep();
}

final class CoverOpRemove extends CoverOp {
  const CoverOpRemove();
}

final class CoverOpSet extends CoverOp {
  const CoverOpSet(this.bytes);

  final Uint8List bytes;
}

/// Result of applying a template.
class TemplateResult {
  const TemplateResult(this.state, {required this.matched, required this.total});

  final TagFormState state;

  /// Tracks that received values.
  final int matched;
  final int total;
}

/// One before/after line of the preview.
class DiffLine {
  const DiffLine(this.key, this.oldText, this.newText);

  final TagKey key;
  final String oldText;
  final String newText;
}

/// What changes for one track.
class TrackPreview {
  const TrackPreview(this.track, this.lines, this.cover);

  final Track track;
  final List<DiffLine> lines;
  final CoverOp cover;
}

/// The form of §10.2 over a selection of tracks (in selection order). Immutable.
class TagFormState {
  TagFormState._(this.tracks, this.fields, this.cover, this.trackNoPad);

  /// Builds the form: equal values are shown, differing ones are «mixed».
  factory TagFormState.fromTracks(List<Track> tracks) {
    final fields = <TagKey, FieldState>{};
    for (final key in TagKey.values) {
      final values = {for (final t in tracks) normalizeTagValue(key, tagValueOf(t, key))};
      final mixed = values.length > 1;
      final initial = mixed || values.isEmpty ? '' : tagText(key, values.first);
      fields[key] = FieldState(key: key, initialText: initial, mixed: mixed, text: initial);
    }
    return TagFormState._(List.unmodifiable(tracks), Map.unmodifiable(fields), CoverOp.keep, 0);
  }

  final List<Track> tracks;
  final Map<TagKey, FieldState> fields;
  final CoverOp cover;

  /// Zero padding of track numbers in the preview (0 = none).
  final int trackNoPad;

  FieldState field(TagKey key) => fields[key]!;

  TagFormState _copy({Map<TagKey, FieldState>? fields, CoverOp? cover, int? trackNoPad}) =>
      TagFormState._(tracks, fields ?? this.fields, cover ?? this.cover, trackNoPad ?? this.trackNoPad);

  TagFormState _with(TagKey key, FieldState f) => _copy(fields: {...fields, key: f});

  TagFormState withText(TagKey key, String text) => _with(key, field(key).withText(text));

  TagFormState withCover(CoverOp op) => _copy(cover: op);

  bool get coverChanged => cover is! CoverOpKeep;

  /// Fields that are edited and valid.
  List<TagKey> get changedKeys => [
    for (final f in fields.values)
      if (f.edited && !f.invalid) f.key,
  ];

  bool get hasInvalid => fields.values.any((f) => f.invalid);

  /// «Изменено полей»: edited fields plus the cover.
  int get changedFieldCount => changedKeys.length + (coverChanged ? 1 : 0);

  /// Template «номер трека по порядку выбора»: track number `start + index` in selection order; [pad] only affects
  /// the preview text.
  TagFormState numberSequentially({int start = 1, int pad = 0}) {
    final values = <int, Object?>{for (var i = 0; i < tracks.length; i++) tracks[i].id: start + i};
    return _with(TagKey.trackNo, field(TagKey.trackNo).withPerTrack(values))._copy(trackNoPad: pad);
  }

  /// Template «из имени файла». Fields named in the pattern get the matched values; tracks whose name does not
  /// match keep theirs.
  TemplateResult fromFileName(FileNamePattern pattern) {
    final perKey = <TagKey, Map<int, Object?>>{for (final k in pattern.keys) k: {}};
    var matched = 0;
    for (final t in tracks) {
      final m = pattern.match(t.path);
      if (m == null) continue;
      matched++;
      for (final e in m.entries) {
        perKey[e.key]![t.id] = e.value;
      }
    }
    var next = this;
    if (matched > 0) {
      for (final e in perKey.entries) {
        next = next._with(e.key, next.field(e.key).withPerTrack(e.value));
      }
    }
    return TemplateResult(next, matched: matched, total: tracks.length);
  }

  /// The new values for [t]: only edited, valid fields that [t] receives.
  Map<TagKey, Object?> newValuesFor(Track t) {
    final out = <TagKey, Object?>{};
    for (final f in fields.values) {
      if (!f.edited || f.invalid) continue;
      if (f.hasPerTrack) {
        if (f.perTrack!.containsKey(t.id)) out[f.key] = f.perTrack![t.id];
      } else {
        out[f.key] = f.uniformValue;
      }
    }
    return out;
  }

  /// What actually changes for [t]: new values that differ from the current ones.
  Map<TagKey, Object?> changesFor(Track t) => {
    for (final e in newValuesFor(t).entries)
      if (normalizeTagValue(e.key, e.value) != normalizeTagValue(e.key, tagValueOf(t, e.key))) e.key: e.value,
  };

  /// Before/after list: only tracks with something to change, only the changed fields.
  List<TrackPreview> preview() => [for (final t in tracks) ?_previewOf(t)];

  TrackPreview? _previewOf(Track t) {
    final changes = changesFor(t);
    if (changes.isEmpty && !coverChanged) return null;
    return TrackPreview(t, [
      for (final k in TagKey.values)
        if (changes.containsKey(k))
          DiffLine(k, tagText(k, tagValueOf(t, k)), tagText(k, changes[k], pad: k == TagKey.trackNo ? trackNoPad : 0)),
    ], cover);
  }

  /// The edits to hand to the repository (tracks with nothing to change are left out).
  List<TrackTagEdit> toEdits() {
    final change = switch (cover) {
      CoverOpSet(:final bytes) => CoverReplaced(bytes),
      CoverOpRemove() => CoverChange.removed,
      CoverOpKeep() => CoverChange.unchanged,
    };
    return [
      for (final t in tracks)
        if (TrackTagEdit(t.id, fields: changesFor(t), cover: change) case final e when !e.isEmpty) e,
    ];
  }
}
