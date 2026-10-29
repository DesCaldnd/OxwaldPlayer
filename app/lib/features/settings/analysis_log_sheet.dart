import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../l10n/l10n.dart';
import '../../ui/theme/app_theme.dart';
import '../../ui/widgets/app_bottom_sheet.dart';
import 'settings_ports.dart';

/// «Журнал анализа»: the durable event journal of the mood analysis (worker and app), selectable, with copy / refresh /
/// clear. Refreshes itself every [refreshEvery] while open, so a running job can be watched.
class AnalysisLogSheet extends StatefulWidget {
  const AnalysisLogSheet({super.key, required this.diagnostics, this.refreshEvery = const Duration(seconds: 2)});

  final AnalysisDiagnostics diagnostics;
  final Duration refreshEvery;

  @override
  State<AnalysisLogSheet> createState() => _AnalysisLogSheetState();
}

class _AnalysisLogSheetState extends State<AnalysisLogSheet> {
  String? _text;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    unawaited(_load());
    _timer = Timer.periodic(widget.refreshEvery, (_) => unawaited(_load()));
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  Future<void> _load() async {
    final text = await widget.diagnostics.logText();
    if (mounted && text != _text) setState(() => _text = text);
  }

  Future<void> _copy() async {
    final l = context.l10n;
    final messenger = ScaffoldMessenger.maybeOf(context);
    await Clipboard.setData(ClipboardData(text: _text ?? ''));
    messenger?.showSnackBar(SnackBar(content: Text(l.settingsAnalysisLogCopied)));
  }

  Future<void> _clear() async {
    await widget.diagnostics.clearLog();
    await _load();
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final t = context.tokens;
    final text = _text;
    final empty = text == null || text.isEmpty;
    return AppBottomSheet(
      title: l.settingsAnalysisLogTitle,
      gap: AppSpacing.s10,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Wrap(
            spacing: AppSpacing.s8,
            children: [
              TextButton(onPressed: empty ? null : _copy, child: Text(l.settingsAnalysisLogCopy)),
              TextButton(onPressed: _load, child: Text(l.settingsAnalysisLogRefresh)),
              TextButton(onPressed: empty ? null : _clear, child: Text(l.settingsAnalysisLogClear)),
            ],
          ),
          Flexible(
            child: SingleChildScrollView(
              child: empty
                  ? Text(l.settingsAnalysisLogEmpty, style: AppTypography.caption.copyWith(color: t.textSecondary))
                  : SelectableText(
                      text,
                      style: AppTypography.caption.copyWith(
                        color: t.textPrimary,
                        fontFamily: 'monospace',
                        fontSize: 11,
                      ),
                    ),
            ),
          ),
        ],
      ),
    );
  }
}
