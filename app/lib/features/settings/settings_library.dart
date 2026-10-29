import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:oxwald_infra/oxwald_infra.dart';
import 'package:oxwald_library/oxwald_library.dart';

import '../../l10n/l10n.dart';
import '../../ui/theme/app_theme.dart';
import '../../ui/widgets/app_bottom_sheet.dart';
import '../../ui/widgets/app_icon_button.dart';
import '../../ui/widgets/section_header.dart';
import '../../ui/widgets/setting_row.dart';
import 'analysis_log_sheet.dart';
import 'settings_format.dart';
import 'settings_ports.dart';
import 'settings_widgets.dart';

/// «Папки · 3 папки, 1 исключена» → [FoldersSheet].
class FoldersRow extends StatelessWidget {
  const FoldersRow({super.key});

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    return SettingBuilder<List<String>>(
      setting: AppSettings.scanRoots,
      builder: (context, roots, _) => SettingBuilder<List<String>>(
        setting: AppSettings.folderBlacklist,
        builder: (context, excluded, _) => Semantics(
          button: true,
          child: SettingRow(
            title: l.settingsFolders,
            value: foldersSummary(l, roots.length, excluded.length),
            showChevron: true,
            onTap: () => showAppBottomSheet<void>(context: context, builder: (_) => const FoldersSheet()),
          ),
        ),
      ),
    );
  }
}

/// Scan roots and excluded folders, each with add (folder picker) / remove.
class FoldersSheet extends StatelessWidget {
  const FoldersSheet({super.key});

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    return AppBottomSheet(
      title: l.settingsFolders,
      gap: AppSpacing.s10,
      child: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            _FolderList(
              setting: AppSettings.scanRoots,
              title: l.settingsScanFolders,
              empty: l.settingsNoFolders,
              addLabel: l.settingsAddFolder,
            ),
            _FolderList(
              setting: AppSettings.folderBlacklist,
              title: l.settingsExcludedFolders,
              empty: l.settingsNoExcluded,
              addLabel: l.settingsExcludeFolder,
            ),
          ],
        ),
      ),
    );
  }
}

class _FolderList extends ConsumerWidget {
  const _FolderList({required this.setting, required this.title, required this.empty, required this.addLabel});

  final Setting<List<String>> setting;
  final String title;
  final String empty;
  final String addLabel;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = context.tokens;
    final l = context.l10n;
    return SettingBuilder<List<String>>(
      setting: setting,
      builder: (context, paths, set) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          SectionHeader(title: title),
          if (paths.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: AppSpacing.s8),
              child: Text(empty, style: AppTypography.caption.copyWith(color: t.textSecondary)),
            ),
          for (final p in paths)
            Row(
              children: [
                Expanded(
                  child: Text(displayPath(p), style: AppTypography.body.copyWith(color: t.textPrimary)),
                ),
                AppIconButton(
                  icon: Icons.close,
                  iconSize: AppSizes.iconS,
                  color: t.textSecondary,
                  semanticLabel: l.settingsRemoveFolder(displayPath(p)),
                  onPressed: () => set([
                    for (final x in paths)
                      if (x != p) x,
                  ]),
                ),
              ],
            ),
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: TextButton.icon(
              onPressed: () async {
                final picked = await ref.read(folderPickerProvider).pickFolder();
                if (picked != null && !paths.contains(picked)) set([...paths, picked]);
              },
              icon: const Icon(Icons.add, size: AppSizes.iconS),
              label: Text(addLabel),
              style: TextButton.styleFrom(foregroundColor: t.accentLight, textStyle: AppTypography.metaStrong),
            ),
          ),
        ],
      ),
    );
  }
}

/// «Пересканировать» with live phase / counter and an inline bar while a scan runs.
class RescanRow extends ConsumerStatefulWidget {
  const RescanRow({super.key});

  @override
  ConsumerState<RescanRow> createState() => _RescanRowState();
}

class _RescanRowState extends ConsumerState<RescanRow> {
  late final ScanController _scan = ref.read(scanControllerProvider);
  StreamSubscription<ScanProgress>? _sub;
  ScanProgress? _progress;
  ScanResult? _result;
  bool _failed = false;
  bool _running = false;

  @override
  void initState() {
    super.initState();
    _sub = _scan.progress.listen((p) {
      if (mounted) setState(() => _progress = p.phase == ScanPhase.done ? null : p);
    });
  }

  @override
  void dispose() {
    unawaited(_sub?.cancel());
    super.dispose();
  }

  Future<void> _rescan() async {
    setState(() {
      _running = true;
      _failed = false;
    });
    try {
      final r = await _scan.rescan();
      if (mounted) setState(() => _result = r);
    } catch (_) {
      if (mounted) setState(() => _failed = true);
    } finally {
      if (mounted) {
        setState(() {
          _running = false;
          _progress = null;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final p = _progress;
    final busy = _running || p != null;
    final caption = switch (p) {
      final p? when p.total > 0 => l.commonMetaJoin(
        scanPhaseLabel(l, p.phase),
        l.commonProgressOf(p.processed, p.total),
      ),
      final p? => scanPhaseLabel(l, p.phase),
      null when busy => l.settingsScanPhaseEnumerating,
      null when _failed => l.settingsScanFailed,
      null when _result != null => l.settingsRescanResult(_result!.added, _result!.removed),
      null => l.settingsRescanCaption,
    };
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        Semantics(
          button: true,
          enabled: !busy,
          child: SettingRow(
            title: l.settingsRescan,
            caption: caption,
            trailing: ExcludeSemantics(
              child: Icon(Icons.refresh, size: AppSizes.iconS, color: context.tokens.textSecondary),
            ),
            onTap: busy ? null : _rescan,
          ),
        ),
        if (busy)
          Padding(
            padding: const EdgeInsets.only(bottom: AppSpacing.s10),
            child: InlineProgressBar(value: p?.fraction, semanticsLabel: l.settingsRescan),
          ),
      ],
    );
  }
}

/// «Анализ настроения»: counter / state caption, «Запустить сейчас», inline bar.
class AnalysisRow extends ConsumerStatefulWidget {
  const AnalysisRow({super.key});

  @override
  ConsumerState<AnalysisRow> createState() => _AnalysisRowState();
}

class _AnalysisRowState extends ConsumerState<AnalysisRow> {
  late final AnalysisController _analysis = ref.read(analysisControllerProvider);
  late final Stream<AnalysisProgress> _stream = _analysis.watch();
  late final AnalysisDiagnostics? _diagnostics = switch (_analysis) {
    final AnalysisDiagnostics d => d,
    _ => null,
  };

  Future<void> _runNow() async {
    final messenger = ScaffoldMessenger.maybeOf(context);
    final failed = context.l10n.settingsAnalysisLogStartFailed;
    try {
      await _analysis.runNow();
    } catch (_) {
      messenger?.showSnackBar(SnackBar(content: Text(failed)));
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    return StreamBuilder<AnalysisProgress>(
      stream: _stream,
      builder: (context, snap) {
        final a = snap.data;
        final counter = a == null ? null : l.commonProgressOf(a.done, a.total);
        final caption = switch (a) {
          null => null,
          final a when a.running => l.settingsMoodAnalyzing(counter!),
          final a when a.waitingForCharger && a.done < a.total => l.settingsMoodWaitingCharge(counter!),
          _ => counter,
        };
        final canRun = a != null && !a.running && a.done < a.total;
        final button = AccentButton(label: l.settingsRunNow, onPressed: canRun ? _runNow : null);
        // Large fonts: the button goes under the label instead of squeezing it.
        final large = MediaQuery.textScalerOf(context).scale(10) > 13;
        return Padding(
          padding: const EdgeInsets.only(bottom: AppSpacing.s10),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              SettingRow(title: l.settingsMoodAnalysis, caption: caption, trailing: large ? null : button),
              if (large)
                Padding(
                  padding: const EdgeInsets.only(bottom: AppSpacing.s8),
                  child: Align(alignment: AlignmentDirectional.centerStart, child: button),
                ),
              InlineProgressBar(value: a?.fraction ?? 0, semanticsLabel: l.settingsMoodAnalysis),
              if (_diagnostics != null) _LogRow(diagnostics: _diagnostics, refreshKey: (a?.running, a?.done)),
            ],
          ),
        );
      },
    );
  }
}

/// «Журнал анализа» row: the last run's summary line (avg s/track, failures) as caption, opens [AnalysisLogSheet].
class _LogRow extends StatefulWidget {
  const _LogRow({required this.diagnostics, required this.refreshKey});

  final AnalysisDiagnostics diagnostics;

  /// Changes whenever the summary may have changed (run started/finished, counter moved).
  final Object refreshKey;

  @override
  State<_LogRow> createState() => _LogRowState();
}

class _LogRowState extends State<_LogRow> {
  String? _line;

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  @override
  void didUpdateWidget(_LogRow old) {
    super.didUpdateWidget(old);
    if (old.refreshKey != widget.refreshKey) unawaited(_load());
  }

  Future<void> _load() async {
    final line = await widget.diagnostics.debugLine();
    if (mounted && line != _line) setState(() => _line = line);
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    return SettingRow(
      title: l.settingsAnalysisLogTitle,
      caption: _line ?? l.settingsAnalysisLogNeverRun,
      showChevron: true,
      onTap: () => showAppBottomSheet<void>(
        context: context,
        builder: (_) => AnalysisLogSheet(diagnostics: widget.diagnostics),
      ),
    );
  }
}
