import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../l10n/l10n.dart';
import '../../router/app_routes.dart';
import '../../ui/widgets/app_icon_button.dart';
import '../../ui/widgets/tab_root_header.dart';
import 'settings_screen.dart';

/// Temporary «Я» tab root (screen 17 header only): Transfer ⇄ and Settings ⚙ actions. Replaced by the stats screen.
class MeTabPlaceholder extends StatelessWidget {
  const MeTabPlaceholder({super.key});

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    return Scaffold(
      body: ListView(
        key: const PageStorageKey<String>('tab-me'),
        padding: EdgeInsets.zero,
        children: [
          TabRootHeader(
            title: AppTab.me.label(l),
            actions: [
              AppIconButton(
                icon: Icons.swap_horiz,
                semanticLabel: l.statsTransfer,
                onPressed: () => GoRouter.of(context).push(SettingsScreen.transferLocation),
              ),
              AppIconButton(
                icon: Icons.settings_outlined,
                semanticLabel: l.statsSettings,
                onPressed: () => GoRouter.of(context).push(SettingsScreen.location),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
