import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../domain/transfer.dart';
import '../../l10n/l10n.dart';
import '../../ui/theme/app_theme.dart';
import '../settings/settings_widgets.dart' show PushedHeader;
import 'logic/transfer_controller.dart';
import 'qr_scanner_view.dart';
import 'transfer_strings.dart';
import 'transfer_widgets.dart';

/// Builds the camera view; replaced by a fake in tests.
typedef ScannerBuilder = Widget Function(BuildContext context, ValueChanged<String> onCode);

Widget _defaultScanner(BuildContext context, ValueChanged<String> onCode) => QrScannerView(onCode: onCode);

/// «Перенос на новый телефон» (screen 20, §11.2): send (QR / file) and receive (scan / file).
class TransferScreen extends ConsumerWidget {
  const TransferScreen({super.key, this.scannerBuilder = _defaultScanner, this.onBack});

  static const String location = '/transfer';

  final ScannerBuilder scannerBuilder;
  final VoidCallback? onBack;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = context.tokens;
    final l = context.l10n;
    final s = ref.watch(transferControllerProvider);
    final c = ref.read(transferControllerProvider.notifier);
    return Scaffold(
      backgroundColor: t.bg,
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          PushedHeader(title: l.transferTitle, onBack: onBack ?? () => Navigator.of(context).maybePop()),
          Padding(
            padding: const EdgeInsets.fromLTRB(AppSpacing.gutter, AppSpacing.s8, AppSpacing.gutter, AppSpacing.s12),
            child: TransferSegmented(
              labels: [l.transferSend, l.transferReceive],
              selected: s.tab.index,
              onSelected: (i) => c.setTab(TransferTab.values[i]),
            ),
          ),
          Expanded(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(AppSpacing.gutter, 0, AppSpacing.gutter, AppSpacing.bottomSafe),
              child: s.tab == TransferTab.send
                  ? _SendTab(state: s, controller: c)
                  : _ReceiveTab(state: s, controller: c, scannerBuilder: scannerBuilder),
            ),
          ),
        ],
      ),
    );
  }
}

class _ErrorCard extends StatelessWidget {
  const _ErrorCard({required this.message, required this.onRetry});

  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        TransferCard(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(Icons.error_outline, color: t.warnText, size: 22),
              const SizedBox(width: AppSpacing.s12),
              Expanded(
                child: Text(message, style: AppTypography.body.copyWith(color: t.textPrimary)),
              ),
            ],
          ),
        ),
        const SizedBox(height: AppSpacing.s12),
        TransferButton(label: TransferStrings.retry, onPressed: onRetry),
      ],
    );
  }
}

// ------------------------------------------------------------------ sender

class _SendTab extends StatelessWidget {
  const _SendTab({required this.state, required this.controller});

  final TransferUiState state;
  final TransferController controller;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final l = context.l10n;
    final s = state;
    final o = s.overview;
    final editable = !s.busy;
    final est = s.audioEstimate;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        TransferCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: const EdgeInsets.only(bottom: AppSpacing.s6),
                child: Text(l.transferWhat, style: AppTypography.cardTitle.copyWith(color: t.textPrimary)),
              ),
              TransferOptionRow(
                label: l.transferListeningStats,
                note: o == null ? null : countEvents(o.events),
                checked: true,
              ),
              TransferOptionRow(label: l.transferLikes, note: o == null ? null : groupN(o.ratings), checked: true),
              TransferOptionRow(
                label: l.transferPlaylistsQueue,
                note: o == null ? null : groupN(o.playlists),
                checked: true,
              ),
              TransferOptionRow(
                label: l.transferBookProgress,
                note: o == null ? null : countBooks(o.books),
                checked: true,
              ),
              TransferOptionRow(
                label: l.transferMoodModel,
                note: o == null ? null : countTracks(o.analyzedTracks),
                checked: true,
              ),
              Divider(height: AppSpacing.s20, color: t.divider),
              TransferOptionRow(
                label: l.transferAudioFiles,
                note: est?.shortLabel,
                checked: s.includeAudio,
                onChanged: editable ? (_) => controller.toggleAudio() : null,
              ),
              if (s.includeAudio && o != null && o.folders.isNotEmpty) ...[
                Padding(
                  padding: const EdgeInsets.only(top: AppSpacing.s8, left: 34),
                  child: Text(TransferStrings.folders, style: AppTypography.small.copyWith(color: t.textTertiary)),
                ),
                for (final f in o.folders)
                  TransferOptionRow(
                    key: ValueKey('folder:$f'),
                    label: folderName(f),
                    checked: s.folders.contains(f),
                    indent: 34,
                    onChanged: editable ? (_) => controller.toggleFolder(f) : null,
                  ),
              ],
            ],
          ),
        ),
        const SizedBox(height: AppSpacing.s16),
        ..._status(context),
        const SizedBox(height: AppSpacing.s14),
        Text(l.transferFootnote, style: AppTypography.caption.copyWith(color: t.textTertiary)),
      ],
    );
  }

  List<Widget> _status(BuildContext context) {
    final t = context.tokens;
    final l = context.l10n;
    final s = state;
    switch (s.stage) {
      case TransferStage.idle:
        return [
          TransferButton(
            label: TransferStrings.showQr,
            icon: Icons.qr_code_2,
            primary: true,
            onPressed: controller.startSend,
          ),
          const SizedBox(height: AppSpacing.s12),
          TransferButton(label: l.transferSaveFile, icon: Icons.download_outlined, onPressed: controller.saveFile),
        ];
      case TransferStage.preparing:
        return [ProgressCard(title: TransferStrings.preparing, value: s.progress, detail: s.progress?.let(percent))];
      case TransferStage.waiting:
        return [
          QrCard(payload: s.qrPayload ?? '', title: l.transferQrSubtitle, body: l.transferQrBody),
          const SizedBox(height: AppSpacing.s12),
          Text(TransferStrings.waiting, style: AppTypography.meta.copyWith(color: t.textSecondary)),
          const SizedBox(height: AppSpacing.s12),
          TransferButton(label: TransferStrings.cancel, onPressed: controller.cancelSend),
        ];
      case TransferStage.transferring:
      case TransferStage.verifying:
      case TransferStage.importing:
        return [
          ProgressCard(title: TransferStrings.sending, value: s.progress, detail: s.progress?.let(percent)),
          const SizedBox(height: AppSpacing.s12),
          TransferButton(label: TransferStrings.cancel, onPressed: controller.cancelSend),
        ];
      case TransferStage.done:
        return [
          TransferCard(
            child: Row(
              children: [
                Icon(Icons.check_circle_outline, color: t.accent, size: 22),
                const SizedBox(width: AppSpacing.s12),
                Expanded(
                  child: Text(TransferStrings.sentDone, style: AppTypography.body.copyWith(color: t.textPrimary)),
                ),
              ],
            ),
          ),
          const SizedBox(height: AppSpacing.s12),
          TransferButton(label: TransferStrings.done, onPressed: controller.reset),
        ];
      case TransferStage.saved:
        return [
          TransferCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(TransferStrings.saved, style: AppTypography.cardTitle.copyWith(color: t.textPrimary)),
                const SizedBox(height: AppSpacing.s6),
                SelectableText(s.savedPath ?? '', style: AppTypography.small.copyWith(color: t.textSecondary)),
              ],
            ),
          ),
          const SizedBox(height: AppSpacing.s12),
          TransferButton(
            label: TransferStrings.share,
            icon: Icons.share_outlined,
            primary: true,
            onPressed: controller.shareSaved,
          ),
          const SizedBox(height: AppSpacing.s12),
          TransferButton(label: TransferStrings.done, onPressed: controller.reset),
        ];
      case TransferStage.error:
        return [_ErrorCard(message: s.error ?? '', onRetry: controller.reset)];
    }
  }
}

/// 341 → «341», 18420 → «18 420».
String groupN(int n) => countNumber(n);

// ---------------------------------------------------------------- receiver

class _ReceiveTab extends StatelessWidget {
  const _ReceiveTab({required this.state, required this.controller, required this.scannerBuilder});

  final TransferUiState state;
  final TransferController controller;
  final ScannerBuilder scannerBuilder;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final s = state;
    switch (s.stage) {
      case TransferStage.idle:
      case TransferStage.saved:
      case TransferStage.waiting:
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            ClipRRect(
              borderRadius: AppRadii.all(AppRadii.r16),
              child: SizedBox(
                height: 300,
                child: ColoredBox(color: t.surface1, child: scannerBuilder(context, controller.onScanned)),
              ),
            ),
            const SizedBox(height: AppSpacing.s12),
            Text(
              TransferStrings.scanHint,
              textAlign: TextAlign.center,
              style: AppTypography.meta.copyWith(color: t.textSecondary),
            ),
            const SizedBox(height: AppSpacing.s16),
            TransferButton(
              label: TransferStrings.pickFile,
              icon: Icons.folder_open_outlined,
              onPressed: controller.pickAndImport,
            ),
            const SizedBox(height: AppSpacing.s14),
            Text(TransferStrings.receiveFootnote, style: AppTypography.caption.copyWith(color: t.textTertiary)),
          ],
        );
      case TransferStage.preparing:
      case TransferStage.transferring:
      case TransferStage.verifying:
      case TransferStage.importing:
        final title = switch (s.stage) {
          TransferStage.verifying => TransferStrings.verifying,
          TransferStage.importing => TransferStrings.importing,
          _ => TransferStrings.sending,
        };
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            ProgressCard(title: title, value: s.progress, detail: s.progress?.let(percent)),
            if (s.stage == TransferStage.transferring) ...[
              const SizedBox(height: AppSpacing.s12),
              TransferButton(label: TransferStrings.cancel, onPressed: controller.cancelReceive),
            ],
          ],
        );
      case TransferStage.done:
        return _ResultView(result: s.result, onDone: controller.reset);
      case TransferStage.error:
        return _ErrorCard(message: s.error ?? '', onRetry: controller.reset);
    }
  }
}

/// How many unmatched tracks the list shows before «и ещё N».
const unmatchedShown = 100;

class _ResultView extends StatelessWidget {
  const _ResultView({required this.result, required this.onDone});

  final TransferResult? result;
  final VoidCallback onDone;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final r = result;
    if (r == null) return const SizedBox.shrink();
    final shown = r.unmatched.take(unmatchedShown).toList();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        TransferCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(Icons.check_circle_outline, color: t.accent, size: 22),
                  const SizedBox(width: AppSpacing.s12),
                  Expanded(
                    child: Text(r.summary, style: AppTypography.cardTitleL.copyWith(color: t.textPrimary)),
                  ),
                ],
              ),
              if (r.audioRestored > 0) ...[
                const SizedBox(height: AppSpacing.s8),
                Text(
                  'Скопировано аудиофайлов: ${r.audioRestored}',
                  style: AppTypography.meta.copyWith(color: t.textSecondary),
                ),
              ],
            ],
          ),
        ),
        if (r.unmatched.isNotEmpty) ...[
          Padding(
            padding: const EdgeInsets.only(top: AppSpacing.s16, bottom: AppSpacing.s8),
            child: Text(
              '${TransferStrings.notFound.toUpperCase()} · ${r.unmatched.length}',
              style: AppTypography.overline.copyWith(color: t.textTertiary),
            ),
          ),
          TransferCard(
            padding: const EdgeInsets.symmetric(horizontal: AppSpacing.s16, vertical: AppSpacing.s8),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                for (final name in shown)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: AppSpacing.s6),
                    child: Text(
                      name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppTypography.meta.copyWith(color: t.textSecondary),
                    ),
                  ),
                if (r.unmatched.length > shown.length)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: AppSpacing.s6),
                    child: Text(
                      'и ещё ${r.unmatched.length - shown.length}',
                      style: AppTypography.meta.copyWith(color: t.textTertiary),
                    ),
                  ),
              ],
            ),
          ),
        ],
        const SizedBox(height: AppSpacing.s16),
        TransferButton(label: TransferStrings.done, primary: true, onPressed: onDone),
      ],
    );
  }
}

extension _Let<T> on T {
  R let<R>(R Function(T) f) => f(this);
}
