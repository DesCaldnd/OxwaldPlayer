// Camera widget: needs a device, not covered by host tests.
import 'package:flutter/material.dart';
import 'package:mobile_scanner/mobile_scanner.dart';

import '../../l10n/l10n.dart';
import '../../ui/theme/app_theme.dart';

/// Camera preview that reports the first QR code text it sees (repeats are filtered by the controller).
class QrScannerView extends StatelessWidget {
  const QrScannerView({super.key, required this.onCode});

  final ValueChanged<String> onCode;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return MobileScanner(
      onDetect: (capture) {
        for (final b in capture.barcodes) {
          final v = b.rawValue;
          if (v != null && v.isNotEmpty) return onCode(v);
        }
      },
      errorBuilder: (context, error) => Center(
        child: Padding(
          padding: const EdgeInsets.all(AppSpacing.s20),
          child: Text(
            context.l10n.transferCameraDenied,
            textAlign: TextAlign.center,
            style: AppTypography.meta.copyWith(color: t.textSecondary),
          ),
        ),
      ),
    );
  }
}
