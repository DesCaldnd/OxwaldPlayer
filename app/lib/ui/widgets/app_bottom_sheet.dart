import 'package:flutter/material.dart';

import '../theme/app_theme.dart';

/// Bottom-sheet scaffold: `sheet` background, 24px top radius, centred
/// 40×4 grabber, padding `10 20 28 20`, optional [title] (sheetTitle).
class AppBottomSheet extends StatelessWidget {
  const AppBottomSheet({
    super.key,
    required this.child,
    this.title,
    this.titleCentered = false,
    this.gap = AppSpacing.s16,
    this.padding = const EdgeInsets.fromLTRB(
      AppSpacing.gutter,
      AppSpacing.s10,
      AppSpacing.gutter,
      AppSpacing.s28,
    ),
  });

  final Widget child;
  final String? title;

  /// Centre the title (speed sheet style).
  final bool titleCentered;

  /// Gap between grabber/title and content.
  final double gap;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return Material(
      color: t.sheet,
      shape: const RoundedRectangleBorder(borderRadius: AppRadii.sheet),
      clipBehavior: Clip.antiAlias,
      child: SafeArea(
        top: false,
        child: Padding(
          padding: padding,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Center(child: SheetGrabber()),
              SizedBox(height: gap),
              if (title != null) ...[
                Semantics(
                  header: true,
                  child: Text(
                    title!,
                    textAlign: titleCentered
                        ? TextAlign.center
                        : TextAlign.start,
                    style: AppTypography.sheetTitle.copyWith(
                      color: t.textPrimary,
                    ),
                  ),
                ),
                SizedBox(height: gap),
              ],
              Flexible(child: child),
            ],
          ),
        ),
      ),
    );
  }
}

/// 40×4 r2 drag handle.
class SheetGrabber extends StatelessWidget {
  const SheetGrabber({super.key});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: AppSizes.grabberWidth,
      height: AppSizes.grabberHeight,
      decoration: BoxDecoration(
        color: context.tokens.grabber,
        borderRadius: AppRadii.all(AppRadii.r2),
      ),
    );
  }
}

/// Shows a modal sheet with the design scrim; [builder] usually returns an
/// [AppBottomSheet].
Future<T?> showAppBottomSheet<T>({
  required BuildContext context,
  required WidgetBuilder builder,
  bool isScrollControlled = true,
}) {
  return showModalBottomSheet<T>(
    context: context,
    builder: builder,
    isScrollControlled: isScrollControlled,
    useSafeArea: true,
    backgroundColor: Colors.transparent,
    elevation: 0,
    barrierColor: context.tokens.scrim,
  );
}
