import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../domain/tag_editor.dart';
import '../../l10n/l10n.dart';
import '../../ui/theme/app_theme.dart';
import '../../ui/widgets/widgets.dart';
import 'logic/tag_form.dart';

/// Pushed app bar with a two-line title (title + «Изменено полей: N»).
class TagEditorAppBar extends StatelessWidget {
  const TagEditorAppBar({super.key, required this.title, this.subtitle, required this.backLabel, this.onBack});

  final String title;
  final String? subtitle;
  final String backLabel;
  final VoidCallback? onBack;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final top = MediaQuery.paddingOf(context).top + AppSpacing.s4;
    return Padding(
      padding: EdgeInsets.fromLTRB(
        AppSpacing.s8,
        top < AppSpacing.pushedHeaderTop ? AppSpacing.pushedHeaderTop : top,
        AppSpacing.s8,
        AppSpacing.s8,
      ),
      child: Row(
        children: [
          AppIconButton(
            icon: Icons.arrow_back_ios_new_rounded,
            iconSize: AppSizes.iconXS,
            semanticLabel: backLabel,
            onPressed: onBack ?? () => Navigator.of(context).maybePop(),
          ),
          const SizedBox(width: AppSpacing.s4),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Semantics(
                  header: true,
                  child: Text(title, style: AppTypography.appBarTitle.copyWith(color: t.textPrimary)),
                ),
                if (subtitle != null) Text(subtitle!, style: AppTypography.small.copyWith(color: t.textSecondary)),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Labelled text field; accent border when [changed], «‹разные›» hint for mixed values.
class TagTextField extends StatelessWidget {
  const TagTextField({
    super.key,
    required this.fieldKey,
    required this.label,
    required this.controller,
    required this.state,
    required this.mixedHint,
    required this.onChanged,
    this.errorText,
  });

  final TagKey fieldKey;
  final String label;
  final TextEditingController controller;
  final FieldState state;
  final String mixedHint;
  final ValueChanged<String> onChanged;
  final String? errorText;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final changed = state.edited && !state.invalid;
    OutlineInputBorder border(Color c, double w) => OutlineInputBorder(
      borderRadius: AppRadii.all(AppRadii.r10),
      borderSide: BorderSide(color: c, width: w),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: AppTypography.small.copyWith(color: t.textSecondary)),
        const SizedBox(height: AppSpacing.s4),
        Semantics(
          label: label,
          child: TextField(
            key: ValueKey('tag-field-${fieldKey.name}'),
            controller: controller,
            onChanged: onChanged,
            keyboardType: fieldKey.numeric ? TextInputType.number : TextInputType.text,
            inputFormatters: fieldKey.numeric ? [FilteringTextInputFormatter.digitsOnly] : null,
            style: AppTypography.body.copyWith(color: t.textPrimary),
            cursorColor: t.accent,
            decoration: InputDecoration(
              isDense: true,
              filled: true,
              fillColor: t.surface1,
              hintText: state.showMixedHint ? mixedHint : null,
              hintStyle: AppTypography.body.copyWith(color: t.textTertiary),
              errorText: errorText,
              contentPadding: const EdgeInsets.symmetric(horizontal: AppSpacing.s14, vertical: AppSpacing.s12),
              enabledBorder: changed ? border(t.accent, 1.5) : border(t.surfaceInsetBorder, 1),
              focusedBorder: border(t.accent, 1.5),
              errorBorder: border(t.accent, 1.5),
              focusedErrorBorder: border(t.accent, 1.5),
            ),
          ),
        ),
      ],
    );
  }
}

/// Cover preview (96, accent ring when changed) with the three cover actions.
class TagCoverArea extends StatelessWidget {
  const TagCoverArea({
    super.key,
    required this.cover,
    required this.initial,
    required this.seed,
    required this.onGallery,
    required this.onCopy,
    required this.onRemove,
  });

  final CoverOp cover;
  final ImageProvider? initial;
  final String seed;
  final VoidCallback onGallery;
  final VoidCallback onCopy;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final l10n = context.l10n;
    final changed = cover is! CoverOpKeep;
    final image = switch (cover) {
      CoverOpSet(:final bytes) => MemoryImage(bytes),
      CoverOpRemove() => null,
      CoverOpKeep() => initial,
    };
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Semantics(
          label: l10n.tagEditorCoverLabel,
          image: true,
          child: Container(
            key: const ValueKey('tag-cover'),
            width: 96,
            height: 96,
            padding: const EdgeInsets.all(2),
            decoration: BoxDecoration(
              borderRadius: AppRadii.all(AppRadii.r16),
              border: changed ? Border.all(color: t.accent, width: 2) : null,
            ),
            child: cover is CoverOpRemove
                ? DecoratedBox(
                    decoration: BoxDecoration(color: t.surface1, borderRadius: AppRadii.all(AppRadii.r14)),
                    child: Icon(Icons.hide_image_outlined, color: t.textTertiary),
                  )
                : CoverArt(size: 88, radius: AppRadii.r14, seed: seed, image: image),
          ),
        ),
        const SizedBox(width: AppSpacing.s12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _CoverButton(key: const ValueKey('cover-gallery'), label: l10n.tagEditorFromGallery, onTap: onGallery),
              const SizedBox(height: AppSpacing.s6),
              _CoverButton(key: const ValueKey('cover-copy'), label: l10n.tagEditorCopyFromTrack, onTap: onCopy),
              const SizedBox(height: AppSpacing.s6),
              _CoverButton(
                key: const ValueKey('cover-remove'),
                label: l10n.tagEditorRemoveCover,
                onTap: onRemove,
                color: AppColors.danger,
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _CoverButton extends StatelessWidget {
  const _CoverButton({super.key, required this.label, required this.onTap, this.color});

  final String label;
  final VoidCallback onTap;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return Material(
      color: t.surface1,
      borderRadius: AppRadii.all(AppRadii.r10),
      child: InkWell(
        borderRadius: AppRadii.all(AppRadii.r10),
        onTap: onTap,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 36),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: AppSpacing.s12, vertical: AppSpacing.s8),
            child: Align(
              alignment: Alignment.centerLeft,
              child: Text(label, style: AppTypography.button.copyWith(color: color ?? t.textPrimary)),
            ),
          ),
        ),
      ),
    );
  }
}

/// Helper pill (32h) under the form.
class TagPill extends StatelessWidget {
  const TagPill({super.key, required this.label, required this.onTap});

  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return Material(
      color: t.surface1,
      borderRadius: AppRadii.pill,
      child: InkWell(
        borderRadius: AppRadii.pill,
        onTap: onTap,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 32),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: AppSpacing.s14, vertical: AppSpacing.s6),
            child: Text(
              label,
              style: AppTypography.chip.copyWith(color: t.textPrimary),
              textAlign: TextAlign.center,
            ),
          ),
        ),
      ),
    );
  }
}

/// «Track: ~~old~~ → new» line.
class DiffLineText extends StatelessWidget {
  const DiffLineText({super.key, required this.prefix, required this.line});

  final String prefix;
  final DiffLine? line;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final base = AppTypography.caption.copyWith(color: t.textPrimary);
    final l = line;
    return Text.rich(
      TextSpan(
        style: base,
        children: [
          TextSpan(text: '$prefix: '),
          if (l != null) ...[
            TextSpan(
              text: l.oldText.isEmpty ? '∅' : l.oldText,
              style: base.copyWith(color: t.textTertiary, decoration: TextDecoration.lineThrough),
            ),
            const TextSpan(text: ' → '),
            TextSpan(
              text: l.newText.isEmpty ? '∅' : l.newText,
              style: base.copyWith(color: t.accentLight),
            ),
          ],
        ],
      ),
    );
  }
}

/// Card with a heading on `surfaceInset` (DiffPreviewCard).
class TagCard extends StatelessWidget {
  const TagCard({super.key, required this.heading, required this.children, this.onTap});

  final String heading;
  final List<Widget> children;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return Material(
      color: t.surfaceInset,
      borderRadius: AppRadii.all(AppRadii.r12),
      child: InkWell(
        borderRadius: AppRadii.all(AppRadii.r12),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(AppSpacing.s14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                heading,
                style: AppTypography.caption.copyWith(color: t.textSecondary, fontWeight: FontWeight.w600),
              ),
              const SizedBox(height: AppSpacing.s6),
              ...children,
            ],
          ),
        ),
      ),
    );
  }
}

/// Bottom bar: secondary button (flex 1) + primary button (flex 2).
class TagBottomBar extends StatelessWidget {
  const TagBottomBar({
    super.key,
    required this.secondaryLabel,
    required this.onSecondary,
    required this.primaryLabel,
    required this.onPrimary,
  });

  final String secondaryLabel;
  final VoidCallback onSecondary;
  final String primaryLabel;
  final VoidCallback? onPrimary;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    Widget button(Key key, String label, VoidCallback? onTap, Color bg, Color fg) => ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 48),
      child: Material(
        color: onTap == null ? bg.withValues(alpha: 0.4) : bg,
        borderRadius: AppRadii.all(AppRadii.r14),
        child: InkWell(
          key: key,
          borderRadius: AppRadii.all(AppRadii.r14),
          onTap: onTap,
          child: Center(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: AppSpacing.s8, vertical: AppSpacing.s8),
              child: Text(
                label,
                textAlign: TextAlign.center,
                style: AppTypography.sectionTitle.copyWith(color: fg),
              ),
            ),
          ),
        ),
      ),
    );
    return Padding(
      padding: EdgeInsets.fromLTRB(
        AppSpacing.gutter,
        AppSpacing.s10,
        AppSpacing.gutter,
        MediaQuery.paddingOf(context).bottom + AppSpacing.s16,
      ),
      child: IntrinsicHeight(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(
              child: button(const ValueKey('bar-secondary'), secondaryLabel, onSecondary, t.surface1, t.textPrimary),
            ),
            const SizedBox(width: AppSpacing.s8),
            Expanded(
              flex: 2,
              child: button(const ValueKey('bar-primary'), primaryLabel, onPrimary, t.accent, t.textOnLight),
            ),
          ],
        ),
      ),
    );
  }
}
