import 'package:flutter/material.dart';

import '../../domain/discover.dart';
import '../../l10n/l10n.dart';
import '../../ui/theme/app_theme.dart';
import '../../ui/widgets/widgets.dart';
import 'discover_controller.dart';
import 'discover_format.dart';

/// Cover from a URL over the placeholder gradient; a failed load leaves the gradient.
class _Cover extends StatelessWidget {
  const _Cover({required this.item});

  final DiscoverItem item;

  @override
  Widget build(BuildContext context) {
    final url = item.coverUrl;
    return Stack(
      children: [
        CoverArt(size: 64, radius: AppRadii.r10, seed: item.id),
        if (url != null)
          Positioned.fill(
            child: ExcludeSemantics(
              child: ClipRRect(
                borderRadius: AppRadii.all(AppRadii.r10),
                child: Image.network(url, fit: BoxFit.cover, errorBuilder: (_, _, _) => const SizedBox.shrink()),
              ),
            ),
          ),
      ],
    );
  }
}

/// DiscoverCard (component 52): a legally downloadable album / track.
class DiscoverCard extends StatelessWidget {
  const DiscoverCard({super.key, required this.item, required this.download, required this.onDownload});

  final DiscoverItem item;
  final DiscoverDownload? download;
  final VoidCallback onDownload;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final l10n = context.l10n;
    final d = download;
    final running = d?.phase == DownloadPhase.running;
    return Container(
      padding: const EdgeInsets.all(AppSpacing.s12),
      decoration: BoxDecoration(color: t.surface1, borderRadius: AppRadii.all(AppRadii.r16)),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _Cover(item: item),
          const SizedBox(width: AppSpacing.rowGap),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(item.title, style: AppTypography.listTitleStrong.copyWith(color: t.textPrimary)),
                const SizedBox(height: AppSpacing.s2),
                Text(cardMeta(l10n, item), style: AppTypography.caption.copyWith(color: t.textSecondary)),
                const SizedBox(height: AppSpacing.s2),
                Text(
                  d?.phase == DownloadPhase.failed ? l10n.discoverDownloadFailed : reasonText(l10n, item.reason),
                  style: AppTypography.small.copyWith(color: t.accentLight),
                ),
                const SizedBox(height: AppSpacing.s2),
                Text(
                  '${item.source.label} · ${item.license?.label ?? ''}',
                  style: AppTypography.navLabel.copyWith(color: t.textTertiary),
                ),
                if (running) ...[
                  const SizedBox(height: AppSpacing.s6),
                  ClipRRect(
                    borderRadius: AppRadii.all(AppRadii.r2),
                    child: LinearProgressIndicator(
                      key: ValueKey('progress-${item.id}'),
                      value: d!.progress,
                      minHeight: 4,
                      color: t.accent,
                      backgroundColor: t.track,
                    ),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(width: AppSpacing.rowGap),
          _Trailing(item: item, download: d, onDownload: onDownload),
        ],
      ),
    );
  }
}

class _Trailing extends StatelessWidget {
  const _Trailing({required this.item, required this.download, required this.onDownload});

  final DiscoverItem item;
  final DiscoverDownload? download;
  final VoidCallback onDownload;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final l10n = context.l10n;
    final d = download;
    if (d?.phase == DownloadPhase.running) {
      final percent = '${(d!.progress * 100).round()}%';
      return Semantics(
        label: l10n.discoverDownloadingPercent(percent),
        excludeSemantics: true,
        child: SizedBox(
          height: AppSizes.hitTarget,
          child: Center(
            child: Text(percent, style: AppTypography.small.copyWith(color: t.accentLight)),
          ),
        ),
      );
    }
    if (d?.phase == DownloadPhase.done) {
      return SizedBox.square(
        dimension: AppSizes.hitTarget,
        child: Icon(Icons.check_circle, color: t.accent, size: AppSizes.iconL, semanticLabel: l10n.discoverDownloaded),
      );
    }
    final label = item.kind == DiscoverKind.album ? l10n.discoverDownloadAlbum : l10n.discoverDownload;
    return Semantics(
      button: true,
      label: '$label: ${item.title}',
      excludeSemantics: true,
      child: GestureDetector(
        key: ValueKey('download-${item.id}'),
        behavior: HitTestBehavior.opaque,
        onTap: onDownload,
        child: Container(
          width: AppSizes.hitTarget,
          height: AppSizes.hitTarget,
          decoration: BoxDecoration(color: t.accent, shape: BoxShape.circle),
          child: Icon(Icons.file_download_outlined, color: t.bg, size: AppSizes.iconL),
        ),
      ),
    );
  }
}

/// SuggestionTile (component 53): text-only suggestion with a copy button.
class SuggestionTile extends StatelessWidget {
  const SuggestionTile({super.key, required this.item, required this.onCopy});

  final DiscoverItem item;
  final VoidCallback onCopy;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final l10n = context.l10n;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: AppSpacing.s12, vertical: AppSpacing.s10),
      decoration: BoxDecoration(
        color: t.surfaceInset,
        borderRadius: AppRadii.all(AppRadii.r14),
        border: Border.all(color: t.surfaceInsetBorder),
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(suggestionTitle(l10n, item), style: AppTypography.cardTitle.copyWith(color: t.textPrimary)),
                const SizedBox(height: AppSpacing.s2),
                Text(reasonText(l10n, item.reason), style: AppTypography.caption.copyWith(color: t.textSecondary)),
              ],
            ),
          ),
          const SizedBox(width: AppSpacing.s10),
          Semantics(
            button: true,
            label: l10n.discoverCopyTitle,
            excludeSemantics: true,
            child: GestureDetector(
              key: ValueKey('copy-${item.id}'),
              behavior: HitTestBehavior.opaque,
              onTap: onCopy,
              child: Container(
                width: AppSizes.hitTarget,
                height: AppSizes.hitTarget,
                decoration: BoxDecoration(color: t.surface2, borderRadius: AppRadii.all(AppRadii.r10)),
                child: Icon(Icons.copy_outlined, color: t.textSecondary, size: 20),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Explicit consent: says exactly what leaves the device.
class ConsentCard extends StatelessWidget {
  const ConsentCard({super.key, required this.onAllow});

  final VoidCallback onAllow;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final l10n = context.l10n;
    return Container(
      key: const ValueKey('discover-consent'),
      padding: const EdgeInsets.all(AppSpacing.s16),
      decoration: BoxDecoration(color: t.surface1, borderRadius: AppRadii.all(AppRadii.r16)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(Icons.shield_outlined, color: t.accentLight, size: 28),
          const SizedBox(height: AppSpacing.s12),
          Text(l10n.discoverConsentTitle, style: AppTypography.cardTitleL.copyWith(color: t.textPrimary)),
          const SizedBox(height: AppSpacing.s8),
          Text(l10n.discoverConsentBody, style: AppTypography.caption.copyWith(color: t.textSecondary)),
          const SizedBox(height: AppSpacing.s16),
          Semantics(
            button: true,
            child: GestureDetector(
              key: const ValueKey('discover-consent-allow'),
              behavior: HitTestBehavior.opaque,
              onTap: onAllow,
              child: Container(
                constraints: const BoxConstraints(minHeight: 48),
                alignment: Alignment.center,
                padding: const EdgeInsets.symmetric(horizontal: AppSpacing.s16),
                decoration: BoxDecoration(color: t.accent, borderRadius: AppRadii.all(AppRadii.r14)),
                child: Text(l10n.discoverConsentAllow, style: AppTypography.button.copyWith(color: t.bg)),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
