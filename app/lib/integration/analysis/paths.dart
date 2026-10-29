/// Database file name inside the app documents directory. Must equal `databaseFileName` of
/// `bootstrap/app_services.dart` (asserted by a test): the background isolate opens the same file.
const kDatabaseFileName = 'oxwald.sqlite';

/// Flutter asset directory of the ONNX models and `manifest.json` (`tool/fetch_models.sh`).
const kModelsAssetDir = 'assets/models/';

/// WorkManager task names (the `taskName` that reaches `callbackDispatcher`) and unique work names.
abstract final class AnalysisTasks {
  static const periodic = 'oxwald.analysis.periodic';
  static const now = 'oxwald.analysis.now';
  static const fmRetrain = 'oxwald.fm.retrain';

  static const periodicUnique = 'oxwald-analysis-periodic';
  static const nowUnique = 'oxwald-analysis-now';
  static const fmRetrainUnique = 'oxwald-fm-retrain';
}
