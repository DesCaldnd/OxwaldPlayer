import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:oxwald_infra/oxwald_infra.dart';

import '../../domain/providers.dart';
import '../../l10n/l10n.dart';
import '../../ui/theme/app_theme.dart';
import '../../ui/widgets/app_bottom_sheet.dart';
import '../../ui/widgets/app_icon_button.dart';
import '../../ui/widgets/setting_row.dart';

/// Rebuilds with the live value of [setting]; `set` writes through [AppSettings.set].
class SettingBuilder<T> extends ConsumerStatefulWidget {
  const SettingBuilder({super.key, required this.setting, required this.builder});

  final Setting<T> setting;
  final Widget Function(BuildContext context, T value, ValueChanged<T> set) builder;

  @override
  ConsumerState<SettingBuilder<T>> createState() => _SettingBuilderState<T>();
}

class _SettingBuilderState<T> extends ConsumerState<SettingBuilder<T>> {
  late final AppSettings _settings = ref.read(appSettingsProvider);
  late Stream<T> _stream = _watch(widget.setting);

  Stream<T> _watch(Setting<T> setting) {
    try {
      return _settings.watch(setting);
    } catch (error, stackTrace) {
      return Stream<T>.error(error, stackTrace);
    }
  }

  @override
  void didUpdateWidget(covariant SettingBuilder<T> oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.setting != widget.setting) {
      _stream = _watch(widget.setting);
    }
  }

  void _set(T value) => unawaited(_settings.set(widget.setting, value));

  @override
  Widget build(BuildContext context) => StreamBuilder<T>(
    key: ObjectKey(widget.setting),
    stream: _stream,
    initialData: widget.setting.defaultValue,
    builder: (context, snap) {
      if (snap.hasError) {
        final l10n = context.l10n;
        return Wrap(
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: AppSpacing.s8,
          children: [
            Text(l10n.settingsReadFailed),
            TextButton(
              onPressed: () => setState(() => _stream = _watch(widget.setting)),
              child: Text(l10n.settingsReadRetry),
            ),
          ],
        );
      }
      return widget.builder(context, snap.data ?? widget.setting.defaultValue, _set);
    },
  );
}

/// [SwitchRow] bound to a boolean setting.
class SettingSwitch extends StatelessWidget {
  const SettingSwitch({super.key, required this.setting, required this.title, this.caption, this.onChanged});

  final Setting<bool> setting;
  final String title;
  final String? caption;

  /// Replaces the default write (e.g. to confirm first); receives the setter.
  final void Function(bool value, ValueChanged<bool> set)? onChanged;

  @override
  Widget build(BuildContext context) => SettingBuilder<bool>(
    setting: setting,
    builder: (context, value, set) => SwitchRow(
      title: title,
      caption: caption,
      value: value,
      onChanged: (v) => onChanged == null ? set(v) : onChanged!(v, set),
    ),
  );
}

/// Label + value line over a slider; the value is committed on release.
class SliderRow extends StatefulWidget {
  const SliderRow({
    super.key,
    required this.title,
    required this.value,
    required this.min,
    required this.max,
    required this.divisions,
    required this.format,
    required this.onCommit,
    this.caption,
    this.startLabel,
    this.endLabel,
    this.enabled = true,
  });

  final String title;
  final String? caption;
  final double value;
  final double min;
  final double max;
  final int divisions;
  final String Function(double value) format;
  final ValueChanged<double> onCommit;

  /// End labels under the track («по настроению ↔ по звучанию»); replace the value text.
  final String? startLabel;
  final String? endLabel;
  final bool enabled;

  @override
  State<SliderRow> createState() => _SliderRowState();
}

class _SliderRowState extends State<SliderRow> {
  double? _drag;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final v = (_drag ?? widget.value).clamp(widget.min, widget.max).toDouble();
    final ends = widget.startLabel != null && widget.endLabel != null;
    final endStyle = AppTypography.small.copyWith(color: t.textSecondary);
    return Padding(
      padding: const EdgeInsets.only(top: AppSpacing.s10, bottom: AppSpacing.s4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          ExcludeSemantics(
            child: Row(
              children: [
                Expanded(
                  child: Text(widget.title, style: AppTypography.rowLabel.copyWith(color: t.textPrimary)),
                ),
                if (!ends) ...[
                  const SizedBox(width: AppSpacing.s12),
                  Text(widget.format(v), style: AppTypography.meta.copyWith(color: t.textSecondary)),
                ],
              ],
            ),
          ),
          if (widget.caption != null)
            Padding(
              padding: const EdgeInsets.only(top: AppSpacing.s2),
              child: Text(widget.caption!, style: AppTypography.caption.copyWith(color: t.textSecondary)),
            ),
          MergeSemantics(
            child: Semantics(
              label: widget.title,
              child: SliderTheme(
                data: SliderTheme.of(context).copyWith(
                  trackHeight: 4,
                  activeTrackColor: t.accent,
                  inactiveTrackColor: t.sliderTrack,
                  thumbColor: t.textPrimary,
                  overlayShape: SliderComponentShape.noOverlay,
                  showValueIndicator: ShowValueIndicator.never,
                ),
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: AppSpacing.s10),
                  child: Slider(
                    value: v,
                    min: widget.min,
                    max: widget.max,
                    divisions: widget.divisions,
                    semanticFormatterCallback: widget.format,
                    onChanged: widget.enabled ? (x) => setState(() => _drag = x) : null,
                    onChangeEnd: widget.enabled
                        ? (x) {
                            setState(() => _drag = null);
                            widget.onCommit(x);
                          }
                        : null,
                  ),
                ),
              ),
            ),
          ),
          if (ends)
            ExcludeSemantics(
              child: Row(
                children: [
                  Expanded(child: Text(widget.startLabel!, style: endStyle)),
                  Expanded(
                    child: Text(widget.endLabel!, textAlign: TextAlign.end, style: endStyle),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

/// One option of a [ChoiceRow].
class Choice<T> {
  const Choice(this.value, this.label);

  final T value;
  final String label;
}

/// Row showing the selected option in `accentLight`; opens a sheet with all [options].
class ChoiceRow<T> extends StatelessWidget {
  const ChoiceRow({
    super.key,
    required this.title,
    required this.value,
    required this.options,
    required this.onSelected,
    this.caption,
    this.note,
  });

  final String title;
  final String? caption;
  final T value;
  final List<Choice<T>> options;
  final ValueChanged<T> onSelected;

  /// Footnote in the sheet.
  final String? note;

  String get _label => options.firstWhere((o) => o.value == value, orElse: () => options.first).label;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    child: SettingRow(
      title: title,
      caption: caption,
      value: _label,
      valueAccent: true,
      onTap: () async {
        final picked = await showChoiceSheet<T>(context, title: title, value: value, options: options, note: note);
        if (picked != null && picked != value) onSelected(picked);
      },
    ),
  );
}

/// Bottom sheet with a single-choice list; resolves to the tapped value (`null` when dismissed).
Future<T?> showChoiceSheet<T>(
  BuildContext context, {
  required String title,
  required T value,
  required List<Choice<T>> options,
  String? note,
}) => showAppBottomSheet<T>(
  context: context,
  builder: (context) {
    final t = context.tokens;
    return AppBottomSheet(
      title: title,
      gap: AppSpacing.s14,
      child: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            for (final o in options)
              Semantics(
                selected: o.value == value,
                inMutuallyExclusiveGroup: true,
                button: true,
                child: InkWell(
                  borderRadius: AppRadii.all(AppRadii.r12),
                  onTap: () => Navigator.of(context).pop(o.value),
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(minHeight: AppSizes.settingRow),
                    child: Row(
                      children: [
                        Expanded(
                          child: Text(
                            o.label,
                            style: (o.value == value ? AppTypography.listTitleStrong : AppTypography.body).copyWith(
                              color: o.value == value ? t.accentLight : t.textPrimary,
                            ),
                          ),
                        ),
                        if (o.value == value)
                          ExcludeSemantics(
                            child: Icon(Icons.check, size: AppSizes.iconS, color: t.accentLight),
                          ),
                      ],
                    ),
                  ),
                ),
              ),
            if (note != null)
              Padding(
                padding: const EdgeInsets.only(top: AppSpacing.s8),
                child: Text(note, style: AppTypography.caption.copyWith(color: t.textTertiary)),
              ),
          ],
        ),
      ),
    );
  },
);

/// PushedAppBar: back · title 18/600.
class PushedHeader extends StatelessWidget {
  const PushedHeader({super.key, required this.title, required this.onBack});

  final String title;
  final VoidCallback onBack;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final top = math.max(AppSpacing.pushedHeaderTop, MediaQuery.paddingOf(context).top + AppSpacing.s8);
    return Padding(
      padding: EdgeInsets.fromLTRB(AppSpacing.s8, top, AppSpacing.s8, AppSpacing.s4),
      child: Row(
        children: [
          AppIconButton(
            icon: Icons.chevron_left,
            iconSize: 28,
            semanticLabel: context.l10n.commonBack,
            onPressed: onBack,
          ),
          const SizedBox(width: AppSpacing.s4),
          Expanded(
            child: Semantics(
              header: true,
              child: Text(title, style: AppTypography.appBarTitle.copyWith(color: t.textPrimary)),
            ),
          ),
        ],
      ),
    );
  }
}

/// 4h r2 progress bar (`track` / `accent`); indeterminate when [value] is null.
class InlineProgressBar extends StatelessWidget {
  const InlineProgressBar({super.key, this.value, this.height = 4, this.semanticsLabel});

  final double? value;
  final double height;
  final String? semanticsLabel;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return ClipRRect(
      borderRadius: AppRadii.all(height / 2),
      child: LinearProgressIndicator(
        value: value,
        minHeight: height,
        backgroundColor: t.track,
        color: t.accent,
        semanticsLabel: semanticsLabel,
      ),
    );
  }
}

/// 36h r10 accent button (`#A79BFF` / `#0E0E12` 600).
class AccentButton extends StatelessWidget {
  const AccentButton({super.key, required this.label, required this.onPressed});

  final String label;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return FilledButton(
      onPressed: onPressed,
      style: FilledButton.styleFrom(
        backgroundColor: t.accent,
        foregroundColor: t.textOnLight,
        disabledBackgroundColor: t.surface2,
        disabledForegroundColor: t.textTertiary,
        minimumSize: const Size(0, 36),
        padding: const EdgeInsets.symmetric(horizontal: AppSpacing.s12),
        tapTargetSize: MaterialTapTargetSize.padded,
        shape: RoundedRectangleBorder(borderRadius: AppRadii.all(AppRadii.r10)),
        textStyle: AppTypography.button,
      ),
      child: Text(label, textAlign: TextAlign.center),
    );
  }
}
