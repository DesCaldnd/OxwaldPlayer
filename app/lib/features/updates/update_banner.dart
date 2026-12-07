import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../l10n/l10n.dart';
import 'update_checker.dart';
import 'update_providers.dart';

/// «Доступна версия 1.3 — скачать»; hidden when there is no update. Tapping opens the APK URL.
/// Strings default to the l10n ones; hosts may override them.
class UpdateBanner extends ConsumerStatefulWidget {
  const UpdateBanner({super.key, this.titleBuilder, this.actionLabel});

  final String Function(String version)? titleBuilder;
  final String? actionLabel;

  @override
  ConsumerState<UpdateBanner> createState() => _UpdateBannerState();
}

class _UpdateBannerState extends ConsumerState<UpdateBanner> {
  bool _dismissed = false;

  @override
  Widget build(BuildContext context) {
    final info = ref.watch(availableUpdateProvider).value;
    if (info == null || _dismissed) return const SizedBox.shrink();
    return UpdateBannerView(
      info: info,
      title: (widget.titleBuilder ?? context.l10n.updateAvailableTitle)(info.version),
      actionLabel: widget.actionLabel ?? context.l10n.updateDownload,
      onDownload: () => ref.read(installUpdateProvider)(info.apkUrl),
      onDismiss: () => setState(() => _dismissed = true),
    );
  }
}

class UpdateBannerView extends StatelessWidget {
  const UpdateBannerView({
    super.key,
    required this.info,
    required this.title,
    required this.actionLabel,
    required this.onDownload,
    required this.onDismiss,
  });

  final UpdateInfo info;
  final String title;
  final String actionLabel;
  final VoidCallback onDownload;
  final VoidCallback onDismiss;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Material(
      color: cs.secondaryContainer,
      borderRadius: BorderRadius.circular(16),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        child: Row(
          children: [
            Icon(Icons.system_update_alt, color: cs.onSecondaryContainer),
            const SizedBox(width: 12),
            Expanded(
              child: Text(title, style: TextStyle(color: cs.onSecondaryContainer)),
            ),
            TextButton(onPressed: onDownload, child: Text(actionLabel)),
            IconButton(icon: const Icon(Icons.close), onPressed: onDismiss),
          ],
        ),
      ),
    );
  }
}
