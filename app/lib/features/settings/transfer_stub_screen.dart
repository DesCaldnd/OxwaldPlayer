import 'package:flutter/material.dart';

import '../../l10n/l10n.dart';
import '../../ui/theme/app_theme.dart';
import 'settings_widgets.dart';

/// Placeholder for the data transfer screen (20) at `/transfer`.
class TransferStubScreen extends StatelessWidget {
  const TransferStubScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final l = context.l10n;
    return Scaffold(
      backgroundColor: t.bg,
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          PushedHeader(title: l.transferTitle, onBack: () => Navigator.of(context).maybePop()),
          Padding(
            padding: const EdgeInsets.all(AppSpacing.gutter),
            child: Text(l.settingsComingSoon, style: AppTypography.body.copyWith(color: t.textSecondary)),
          ),
        ],
      ),
    );
  }
}
