import 'dart:io';

import 'package:drift/native.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:oxwald_data/oxwald_data.dart';
import 'package:oxwald_ml/oxwald_ml.dart';
import 'package:oxwald_platform/oxwald_platform.dart';
import 'package:path_provider/path_provider.dart';
import 'package:workmanager/workmanager.dart';

import 'analysis_log.dart';
import 'analysis_models.dart';
import 'analysis_runner.dart';
import 'background_tasks.dart';
import 'onnx_inference_port.dart';
import 'paths.dart';
import 'progress_notifier.dart';

/// Model set version (`embedding.model_ver`) of [manifest] for the default arousal/valence head, without creating a
/// [MoodEmbedder]; equals `MoodEmbedder.modelVer`.
String moodModelVer(ModelManifest manifest, {String avHead = MoodEmbedder.defaultAvHead}) => manifest.versionOf([
  MoodEmbedder.effnetId,
  MoodEmbedder.musicnnId,
  for (final b in MoodVector.binaryHeads) b.head,
  MoodVector.themeHead,
  avHead,
]);

Future<ModelManifest> loadModelManifest() async =>
    ModelManifest.parse(await rootBundle.loadString('${kModelsAssetDir}manifest.json'));

/// Opens the app database file for use from the background isolate: busy timeout first (so even the `journal_mode`
/// switch waits for the app's own connection instead of failing with «database is locked»), then WAL so that the
/// app's connection and this one can write concurrently.
Future<OxwaldDatabase> openBackgroundDatabase() async {
  final dir = await getApplicationDocumentsDirectory();
  return OxwaldDatabase(
    NativeDatabase(
      File('${dir.path}/$kDatabaseFileName'),
      setup: (raw) {
        raw.execute('PRAGMA busy_timeout = 10000');
        raw.execute('PRAGMA journal_mode = WAL');
      },
    ),
  );
}

/// The production analyzer: PCM decoder channel + ONNX Runtime over the bundled models.
Future<MoodTrackAnalyzer> createMoodAnalyzer() async {
  final decoder = PcmDecoderPlatform();
  return MoodTrackAnalyzer(
    MoodEmbedder(
      decoder: decoder,
      inference: OnnxInferencePort(FlutterOrtBackend()),
      manifest: await loadModelManifest(),
      // One native call per track; channels are averaged natively (half the payload). Resampling to 16 kHz stays in
      // the C++ front-end that was verified against Essentia.
      decodeWindows: (path, fragments) => decoder.decodeWindows(path, [
        for (final f in fragments) PcmWindowRequest(startMs: f.startMs, durationMs: f.lengthMs),
      ], mono: true),
    ),
  );
}

/// A runner for the main isolate over the app's own database [db]: the fallback of «Запустить сейчас» when the
/// WorkManager job cannot be scheduled or does not start. Same pipeline as the worker, events go to the journal with
/// source `app`.
Future<AnalysisRunner> createInProcessRunner(OxwaldDatabase db) async => AnalysisRunner(
  db: db,
  analyzer: await createMoodAnalyzer(),
  journal: AnalysisLog(db),
  log: (line) => debugPrint(line),
);

class ProductionTaskEnvironment implements TaskEnvironment {
  ProductionTaskEnvironment({ProgressNotifier? notifier}) : _notifier = notifier ?? LocalProgressNotifier();

  final ProgressNotifier _notifier;

  @override
  Future<OxwaldDatabase> openDatabase() => openBackgroundDatabase();

  @override
  Future<TrackAnalyzer> createAnalyzer() => createMoodAnalyzer();

  @override
  Future<void> reportProgress(AnalysisRunProgress p) async {
    // The notification does not depend on the WorkManager progress call (which may hang or fail on its own).
    final notify = _notify(p);
    try {
      await Workmanager().reportProgress(p.toJson()).timeout(const Duration(seconds: 10));
    } finally {
      await notify;
    }
  }

  Future<void> _notify(AnalysisRunProgress p) async {
    try {
      if (p.phase == AnalysisPhase.analyzing || p.phase == AnalysisPhase.indexing) {
        await (p.total <= 0 ? _notifier.indeterminate(_loadingText) : _notifier.update(p.done, p.total));
      } else if (p.phase != AnalysisPhase.done && p.phase != AnalysisPhase.idle) {
        await _notifier.indeterminate(_loadingText); // style fitting / backfill
      }
    } catch (e) {
      log('notification: $e');
    }
  }

  static const _loadingText = 'Загрузка моделей…';

  @override
  Future<void> finished() => _notifier.clear();

  @override
  void log(String line) => debugPrint(line);

  @override
  int nowMs() => DateTime.now().millisecondsSinceEpoch;
}
