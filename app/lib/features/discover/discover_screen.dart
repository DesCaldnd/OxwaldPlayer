import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../domain/discover.dart';
import '../../l10n/l10n.dart';
import '../../ui/theme/app_theme.dart';
import '../../ui/widgets/widgets.dart';
import 'discover_controller.dart';
import 'discover_format.dart';
import 'discover_widgets.dart';

/// «Обзор» tab (§11.1, screen 19): consent gate, then three blocks — free downloads (tracks / albums), missing albums
/// and similar artists — built from the library, the network and the 7-day cache.
class DiscoverScreen extends ConsumerWidget {
  const DiscoverScreen({super.key});

  Future<void> _copy(BuildContext context, DiscoverItem item) async {
    final l10n = context.l10n;
    final messenger = ScaffoldMessenger.maybeOf(context);
    await Clipboard.setData(ClipboardData(text: copyText(l10n, item)));
    messenger?.showSnackBar(SnackBar(content: Text(l10n.discoverCopied), duration: const Duration(seconds: 2)));
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final t = context.tokens;
    final state = ref.watch(discoverControllerProvider);
    final ctl = ref.read(discoverControllerProvider.notifier);
    final feed = state.feed;
    final consented = state.consent == true;

    Widget gap(double h) => SizedBox(height: h);
    Widget body;
    if (state.consent == null) {
      body = const _Centered(child: CircularProgressIndicator());
    } else if (!consented) {
      body = ConsentCard(onAllow: ctl.grantConsent);
    } else if (feed == null) {
      body = state.failed
          ? _Message(text: l10n.discoverError, action: l10n.discoverRetry, onAction: ctl.load)
          : _Centered(
              child: Column(
                children: [
                  const CircularProgressIndicator(),
                  gap(AppSpacing.s12),
                  Text(l10n.discoverLoading, style: AppTypography.meta.copyWith(color: t.textSecondary)),
                ],
              ),
            );
    } else {
      body = Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (feed.offline)
            Padding(
              padding: const EdgeInsets.only(top: AppSpacing.s8),
              child: Row(
                children: [
                  Icon(Icons.cloud_off_outlined, size: 16, color: t.textTertiary),
                  const SizedBox(width: AppSpacing.s6),
                  Expanded(
                    child: Text(
                      l10n.discoverOffline,
                      key: const ValueKey('discover-offline'),
                      style: AppTypography.small.copyWith(color: t.textTertiary),
                    ),
                  ),
                ],
              ),
            ),
          if (feed.isEmpty) _Message(text: l10n.discoverEmpty),
          if (feed.tracks.isNotEmpty) ...[
            SectionHeader(title: l10n.discoverLegalSection, padding: const EdgeInsets.fromLTRB(0, 14, 0, 8)),
            for (final item in feed.tracks) ...[
              DiscoverCard(item: item, download: state.downloads[item.id], onDownload: () => ctl.download(item)),
              gap(AppSpacing.s10),
            ],
          ],
          if (feed.albums.isNotEmpty) ...[
            SectionHeader(title: l10n.discoverFindYourself, padding: const EdgeInsets.fromLTRB(0, 14, 0, 8)),
            for (final item in feed.albums) ...[
              SuggestionTile(item: item, onCopy: () => _copy(context, item)),
              gap(AppSpacing.s10),
            ],
          ],
          if (feed.artists.isNotEmpty) ...[
            SectionHeader(title: l10n.discoverArtistsSection, padding: const EdgeInsets.fromLTRB(0, 14, 0, 8)),
            for (final item in feed.artists) ...[
              SuggestionTile(item: item, onCopy: () => _copy(context, item)),
              gap(AppSpacing.s10),
            ],
          ],
        ],
      );
    }

    return Scaffold(
      body: ListView(
        key: const PageStorageKey<String>('tab-discover'),
        padding: EdgeInsets.only(bottom: context.contentSystemBottom),
        children: [
          TabRootHeader(
            title: l10n.discoverTitle,
            subtitle: l10n.discoverSubtitle,
            actions: [
              if (consented)
                AppIconButton(
                  icon: Icons.refresh,
                  semanticLabel: l10n.discoverRefresh,
                  onPressed: state.loading ? null : () => ctl.load(refresh: true),
                ),
            ],
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: AppSpacing.gutter),
            child: body,
          ),
          if (consented)
            Padding(
              padding: const EdgeInsets.fromLTRB(AppSpacing.gutter, AppSpacing.s12, AppSpacing.gutter, AppSpacing.s24),
              child: Align(
                alignment: Alignment.centerLeft,
                child: TextButton(
                  key: const ValueKey('discover-revoke'),
                  onPressed: ctl.revokeConsent,
                  child: Text(l10n.discoverConsentRevoke, style: AppTypography.meta.copyWith(color: t.textTertiary)),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _Centered extends StatelessWidget {
  const _Centered({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: AppSpacing.s32),
    child: Center(child: child),
  );
}

class _Message extends StatelessWidget {
  const _Message({required this.text, this.action, this.onAction});

  final String text;
  final String? action;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: AppSpacing.s24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(text, style: AppTypography.body.copyWith(color: t.textSecondary)),
          if (action != null) TextButton(onPressed: onAction, child: Text(action!)),
        ],
      ),
    );
  }
}
