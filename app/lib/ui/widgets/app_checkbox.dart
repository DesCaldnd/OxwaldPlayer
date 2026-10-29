import 'package:flutter/material.dart';

import '../theme/app_theme.dart';

/// Multiselect checkbox: 24×24 r7 (or 22×22 r6 when [small]); checked =
/// accent fill with dark check, unchecked = 1.5px outline.
class AppCheckbox extends StatelessWidget {
  const AppCheckbox({
    super.key,
    required this.value,
    this.onChanged,
    this.small = false,
    this.semanticLabel,
  });

  /// Checked state.
  final bool value;

  /// Called with the new value; `null` makes it display-only.
  final ValueChanged<bool>? onChanged;

  /// 22×22 transfer-screen variant.
  final bool small;

  /// Optional spoken label.
  final String? semanticLabel;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final size = small ? 22.0 : AppSizes.checkbox;
    final box = AnimatedContainer(
      duration: const Duration(milliseconds: 120),
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: value ? t.accent : Colors.transparent,
        borderRadius: AppRadii.all(small ? AppRadii.r6 : AppRadii.r7),
        border: value ? null : Border.all(color: t.outline, width: 1.5),
      ),
      child: value
          ? Icon(
              Icons.check_rounded,
              size: small ? 14 : 16,
              color: t.textOnLight,
            )
          : null,
    );
    return Semantics(
      checked: value,
      label: semanticLabel,
      onTap: onChanged == null ? null : () => onChanged!(!value),
      child: onChanged == null
          ? box
          : GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () => onChanged!(!value),
              child: box,
            ),
    );
  }
}
