import 'package:flutter/material.dart';

import '../../ui/theme/app_theme.dart';

/// Onboarding step (05): `surface1` r16, leading 28 circle (done ✓ or number), title 15/600, caption 12.5,
/// optional [trailing] and nested [children] indented 40.
class StepCard extends StatelessWidget {
  const StepCard({
    super.key,
    required this.number,
    required this.title,
    this.done = false,
    this.caption,
    this.trailing,
    this.children = const [],
  });

  final int number;
  final bool done;
  final String title;
  final String? caption;
  final Widget? trailing;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return DecoratedBox(
      decoration: BoxDecoration(color: t.surface1, borderRadius: AppRadii.all(AppRadii.r16)),
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.s14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              children: [
                ExcludeSemantics(
                  child: Container(
                    width: 28,
                    height: 28,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(shape: BoxShape.circle, color: done ? t.success : t.accentTint),
                    child: done
                        ? Icon(Icons.check, size: AppSizes.iconXS, color: t.textPrimary)
                        : Text(
                            '$number',
                            style: AppTypography.metaStrong.copyWith(fontWeight: FontWeight.w700, color: t.accentLight),
                          ),
                  ),
                ),
                const SizedBox(width: AppSpacing.s12),
                Expanded(
                  child: Semantics(
                    header: true,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(title, style: AppTypography.listTitleStrong.copyWith(color: t.textPrimary)),
                        if (caption != null)
                          Text(caption!, style: AppTypography.caption.copyWith(color: t.textSecondary)),
                      ],
                    ),
                  ),
                ),
                ?trailing,
              ],
            ),
            if (children.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(left: 40, top: AppSpacing.s10),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  mainAxisSize: MainAxisSize.min,
                  children: children,
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// 48 r14 conic logo + Unbounded wordmark.
class OnboardingLogo extends StatelessWidget {
  const OnboardingLogo({super.key, required this.name});

  final String name;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return Semantics(
      header: true,
      label: name,
      excludeSemantics: true,
      child: Row(
        children: [
          Container(
            width: 48,
            height: 48,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              borderRadius: AppRadii.all(AppRadii.r14),
              gradient: SweepGradient(colors: [t.amber, t.like, t.accent, t.teal, t.amber]),
            ),
            child: Container(
              width: 18,
              height: 18,
              decoration: const BoxDecoration(shape: BoxShape.circle, color: Color(0xFF0E0E12)),
            ),
          ),
          const SizedBox(width: AppSpacing.s12),
          Flexible(
            child: Text(name, style: AppTypography.brand.copyWith(color: t.textPrimary)),
          ),
        ],
      ),
    );
  }
}

/// 6h r3 bar with an `accent → amber` gradient fill; indeterminate when [value] is null.
class GradientProgressBar extends StatelessWidget {
  const GradientProgressBar({super.key, required this.value, this.semanticsLabel});

  final double? value;
  final String? semanticsLabel;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final v = value;
    if (v == null) {
      return ClipRRect(
        borderRadius: AppRadii.all(AppRadii.r3),
        child: LinearProgressIndicator(
          minHeight: 6,
          backgroundColor: t.track,
          color: t.accent,
          semanticsLabel: semanticsLabel,
        ),
      );
    }
    return Semantics(
      label: semanticsLabel,
      value: '${(v * 100).round()}%',
      child: Container(
        height: 6,
        decoration: BoxDecoration(color: t.track, borderRadius: AppRadii.all(AppRadii.r3)),
        alignment: AlignmentDirectional.centerStart,
        child: FractionallySizedBox(
          widthFactor: v.clamp(0, 1).toDouble(),
          child: DecoratedBox(
            decoration: BoxDecoration(
              borderRadius: AppRadii.all(AppRadii.r3),
              gradient: LinearGradient(colors: [t.accent, t.amber]),
            ),
          ),
        ),
      ),
    );
  }
}
