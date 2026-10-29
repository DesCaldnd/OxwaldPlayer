import 'dart:async';
import 'dart:typed_data';

import 'package:oxwald_app/domain/tag_editor.dart';
import 'package:oxwald_core/oxwald_core.dart';

/// Records every batch; fails the paths in [failPaths] (or everything when [throwError] is set).
class FakeTagWriter implements TagWriter {
  final List<List<TagWriteRequest>> calls = [];
  final Set<String> failPaths = {};
  Object? throwError;
  int? shortBy;

  @override
  Future<List<TagWriteResult>> writeTags(List<TagWriteRequest> requests) async {
    calls.add(requests);
    if (throwError != null) throw throwError!;
    final out = [
      for (final r in requests)
        failPaths.contains(r.path) ? TagWriteResult.failure(r.path, 'unsupported') : TagWriteResult.ok(r.path),
    ];
    return shortBy == null ? out : out.sublist(0, out.length - shortBy!);
  }
}

/// In-memory [TagEditorRepository] for widget tests.
class FakeTagEditorRepository implements TagEditorRepository {
  FakeTagEditorRepository(this.tracks, {this.covers = const {}, this.last});

  final List<Track> tracks;
  final Map<int, Uint8List> covers;
  BatchInfo? last;
  BatchReport? nextReport;
  Object? applyError;
  Completer<void>? applyGate;
  List<TrackTagEdit>? applied;
  int undoCalls = 0;
  bool loadFails = false;

  @override
  Future<List<Track>> loadTracks(List<int> ids) async {
    if (loadFails) throw StateError('db');
    final byId = {for (final t in tracks) t.id: t};
    return [for (final id in ids) ?byId[id]];
  }

  @override
  Future<Uint8List?> trackCover(int trackId) async => covers[trackId];

  @override
  Future<BatchReport> apply(List<TrackTagEdit> edits) async {
    applied = edits;
    await applyGate?.future;
    if (applyError != null) throw applyError!;
    last = BatchInfo(batchId: 'b', createdAt: DateTime(2026, 10, 29), trackCount: edits.length);
    return nextReport ??
        BatchReport(
          batchId: 'b',
          outcomes: [for (final e in edits) TrackOutcome(trackId: e.trackId, path: '/p/${e.trackId}.mp3')],
        );
  }

  @override
  Future<BatchReport> undoLast() async {
    undoCalls++;
    last = null;
    return nextReport ?? const BatchReport(batchId: 'b', isUndo: true, outcomes: []);
  }

  @override
  Future<BatchInfo?> lastBatchInfo() async => last;
}

/// A valid 1x1 PNG.
final Uint8List tinyPng = Uint8List.fromList(const [
  0x89,
  0x50,
  0x4E,
  0x47,
  0x0D,
  0x0A,
  0x1A,
  0x0A,
  0x00,
  0x00,
  0x00,
  0x0D,
  0x49,
  0x48,
  0x44,
  0x52,
  0x00,
  0x00,
  0x00,
  0x01,
  0x00,
  0x00,
  0x00,
  0x01,
  0x08,
  0x06,
  0x00,
  0x00,
  0x00,
  0x1F,
  0x15,
  0xC4,
  0x89,
  0x00,
  0x00,
  0x00,
  0x0D,
  0x49,
  0x44,
  0x41,
  0x54,
  0x78,
  0x9C,
  0x63,
  0xF8,
  0xCF,
  0xC0,
  0xF0,
  0x1F,
  0x00,
  0x05,
  0x00,
  0x01,
  0xFF,
  0x89,
  0x99,
  0x3D,
  0x1D,
  0x00,
  0x00,
  0x00,
  0x00,
  0x49,
  0x45,
  0x4E,
  0x44,
  0xAE,
  0x42,
  0x60,
  0x82,
]);
