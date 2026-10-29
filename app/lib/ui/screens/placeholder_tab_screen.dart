import 'package:flutter/material.dart';

import '../../l10n/l10n.dart';
import '../../router/app_routes.dart';
import '../widgets/tab_root_header.dart';

/// Temporary tab root showing only the tab title in the large Unbounded
/// style. Replaced by feature screens.
class PlaceholderTabScreen extends StatelessWidget {
  const PlaceholderTabScreen({super.key, required this.tab});

  final AppTab tab;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: ListView(
        key: PageStorageKey<String>('tab-${tab.name}'),
        padding: EdgeInsets.zero,
        children: [TabRootHeader(title: tab.label(context.l10n))],
      ),
    );
  }
}
