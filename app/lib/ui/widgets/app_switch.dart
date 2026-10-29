import 'package:flutter/material.dart';

import '../theme/app_theme.dart';

/// Design switch: 44×26 track, 20px thumb inset 3. On = [activeColor]
/// (default `accent`, timer uses `teal`) with thumb in [thumbOnColor] (the
/// colour of the surface it sits on); off = `grabber` track, `textTertiary`
/// thumb.
class AppSwitch extends StatelessWidget {
  const AppSwitch({
    super.key,
    required this.value,
    this.onChanged,
    this.activeColor,
    this.thumbOnColor,
    this.semanticLabel,
  });

  final bool value;
  final ValueChanged<bool>? onChanged;
  final Color? activeColor;
  final Color? thumbOnColor;
  final String? semanticLabel;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    const duration = Duration(milliseconds: 150);
    return Semantics(
      toggled: value,
      enabled: onChanged != null,
      label: semanticLabel,
      onTap: onChanged == null ? null : () => onChanged!(!value),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onChanged == null ? null : () => onChanged!(!value),
        child: SizedBox(
          width: AppSizes.hitTarget,
          height: AppSizes.hitTarget,
          child: Center(
            child: AnimatedContainer(
              duration: duration,
              width: AppSizes.switchWidth,
              height: AppSizes.switchHeight,
              padding: const EdgeInsets.all(3),
              decoration: BoxDecoration(
                color: value ? (activeColor ?? t.accent) : t.grabber,
                borderRadius: AppRadii.all(AppSizes.switchHeight / 2),
              ),
              child: AnimatedAlign(
                duration: duration,
                alignment: value ? Alignment.centerRight : Alignment.centerLeft,
                child: Container(
                  width: AppSizes.switchThumb,
                  height: AppSizes.switchThumb,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: value ? (thumbOnColor ?? t.bg) : t.textTertiary,
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
