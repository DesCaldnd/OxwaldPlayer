import 'package:flutter/foundation.dart' show VoidCallback;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:oxwald_library/oxwald_library.dart';

/// System folder picker (SAF `ACTION_OPEN_DOCUMENT_TREE` → filesystem path). `null` when cancelled.
abstract interface class FolderPicker {
  Future<String?> pickFolder();
}

/// Library scan (bound to `ScanScheduler` by integration).
abstract interface class ScanController {
  /// Progress of whichever scan is running (broadcast).
  Stream<ScanProgress> get progress;

  /// Runs a manual scan with the current settings (joins a running one).
  Future<ScanResult> rescan();

  /// Tracks and audiobooks in the library now.
  Future<({int tracks, int books})> libraryCounts();
}

/// Mood/audio analysis state (§4).
class AnalysisProgress {
  const AnalysisProgress({
    required this.done,
    required this.total,
    this.running = false,
    this.waitingForCharger = false,
  });

  final int done;
  final int total;
  final bool running;

  /// Pending, held back by «только на зарядке».
  final bool waitingForCharger;

  double get fraction => total == 0 ? 0 : (done / total).clamp(0, 1).toDouble();
}

/// Mood analysis queue (bound to the ML analyzer by integration).
abstract interface class AnalysisController {
  /// Current state, then every change.
  Stream<AnalysisProgress> watch();

  /// Starts analysis now, ignoring the charging requirement.
  Future<void> runNow();
}

/// Actions the settings screen delegates to the app.
class SettingsCallbacks {
  const SettingsCallbacks({this.onCheckUpdates});

  final VoidCallback? onCheckUpdates;
}

final folderPickerProvider = Provider<FolderPicker>((ref) => throw UnimplementedError('override'));

final scanControllerProvider = Provider<ScanController>((ref) => throw UnimplementedError('override'));

final analysisControllerProvider = Provider<AnalysisController>((ref) => throw UnimplementedError('override'));

final settingsCallbacksProvider = Provider<SettingsCallbacks>((ref) => const SettingsCallbacks());

/// App version shown in settings (integration may override with the package info).
final appVersionProvider = Provider<String>((ref) => '0.1.0');
