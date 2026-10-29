import 'package:flutter/material.dart';
import 'package:qr_flutter/qr_flutter.dart';

import '../../ui/theme/app_theme.dart';
import '../../ui/widgets/widgets.dart' show AppCheckbox;
import '../settings/settings_widgets.dart' show InlineProgressBar;

/// Rounded surface card of screen 20.
class TransferCard extends StatelessWidget {
  const TransferCard({super.key, required this.child, this.padding = const EdgeInsets.all(AppSpacing.s16)});

  final Widget child;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return Container(
      width: double.infinity,
      padding: padding,
      decoration: BoxDecoration(color: t.surface1, borderRadius: AppRadii.all(AppRadii.r16)),
      child: child,
    );
  }
}

/// «Отправить / Получить»: container r12 padding 4, 40h cells r9.
class TransferSegmented extends StatelessWidget {
  const TransferSegmented({super.key, required this.labels, required this.selected, required this.onSelected});

  final List<String> labels;
  final int selected;
  final ValueChanged<int> onSelected;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(color: t.surface1, borderRadius: AppRadii.all(AppRadii.r12)),
      child: Row(
        children: [
          for (var i = 0; i < labels.length; i++)
            Expanded(
              child: Semantics(
                button: true,
                selected: i == selected,
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () => onSelected(i),
                  child: Container(
                    height: 40,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: i == selected ? t.textPrimary : Colors.transparent,
                      borderRadius: AppRadii.all(AppRadii.r9),
                    ),
                    child: Text(
                      labels[i],
                      style: AppTypography.chip.copyWith(
                        fontWeight: i == selected ? FontWeight.w600 : FontWeight.w500,
                        color: i == selected ? t.textOnLight : t.textPrimary,
                      ),
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// 44h r12 button; [primary] = accent fill.
class TransferButton extends StatelessWidget {
  const TransferButton({super.key, required this.label, required this.onPressed, this.icon, this.primary = false});

  final String label;
  final VoidCallback? onPressed;
  final IconData? icon;
  final bool primary;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final fg = primary ? t.textOnLight : t.textPrimary;
    return Semantics(
      button: true,
      enabled: onPressed != null,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onPressed,
        child: Opacity(
          opacity: onPressed == null ? 0.5 : 1,
          child: Container(
            width: double.infinity,
            constraints: const BoxConstraints(minHeight: 48),
            padding: const EdgeInsets.symmetric(horizontal: AppSpacing.s16, vertical: AppSpacing.s10),
            decoration: BoxDecoration(color: primary ? t.accent : t.surface1, borderRadius: AppRadii.all(AppRadii.r12)),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                if (icon != null) ...[Icon(icon, size: 20, color: fg), const SizedBox(width: AppSpacing.s8)],
                Flexible(
                  child: Text(
                    label,
                    textAlign: TextAlign.center,
                    style: AppTypography.button.copyWith(color: fg),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// One «Что перенести» row: checkbox, label (flex), trailing note.
class TransferOptionRow extends StatelessWidget {
  const TransferOptionRow({
    super.key,
    required this.label,
    this.note,
    required this.checked,
    this.onChanged,
    this.indent = 0,
  });

  final String label;
  final String? note;
  final bool checked;
  final ValueChanged<bool>? onChanged;
  final double indent;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return Padding(
      padding: EdgeInsets.fromLTRB(indent, AppSpacing.s6, 0, AppSpacing.s6),
      child: Row(
        children: [
          AppCheckbox(small: true, value: checked, onChanged: onChanged, semanticLabel: label),
          const SizedBox(width: AppSpacing.s12),
          Expanded(
            flex: 3,
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: onChanged == null ? null : () => onChanged!(!checked),
              child: Text(label, style: AppTypography.rowLabel.copyWith(color: t.textPrimary)),
            ),
          ),
          if (note != null) ...[
            const SizedBox(width: AppSpacing.s8),
            Flexible(
              flex: 2,
              child: Text(
                note!,
                textAlign: TextAlign.end,
                style: AppTypography.meta.copyWith(color: t.textSecondary),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// QR card: code on the left, title and explanation on the right.
class QrCard extends StatelessWidget {
  const QrCard({super.key, required this.payload, required this.title, required this.body, this.size = 148});

  final String payload;
  final String title;
  final String body;
  final double size;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return TransferCard(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            padding: const EdgeInsets.all(AppSpacing.s10),
            decoration: BoxDecoration(color: t.textPrimary, borderRadius: AppRadii.all(AppRadii.r10)),
            child: Semantics(
              label: title,
              child: QrImageView(
                data: payload,
                size: size,
                padding: EdgeInsets.zero,
                backgroundColor: t.textPrimary,
                eyeStyle: QrEyeStyle(eyeShape: QrEyeShape.square, color: t.textOnLight),
                dataModuleStyle: QrDataModuleStyle(dataModuleShape: QrDataModuleShape.square, color: t.textOnLight),
              ),
            ),
          ),
          const SizedBox(width: AppSpacing.s16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: AppTypography.cardTitleL.copyWith(color: t.textPrimary)),
                const SizedBox(height: AppSpacing.s8),
                Text(body, style: AppTypography.caption.copyWith(color: t.textSecondary)),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Progress card: title, bar and a detail line.
class ProgressCard extends StatelessWidget {
  const ProgressCard({super.key, required this.title, this.value, this.detail});

  final String title;
  final double? value;
  final String? detail;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return TransferCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title, style: AppTypography.cardTitle.copyWith(color: t.textPrimary)),
          const SizedBox(height: AppSpacing.s12),
          InlineProgressBar(value: value, semanticsLabel: title),
          if (detail != null) ...[
            const SizedBox(height: AppSpacing.s8),
            Text(detail!, style: AppTypography.small.copyWith(color: t.textSecondary)),
          ],
        ],
      ),
    );
  }
}
