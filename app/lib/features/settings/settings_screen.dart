import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:oxwald_core/oxwald_core.dart';
import 'package:oxwald_infra/oxwald_infra.dart';

import '../../l10n/l10n.dart';
import '../../router/app_routes.dart';
import '../../ui/theme/app_theme.dart';
import '../../ui/widgets/setting_row.dart';
import 'settings_format.dart';
import 'settings_library.dart';
import 'settings_licenses.dart';
import 'settings_ports.dart';
import 'settings_widgets.dart';

export 'settings_ports.dart';

/// Settings (screen 21) at [SettingsScreen.location]: every [AppSettings] value, grouped.
class SettingsScreen extends ConsumerWidget {
  const SettingsScreen({super.key});

  static const String location = '/settings';

  /// Data transfer (screen 20).
  static const String transferLocation = '/transfer';

  static void _back(BuildContext context) {
    final router = GoRouter.maybeOf(context);
    if (router == null) {
      Navigator.of(context).maybePop();
    } else if (router.canPop()) {
      router.pop();
    } else {
      router.go(AppTab.me.path);
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = context.l10n;
    final t = context.tokens;
    final version = ref.watch(appVersionProvider);
    final callbacks = ref.watch(settingsCallbacksProvider);
    const gap = SizedBox(height: AppSpacing.s14);
    return Scaffold(
      backgroundColor: t.bg,
      body: Column(
        children: [
          PushedHeader(title: l.settingsTitle, onBack: () => _back(context)),
          Expanded(
            child: ListView(
              key: const PageStorageKey<String>('settings'),
              padding: EdgeInsets.fromLTRB(
                AppSpacing.gutter,
                AppSpacing.s8,
                AppSpacing.gutter,
                context.contentBottomOf(AppSpacing.s32),
              ),
              children: [
                const _LibraryGroup(),
                gap,
                const _PlaybackGroup(),
                gap,
                SettingGroup(
                  title: l.settingsQueueSection,
                  children: [
                    SettingSwitch(
                      setting: AppSettings.hiddenQueue,
                      title: l.queueHideShuffled,
                      caption: l.queueHideShuffledCaption,
                    ),
                  ],
                ),
                gap,
                const _TimerGroup(),
                gap,
                const _SmartGroup(),
                gap,
                SettingGroup(
                  title: l.settingsContextSection,
                  children: [
                    SettingSwitch(
                      setting: AppSettings.weatherEnabled,
                      title: l.settingsWeather,
                      caption: l.settingsWeatherCaption,
                    ),
                    SettingSwitch(
                      setting: AppSettings.locationEnabled,
                      title: l.settingsLocation,
                      caption: l.settingsLocationCaption,
                    ),
                  ],
                ),
                gap,
                const _AppearanceGroup(),
                gap,
                SettingGroup(
                  title: l.settingsDataSection,
                  children: [
                    Semantics(
                      button: true,
                      child: SettingRow(
                        title: l.statsTransfer,
                        caption: l.settingsTransferCaption,
                        showChevron: true,
                        onTap: () => GoRouter.of(context).push(SettingsScreen.transferLocation),
                      ),
                    ),
                    Semantics(
                      button: true,
                      child: SettingRow(title: l.settingsCheckUpdates, onTap: callbacks.onCheckUpdates),
                    ),
                  ],
                ),
                gap,
                SettingGroup(
                  title: l.settingsAboutSection,
                  children: [
                    SettingRow(title: l.settingsAppVersion, value: version),
                    Semantics(
                      button: true,
                      child: SettingRow(
                        title: l.settingsLicenses,
                        caption: l.settingsLicensesCaption,
                        showChevron: true,
                        onTap: () {
                          registerOxwaldLicenses();
                          showLicensePage(context: context, applicationName: l.appName, applicationVersion: version);
                        },
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: AppSpacing.s20),
                Center(
                  child: TextButton(
                    onPressed: callbacks.onCheckUpdates,
                    style: TextButton.styleFrom(foregroundColor: t.textTertiary, textStyle: AppTypography.small),
                    child: Text(l.settingsVersion(version), textAlign: TextAlign.center),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _LibraryGroup extends StatelessWidget {
  const _LibraryGroup();

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    return SettingGroup(
      title: l.settingsLibrarySection,
      children: [
        const FoldersRow(),
        SettingBuilder<int>(
          setting: AppSettings.minDurationSec,
          builder: (context, v, set) => SliderRow(
            title: l.settingsMinDuration,
            caption: l.settingsMinDurationCaption,
            value: v.toDouble(),
            min: 0,
            max: 120,
            divisions: 24,
            format: (x) => secondsOrOff(l, x.round()),
            onCommit: (x) => set(x.round()),
          ),
        ),
        SettingSwitch(
          setting: AppSettings.useMediaStore,
          title: l.settingsUseMediaStore,
          caption: l.settingsUseMediaStoreCaption,
        ),
        const RescanRow(),
      ],
    );
  }
}

class _PlaybackGroup extends StatelessWidget {
  const _PlaybackGroup();

  static const _skipBack = [5, 10, 15, 30, 60];
  static const _skipForward = [10, 15, 30, 45, 60];
  static const _rewind = [0, 3, 5, 10, 30];

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    Widget seconds(Setting<int> s, String title, List<int> options, {String? caption}) => SettingBuilder<int>(
      setting: s,
      builder: (context, v, set) => ChoiceRow<int>(
        title: title,
        caption: caption,
        value: v,
        options: [for (final o in withCurrent(options, v)) Choice(o, secondsOrOff(l, o))],
        onSelected: set,
      ),
    );
    return SettingGroup(
      title: l.settingsPlaybackSection,
      children: [
        SettingBuilder<FocusLossBehavior>(
          setting: AppSettings.focusLossBehavior,
          builder: (context, v, set) => Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              ChoiceRow<FocusLossBehavior>(
                title: l.settingsAudioFocus,
                caption: l.settingsAudioFocusCaption,
                value: v,
                options: [for (final b in FocusLossBehavior.values) Choice(b, focusLossLabel(l, b))],
                note: l.settingsFocusCallsNote,
                onSelected: set,
              ),
              if (v == FocusLossBehavior.duck)
                SettingBuilder<double>(
                  setting: AppSettings.duckLevel,
                  builder: (context, d, setD) => SliderRow(
                    title: l.settingsDuckLevel,
                    value: d,
                    min: 0,
                    max: 1,
                    divisions: 20,
                    format: (x) => percent(l, x),
                    onCommit: setD,
                  ),
                ),
            ],
          ),
        ),
        SettingSwitch(setting: AppSettings.gapless, title: l.settingsGapless, caption: l.settingsGaplessCaption),
        SettingBuilder<int>(
          setting: AppSettings.crossfadeSec,
          builder: (context, v, set) => SliderRow(
            title: l.settingsCrossfade,
            value: v.toDouble(),
            min: 0,
            max: 12,
            divisions: 12,
            format: (x) => secondsOrOff(l, x.round()),
            onCommit: (x) => set(x.round()),
          ),
        ),
        SettingBuilder<ReplayGainMode>(
          setting: AppSettings.replayGain,
          builder: (context, v, set) => ChoiceRow<ReplayGainMode>(
            title: l.settingsNormalization,
            value: v,
            options: [for (final m in ReplayGainMode.values) Choice(m, replayGainLabel(l, m))],
            onSelected: set,
          ),
        ),
        seconds(AppSettings.skipBackSec, l.settingsSkipBack, _skipBack, caption: l.settingsBooksCaption),
        seconds(AppSettings.skipForwardSec, l.settingsSkipForward, _skipForward),
        seconds(AppSettings.resumeRewindSec, l.settingsResumeRewind, _rewind),
        SettingSwitch(setting: AppSettings.dislikedExcludedFromShuffle, title: l.settingsDislikedExcluded),
      ],
    );
  }
}

class _TimerGroup extends StatelessWidget {
  const _TimerGroup();

  static const _fade = [0, 10, 30, 60];

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    return SettingGroup(
      title: l.settingsTimerSection,
      children: [
        SettingBuilder<int>(
          setting: AppSettings.sleepFadeSec,
          builder: (context, v, set) => ChoiceRow<int>(
            title: l.settingsSleepFade,
            caption: l.playerTimerFadeInfo,
            value: v,
            options: [for (final o in withCurrent(_fade, v)) Choice(o, secondsOrOff(l, o))],
            onSelected: set,
          ),
        ),
        SettingSwitch(setting: AppSettings.shakeToExtend, title: l.timerShakeExtend(10)),
      ],
    );
  }
}

class _SmartGroup extends StatelessWidget {
  const _SmartGroup();

  static Future<void> _confirmOnline(BuildContext context, bool value, ValueChanged<bool> set) async {
    if (!value) {
      set(false);
      return;
    }
    final l = context.l10n;
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(l.settingsOnlineRecoDialogTitle),
        content: Text(l.settingsOnlineRecoDialogBody),
        actions: [
          TextButton(onPressed: () => Navigator.of(context).pop(false), child: Text(l.commonCancel)),
          TextButton(onPressed: () => Navigator.of(context).pop(true), child: Text(l.settingsAllow)),
        ],
      ),
    );
    if (ok ?? false) set(true);
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    return SettingGroup(
      title: l.settingsSmartSection,
      children: [
        SettingBuilder<double>(
          setting: AppSettings.similarityAlpha,
          builder: (context, v, set) => SliderRow(
            title: l.settingsSimilarity,
            value: v,
            min: 0,
            max: 1,
            divisions: 20,
            format: (x) => l.commonMetaJoin(l.settingsSimilarityMood, percent(l, 1 - x)),
            startLabel: l.settingsSimilarityMood,
            endLabel: l.settingsSimilaritySound,
            onCommit: set,
          ),
        ),
        const AnalysisRow(),
        SettingSwitch(setting: AppSettings.analysisOnlyCharging, title: l.settingsAnalyzeOnCharge),
        SettingSwitch(
          setting: AppSettings.onlineRecommendations,
          title: l.settingsOnlineReco,
          caption: l.settingsOnlineRecoCaption,
          onChanged: (v, set) => _confirmOnline(context, v, set),
        ),
        SettingSwitch(
          setting: AppSettings.autoLyricsOnWifi,
          title: l.settingsAutoLyrics,
          caption: l.settingsAutoLyricsCaption,
        ),
      ],
    );
  }
}

class _AppearanceGroup extends StatelessWidget {
  const _AppearanceGroup();

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    return SettingGroup(
      title: l.settingsAppearanceSection,
      children: [
        SettingBuilder<AppThemeMode>(
          setting: AppSettings.themeMode,
          builder: (context, v, set) => ChoiceRow<AppThemeMode>(
            title: l.settingsTheme,
            value: v,
            options: [
              for (final m in const [AppThemeMode.dark, AppThemeMode.light, AppThemeMode.system])
                Choice(m, themeLabel(l, m)),
            ],
            onSelected: set,
          ),
        ),
        SettingSwitch(
          setting: AppSettings.materialYou,
          title: l.settingsMaterialYou,
          caption: l.settingsMaterialYouCaption,
        ),
        SettingSwitch(
          setting: AppSettings.dynamicBackground,
          title: l.settingsDynamicBackground,
          caption: l.settingsDynamicBackgroundCaption,
        ),
        SettingBuilder<bool>(
          setting: AppSettings.dynamicBackground,
          builder: (context, on, _) => SettingBuilder<double>(
            setting: AppSettings.backgroundIntensity,
            builder: (context, v, set) => SliderRow(
              title: l.settingsBackgroundIntensity,
              value: v,
              min: 0,
              max: 1,
              divisions: 10,
              enabled: on,
              format: (x) => percent(l, x),
              onCommit: set,
            ),
          ),
        ),
        SettingBuilder<String>(
          setting: AppSettings.locale,
          builder: (context, v, set) => ChoiceRow<String>(
            title: l.settingsLanguage,
            value: v,
            options: [for (final tag in withCurrentTag(v)) Choice(tag, localeLabel(l, tag))],
            onSelected: set,
          ),
        ),
      ],
    );
  }
}

/// [localeOptions] plus an unknown stored tag.
List<String> withCurrentTag(String tag) => localeOptions.contains(tag) ? localeOptions : [...localeOptions, tag];
