import 'package:oxwald_platform/oxwald_platform.dart' as platform;

import '../../../domain/tag_editor.dart';

/// [TagWriter] over the Android platform channel (one system consent per call on Android 11+).
class PlatformTagWriter implements TagWriter {
  PlatformTagWriter(this._platform);

  final platform.MediaFilesPlatform _platform;

  @override
  Future<List<TagWriteResult>> writeTags(List<TagWriteRequest> requests) async {
    final results = await _platform.writeTags([for (final r in requests) _edit(r)]);
    return [
      for (final r in results)
        r.ok ? TagWriteResult.ok(r.path) : TagWriteResult.failure(r.path, r.message ?? r.error?.name ?? 'failed'),
    ];
  }

  static platform.TagEdit _edit(TagWriteRequest r) => platform.TagEdit(
    r.path,
    fields: {for (final e in r.fields.entries) platform.TagField.values.byName(e.key.name): e.value},
    cover: switch (r.cover) {
      CoverUnchanged() => platform.CoverEdit.keep,
      CoverRemoved() => platform.CoverEdit.remove,
      CoverReplaced(:final bytes) => platform.CoverEdit.set(bytes),
    },
  );
}
