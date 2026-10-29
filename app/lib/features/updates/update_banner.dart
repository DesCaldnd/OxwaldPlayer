import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'update_checker.dart';
import 'update_providers.dart';

/// «Доступна версия 1.3 — скачать»; hidden when there is no update. Tapping opens the APK URL.
/// Strings are passed in by the host (l10n lives in the integration layer); defaults are Russian.
class UpdateBanner extends ConsumerStatefulWidget {
  const UpdateBanner({super.key, this.titleBuilder, this.actionLabel = 'Скачать'});

  final String Function(String version)? titleBuilder;
  final String actionLabel;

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
      title: (widget.titleBuilder ?? defaultTitle)(info.version),
      actionLabel: widget.actionLabel,
      onDownload: () => ref.read(urlOpenerProvider)(info.apkUrl),
      onDismiss: () => setState(() => _dismissed = true),
    );
  }

  static String defaultTitle(String v) => 'Доступна версия $v — скачать';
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
