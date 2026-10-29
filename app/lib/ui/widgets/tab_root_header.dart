import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../theme/app_theme.dart';

/// Tab-root header: large Unbounded title + trailing 44×44 actions and an
/// optional subtitle. Top padding 52 (status bar included).
class TabRootHeader extends StatelessWidget {
  const TabRootHeader({
    super.key,
    required this.title,
    this.actions = const [],
    this.subtitle,
  });

  final String title;

  /// Usually `AppIconButton`s.
  final List<Widget> actions;
  final String? subtitle;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final top = math.max(
      AppSpacing.tabHeaderTop,
      MediaQuery.paddingOf(context).top + AppSpacing.s12,
    );
    return Padding(
      padding: EdgeInsets.fromLTRB(
        AppSpacing.gutter,
        top,
        AppSpacing.gutter,
        0,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              Expanded(
                child: Semantics(
                  header: true,
                  child: Text(
                    title,
                    style: AppTypography.tabTitle.copyWith(
                      color: t.textPrimary,
                    ),
                  ),
                ),
              ),
              for (var i = 0; i < actions.length; i++) ...[
                if (i > 0) const SizedBox(width: AppSpacing.s4),
                actions[i],
              ],
            ],
          ),
          if (subtitle != null) ...[
            const SizedBox(height: AppSpacing.s6),
            Text(
              subtitle!,
              style: AppTypography.meta.copyWith(color: t.textSecondary),
            ),
          ],
        ],
      ),
    );
  }
}
