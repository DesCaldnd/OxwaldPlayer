import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../integration/ecosystem/account_providers.dart';
import '../../l10n/l10n.dart';
import '../../router/app_routes.dart';
import '../../ui/theme/app_theme.dart';
import '../../ui/widgets/app_icon_button.dart';
import '../../ui/widgets/tab_root_header.dart';
import '../equalizer/eq_screen.dart';
import '../stats/stats_screen.dart';
import '../updates/update_banner.dart';
import 'settings_screen.dart';

/// Temporary «Я» tab root (screen 17 header only): Transfer ⇄ and Settings ⚙ actions. Replaced by the stats screen.
class MeTabPlaceholder extends ConsumerWidget {
  const MeTabPlaceholder({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = context.l10n;
    return Scaffold(
      body: ListView(
        key: const PageStorageKey<String>('tab-me'),
        padding: EdgeInsets.only(bottom: context.contentSystemBottom),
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
          const Padding(
            padding: EdgeInsets.symmetric(horizontal: AppSpacing.gutter),
            child: UpdateBanner(),
          ),
          if (ref.watch(playerAccountProvider) != null)
            ListTile(
              leading: const Icon(Icons.account_circle_outlined),
              title: Text(l.accountTitle),
              onTap: () => GoRouter.of(context).push(AppRoutes.account),
            ),
          ListTile(
            leading: const Icon(Icons.bar_chart),
            title: Text(l.meStats),
            onTap: () => GoRouter.of(context).push(StatsScreen.location),
          ),
          ListTile(
            leading: const Icon(Icons.equalizer),
            title: Text(l.meEqualizer),
            onTap: () => GoRouter.of(context).push(EqualizerScreen.location),
          ),
        ],
      ),
    );
  }
}
