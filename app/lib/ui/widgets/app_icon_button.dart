import 'package:flutter/material.dart';

import '../theme/app_theme.dart';

/// 44×44 (by default) icon button that always carries a TalkBack label.
///
/// The label is attached to the icon so it becomes the button's TalkBack
/// label (no tooltip, to avoid announcing it twice).
class AppIconButton extends StatelessWidget {
  const AppIconButton({
    super.key,
    required this.icon,
    required this.semanticLabel,
    this.onPressed,
    this.iconSize = AppSizes.iconL,
    this.color,
    this.width = AppSizes.hitTarget,
    this.height = AppSizes.hitTarget,
  });

  /// Icon to draw.
  final IconData icon;

  /// Spoken label (from l10n). Required: every icon button must be labelled.
  final String semanticLabel;

  /// Tap callback; `null` disables the button.
  final VoidCallback? onPressed;

  /// Icon glyph size.
  final double iconSize;

  /// Icon colour; defaults to `textPrimary`.
  final Color? color;

  /// Hit-target width.
  final double width;

  /// Hit-target height.
  final double height;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    return IconButton(
      onPressed: onPressed,
      icon: Icon(icon, size: iconSize, semanticLabel: semanticLabel),
      color: color ?? tokens.textPrimary,
      disabledColor: tokens.textTertiary,
      padding: EdgeInsets.zero,
      constraints: BoxConstraints.tightFor(width: width, height: height),
      style: const ButtonStyle(tapTargetSize: MaterialTapTargetSize.shrinkWrap),
    );
  }
}
