import 'package:oxwald_core/oxwald_core.dart';
import 'package:oxwald_infra/oxwald_infra.dart';
import 'package:oxwald_library/oxwald_library.dart';

import '../../l10n/l10n.dart';

/// Primary shared-storage root on Android.
const String storageRoot = '/storage/emulated/0';

/// `/storage/emulated/0/Music` → `/Music`; other volumes are shown as is.
String displayPath(String path) {
  if (path == storageRoot) return '/';
  if (path.startsWith('$storageRoot/')) return path.substring(storageRoot.length);
  return path;
}

String focusLossLabel(AppLocalizations l, FocusLossBehavior b) => switch (b) {
  FocusLossBehavior.pause => l.settingsFocusPause,
  FocusLossBehavior.duck => l.settingsFocusDuck,
  FocusLossBehavior.keepPlaying => l.settingsAudioFocusValue,
};

String replayGainLabel(AppLocalizations l, ReplayGainMode m) => switch (m) {
  ReplayGainMode.off => l.settingsReplayGainOff,
  ReplayGainMode.track => l.settingsReplayGainTrack,
  ReplayGainMode.album => l.settingsNormalizationAlbum,
};

String themeLabel(AppLocalizations l, AppThemeMode m) => switch (m) {
  AppThemeMode.dark => l.settingsThemeDark,
  AppThemeMode.light => l.settingsThemeLight,
  AppThemeMode.system => l.settingsThemeSystem,
};

/// Values of [AppSettings.locale] offered in the picker.
const List<String> localeOptions = ['system', 'ru', 'en'];

String localeLabel(AppLocalizations l, String tag) => switch (tag) {
  'ru' => l.settingsLanguageRu,
  'en' => l.settingsLanguageEn,
  'system' => l.settingsLanguageSystem,
  _ => tag,
};

/// `0` → «выкл», else «N с».
String secondsOrOff(AppLocalizations l, int seconds) => seconds == 0 ? l.settingsOff : l.settingsSeconds(seconds);

String percent(AppLocalizations l, double fraction) => l.commonPercent((fraction * 100).round());

/// «3 папки, 1 исключена» / «3 папки».
String foldersSummary(AppLocalizations l, int roots, int excluded) {
  final r = l.commonFolders(roots);
  return excluded == 0 ? r : l.commonCommaJoin(r, l.settingsFoldersExcluded(excluded));
}

/// Phase line of a running scan.
String scanPhaseLabel(AppLocalizations l, ScanPhase phase) => switch (phase) {
  ScanPhase.enumerating => l.settingsScanPhaseEnumerating,
  ScanPhase.processing => l.settingsScanPhaseProcessing,
  ScanPhase.finishing => l.settingsScanPhaseFinishing,
  ScanPhase.done => l.onboardingScanDone,
};

/// [options] with [current] inserted (sorted) when it is not one of them.
List<int> withCurrent(List<int> options, int current) =>
    options.contains(current) ? options : ([...options, current]..sort());
