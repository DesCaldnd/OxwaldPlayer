import 'dart:io';

import 'package:drift/native.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:oxwald_data/oxwald_data.dart';
import 'package:oxwald_ml/oxwald_ml.dart';
import 'package:oxwald_platform/oxwald_platform.dart';
import 'package:path_provider/path_provider.dart';
import 'package:workmanager/workmanager.dart';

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

/// Opens the app database file for use from the background isolate: WAL + busy timeout so that the app's own
/// connection and this one can write concurrently.
Future<OxwaldDatabase> openBackgroundDatabase() async {
  final dir = await getApplicationDocumentsDirectory();
  return OxwaldDatabase(
    NativeDatabase(
      File('${dir.path}/$kDatabaseFileName'),
      setup: (raw) {
        raw.execute('PRAGMA journal_mode = WAL');
        raw.execute('PRAGMA busy_timeout = 10000');
      },
    ),
  );
}

class ProductionTaskEnvironment implements TaskEnvironment {
  ProductionTaskEnvironment({ProgressNotifier? notifier}) : _notifier = notifier ?? LocalProgressNotifier();

  final ProgressNotifier _notifier;

  @override
  Future<OxwaldDatabase> openDatabase() => openBackgroundDatabase();

  @override
  Future<TrackAnalyzer> createAnalyzer() async => MoodTrackAnalyzer(
    MoodEmbedder(
      decoder: PcmDecoderPlatform(),
      inference: OnnxInferencePort(FlutterOrtBackend()),
      manifest: await loadModelManifest(),
    ),
  );

  @override
  Future<void> reportProgress(AnalysisRunProgress p) async {
    await Workmanager().reportProgress(p.toJson());
    if (p.phase == AnalysisPhase.analyzing || p.phase == AnalysisPhase.indexing) {
      await _notifier.update(p.done, p.total);
    }
  }

  @override
  Future<void> finished() => _notifier.clear();

  @override
  void log(String line) => debugPrint(line);

  @override
  int nowMs() => DateTime.now().millisecondsSinceEpoch;
}
