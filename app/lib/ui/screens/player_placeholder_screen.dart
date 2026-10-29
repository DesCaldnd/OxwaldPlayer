import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../l10n/l10n.dart';
import '../../state/now_playing.dart';
import '../theme/app_theme.dart';
import '../widgets/app_icon_button.dart';

/// Temporary full player at `/player`.
class PlayerPlaceholderScreen extends ConsumerWidget {
  const PlayerPlaceholderScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = context.tokens;
    final l10n = context.l10n;
    final nowPlaying = ref.watch(nowPlayingProvider);
    return Scaffold(
      backgroundColor: t.bgPlayer,
      body: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: AppSpacing.s8),
              child: Align(
                alignment: AlignmentDirectional.centerStart,
                child: AppIconButton(
                  icon: Icons.keyboard_arrow_down_rounded,
                  semanticLabel: l10n.playerCollapse,
                  onPressed: () => context.pop(),
                ),
              ),
            ),
            Expanded(
              child: Center(
                child: Padding(
                  padding: const EdgeInsets.all(AppSpacing.gutter),
                  child: Text(
                    nowPlaying?.title ?? l10n.miniPlayerNothing,
                    textAlign: TextAlign.center,
                    style: AppTypography.playerTitle.copyWith(
                      color: t.textPrimary,
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
