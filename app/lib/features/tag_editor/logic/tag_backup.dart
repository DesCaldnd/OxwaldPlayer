import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:oxwald_core/oxwald_core.dart';

import '../../../domain/tag_editor.dart';
import 'tag_values.dart';

/// Undo is available this long after a batch (§10.2).
const Duration tagBackupRetention = Duration(days: 7);

/// Batch id: `<ms since epoch>-<random hex>`; sortable and carries the creation time.
String newBatchId(int nowMs, Random random) =>
    '$nowMs-${random.nextInt(1 << 32).toRadixString(16).padLeft(8, '0')}${random.nextInt(1 << 32).toRadixString(16).padLeft(8, '0')}';

/// Creation time encoded in a [newBatchId]; null for foreign ids.
DateTime? batchTime(String batchId) {
  final ms = int.tryParse(batchId.split('-').first);
  return ms == null ? null : DateTime.fromMillisecondsSinceEpoch(ms);
}

/// The old state of one track, as stored in `tag_backup.old_tags_json`.
class TrackBackup {
  const TrackBackup({required this.fields, this.coverChanged = false, this.cover});

  /// Old values of exactly the fields the batch touched.
  final Map<TagKey, Object?> fields;

  /// The batch replaced or removed the cover.
  final bool coverChanged;

  /// The old cover (null: there was none, or it could not be read).
  final Uint8List? cover;

  /// Captures the old values of [keys] from [t].
  factory TrackBackup.of(Track t, Iterable<TagKey> keys, {bool coverChanged = false, Uint8List? cover}) =>
      TrackBackup(fields: {for (final k in keys) k: tagValueOf(t, k)}, coverChanged: coverChanged, cover: cover);

  String toJson() => jsonEncode({
    'v': 1,
    'fields': {for (final e in fields.entries) e.key.name: e.value},
    if (coverChanged) 'cover': cover == null ? null : base64Encode(cover!),
    'coverChanged': coverChanged,
  });

  /// Null when [json] is not a valid backup.
  static TrackBackup? tryParse(String json) {
    try {
      final map = jsonDecode(json);
      if (map is! Map || map['fields'] is! Map) return null;
      final fields = <TagKey, Object?>{};
      for (final key in TagKey.values) {
        final raw = (map['fields'] as Map)[key.name];
        if ((map['fields'] as Map).containsKey(key.name)) {
          if (raw != null && (key.numeric ? raw is! int : raw is! String)) return null;
          fields[key] = raw;
        }
      }
      final changed = map['coverChanged'] == true;
      final cover = map['cover'];
      return TrackBackup(
        fields: fields,
        coverChanged: changed,
        cover: changed && cover is String ? base64Decode(cover) : null,
      );
    } on FormatException {
      return null;
    }
  }

  /// The edit that restores this backup.
  TrackTagEdit toEdit(int trackId) => TrackTagEdit(
    trackId,
    fields: fields,
    cover: !coverChanged ? CoverChange.unchanged : (cover == null ? CoverChange.removed : CoverReplaced(cover!)),
  );
}
