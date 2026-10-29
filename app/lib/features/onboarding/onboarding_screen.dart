import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:oxwald_infra/oxwald_infra.dart';
import 'package:oxwald_library/oxwald_library.dart';
import 'package:oxwald_platform/oxwald_platform.dart';

import '../../domain/providers.dart';
import '../../l10n/l10n.dart';
import '../../router/app_routes.dart';
import '../../ui/theme/app_theme.dart';
import '../../ui/widgets/app_icon_button.dart';
import '../../ui/widgets/setting_row.dart';
import '../settings/settings_format.dart';
import '../settings/settings_ports.dart';
import '../settings/settings_widgets.dart';
import 'onboarding_ports.dart';
import 'onboarding_widgets.dart';

export 'onboarding_ports.dart';

enum _ScanState { idle, running, done, failed }

/// First launch (screen 05) at [OnboardingScreen.location]: permissions → folders → context → scan.
class OnboardingScreen extends ConsumerStatefulWidget {
  const OnboardingScreen({super.key});

  static const String location = '/onboarding';

  @override
  ConsumerState<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _OnboardingScreenState extends ConsumerState<OnboardingScreen> with WidgetsBindingObserver {
  late final AppSettings _settings = ref.read(appSettingsProvider);
  late final PermissionsPort _permissions = ref.read(permissionsPortProvider);

  StoragePermissionStatus? _status;
  List<String>? _folders;
  _ScanState _scan = _ScanState.idle;
  ScanProgress? _progress;
  ({int tracks, int books})? _counts;
  StreamSubscription<ScanProgress>? _progressSub;
  bool _requesting = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    unawaited(_refreshStatus());
    unawaited(_loadFolders());
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    unawaited(_progressSub?.cancel());
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // Back from system settings («Все файлы», app settings).
    if (state == AppLifecycleState.resumed) unawaited(_refreshStatus());
  }

  Future<void> _refreshStatus() async {
    try {
      final s = await _permissions.status();
      if (mounted) setState(() => _status = s);
    } catch (_) {
      // Channel unavailable: keep the request button.
    }
  }

  Future<void> _loadFolders() async {
    final saved = await _settings.get(AppSettings.scanRoots);
    if (mounted) setState(() => _folders = saved.isEmpty ? [...defaultScanFolders] : [...saved]);
  }

  Future<void> _request() async {
    setState(() => _requesting = true);
    try {
      final s = _status?.audio == PermissionState.permanentlyDenied
          ? await _openAppSettings()
          : await _permissions.request(notifications: true);
      if (mounted && s != null) setState(() => _status = s);
    } catch (_) {
      // busy / no_activity: the user can tap again.
    } finally {
      if (mounted) setState(() => _requesting = false);
    }
  }

  Future<StoragePermissionStatus?> _openAppSettings() async {
    await _permissions.openAppSettings();
    return null;
  }

  Future<void> _addFolder() async {
    final picked = await ref.read(folderPickerProvider).pickFolder();
    final folders = _folders ?? const [];
    if (picked != null && !folders.contains(picked) && mounted) setState(() => _folders = [...folders, picked]);
  }

  Future<void> _startScan() async {
    final scan = ref.read(scanControllerProvider);
    setState(() {
      _scan = _ScanState.running;
      _progress = null;
    });
    await _settings.set(AppSettings.scanRoots, _folders ?? const <String>[]);
    unawaited(_progressSub?.cancel());
    _progressSub = scan.progress.listen((p) {
      if (mounted) setState(() => _progress = p);
    });
    try {
      await scan.rescan();
      final counts = await scan.libraryCounts();
      if (mounted) {
        setState(() {
          _counts = counts;
          _scan = _ScanState.done;
        });
      }
    } catch (_) {
      if (mounted) setState(() => _scan = _ScanState.failed);
    }
  }

  Future<void> _finish() async {
    if (_scan == _ScanState.idle) await _settings.set(AppSettings.scanRoots, _folders ?? const <String>[]);
    await _settings.set(onboardingDoneSetting, true);
    if (mounted) GoRouter.of(context).go(AppTab.music.path);
  }

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final l = context.l10n;
    final top = math.max(72.0, MediaQuery.paddingOf(context).top + AppSpacing.s24);
    const gap = SizedBox(height: AppSpacing.s22);
    return Scaffold(
      backgroundColor: t.bg,
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(
            child: SingleChildScrollView(
              padding: EdgeInsets.fromLTRB(
                AppSpacing.gutterOnboarding,
                top,
                AppSpacing.gutterOnboarding,
                AppSpacing.s16,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  OnboardingLogo(name: l.appName),
                  gap,
                  Semantics(
                    header: true,
                    child: Text(l.onboardingTitle, style: AppTypography.displayTitle.copyWith(color: t.textPrimary)),
                  ),
                  const SizedBox(height: AppSpacing.s8),
                  Text(l.onboardingSubtitle, style: AppTypography.body.copyWith(color: t.textSecondary, height: 1.45)),
                  gap,
                  _permissionStep(context),
                  const SizedBox(height: AppSpacing.s12),
                  _foldersStep(context),
                  const SizedBox(height: AppSpacing.s12),
                  _contextStep(context),
                ],
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(
              AppSpacing.gutterOnboarding,
              AppSpacing.s8,
              AppSpacing.gutterOnboarding,
              AppSpacing.s32,
            ),
            child: _bottom(context),
          ),
        ],
      ),
    );
  }

  Widget _permissionStep(BuildContext context) {
    final l = context.l10n;
    final t = context.tokens;
    final s = _status;
    final granted = s?.canScan ?? false;
    String stateText(PermissionState p) => p == PermissionState.granted ? l.onboardingGranted : l.onboardingDenied;
    return StepCard(
      number: 1,
      done: granted,
      title: l.onboardingAudioAccess,
      caption: granted
          ? l.onboardingGranted
          : (s == null || s.audio == PermissionState.denied ? l.onboardingAudioAccessCaption : l.onboardingDenied),
      children: [
        if (s != null && s.notifications != PermissionState.notApplicable)
          SettingRow(
            title: l.onboardingNotifications,
            caption: l.onboardingNotificationsCaption,
            value: stateText(s.notifications),
          ),
        if (s != null && s.manageAllFiles != PermissionState.notApplicable)
          SettingRow(
            title: l.onboardingAllFiles,
            caption: l.onboardingAllFilesCaption,
            value: s.manageAllFiles == PermissionState.granted ? l.onboardingGranted : null,
            trailing: s.manageAllFiles == PermissionState.granted
                ? null
                : TextButton(
                    onPressed: () => unawaited(_permissions.openManageAllFilesSettings()),
                    style: TextButton.styleFrom(foregroundColor: t.accentLight, textStyle: AppTypography.metaStrong),
                    child: Text(l.onboardingAllFilesAction),
                  ),
          ),
      ],
    );
  }

  Widget _foldersStep(BuildContext context) {
    final l = context.l10n;
    final t = context.tokens;
    final folders = _folders ?? const <String>[];
    return StepCard(
      number: 2,
      title: l.onboardingScanFolders,
      trailing: TextButton(
        onPressed: _scan == _ScanState.running ? null : _addFolder,
        style: TextButton.styleFrom(foregroundColor: t.accent, textStyle: AppTypography.metaStrong),
        child: Text(l.onboardingAddFolder),
      ),
      children: [
        for (final f in folders)
          Row(
            children: [
              Expanded(
                child: Text(displayPath(f), style: AppTypography.body.copyWith(color: t.textSecondaryStrong)),
              ),
              AppIconButton(
                icon: Icons.close,
                iconSize: AppSizes.iconXS,
                width: 36,
                height: 36,
                color: t.textTertiary,
                semanticLabel: l.onboardingRemoveFolder(displayPath(f)),
                onPressed: _scan == _ScanState.running
                    ? null
                    : () => setState(
                        () => _folders = [
                          for (final x in folders)
                            if (x != f) x,
                        ],
                      ),
              ),
            ],
          ),
        const SizedBox(height: AppSpacing.s4),
        SettingBuilder<int>(
          setting: AppSettings.minDurationSec,
          builder: (context, sec, _) =>
              Text(l.onboardingSkipShort(sec), style: AppTypography.caption.copyWith(color: t.textTertiary)),
        ),
      ],
    );
  }

  Widget _contextStep(BuildContext context) {
    final l = context.l10n;
    return StepCard(
      number: 3,
      title: l.onboardingContext,
      caption: l.onboardingContextCaption,
      children: [
        SettingBuilder<bool>(
          setting: AppSettings.weatherEnabled,
          builder: (context, weather, setWeather) => SettingBuilder<bool>(
            setting: AppSettings.locationEnabled,
            builder: (context, location, setLocation) => SwitchRow(
              title: l.onboardingLocationWeather,
              value: weather && location,
              onChanged: (v) {
                setWeather(v);
                setLocation(v);
              },
            ),
          ),
        ),
      ],
    );
  }

  Widget _bottom(BuildContext context) {
    final l = context.l10n;
    final t = context.tokens;
    final canScan = _status?.canScan ?? false;
    final p = _progress;
    final (String label, VoidCallback? action) = switch (_scan) {
      _ScanState.running || _ScanState.done => (l.onboardingGoToMusic, _finish),
      _ when !canScan => (
        _status?.audio == PermissionState.permanentlyDenied ? l.onboardingOpenSettings : l.onboardingAllowAccess,
        _requesting ? null : _request,
      ),
      _ => (l.onboardingStartScan, _startScan),
    };
    final status = switch (_scan) {
      _ScanState.idle => null,
      _ScanState.failed => l.settingsScanFailed,
      _ScanState.done => l.onboardingScanDone,
      _ScanState.running =>
        p == null || p.phase == ScanPhase.enumerating ? l.onboardingScanning : scanPhaseLabel(l, p.phase),
    };
    final small = AppTypography.meta.copyWith(color: t.textSecondary);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        if (status != null) ...[
          Semantics(
            liveRegion: true,
            child: Row(
              children: [
                Expanded(child: Text(status, style: small)),
                if (p != null) Text(l.commonFiles(p.total > 0 ? p.total : p.processed), style: small),
              ],
            ),
          ),
          const SizedBox(height: AppSpacing.s8),
          GradientProgressBar(
            value: _scan == _ScanState.done ? 1 : (_scan == _ScanState.failed ? 0 : p?.fraction),
            semanticsLabel: l.onboardingScanning,
          ),
          if (_counts != null) ...[
            const SizedBox(height: AppSpacing.s8),
            Text(
              l.onboardingFound(l.commonTracks(_counts!.tracks), l.commonAudiobooks(_counts!.books)),
              style: AppTypography.caption.copyWith(color: t.textTertiary),
            ),
          ],
          const SizedBox(height: AppSpacing.s16),
        ],
        FilledButton(
          onPressed: action,
          style: FilledButton.styleFrom(
            backgroundColor: t.textPrimary,
            foregroundColor: t.textOnLight,
            minimumSize: const Size.fromHeight(52),
            shape: RoundedRectangleBorder(borderRadius: AppRadii.all(AppRadii.r16)),
            textStyle: AppTypography.listTitleStrong,
          ),
          child: Text(label, textAlign: TextAlign.center),
        ),
        if (_scan == _ScanState.idle && !canScan)
          TextButton(
            onPressed: _finish,
            style: TextButton.styleFrom(foregroundColor: t.textSecondary),
            child: Text(l.onboardingSkip),
          ),
      ],
    );
  }
}
