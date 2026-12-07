import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:oxwald_core/oxwald_core.dart';

import '../../l10n/l10n.dart';
import '../../ui/theme/app_theme.dart';
import '../../ui/widgets/widgets.dart';
import 'eq_providers.dart';
import 'eq_widgets.dart';
import 'logic/eq_controller.dart';
import 'logic/eq_format.dart';
import 'logic/eq_model.dart';

/// Equalizer (screen 12, §5.4): master switch, output profile, presets, 10 bands, preamp.
class EqualizerScreen extends ConsumerWidget {
  const EqualizerScreen({super.key});

  static const String location = '/equalizer';

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = context.tokens;
    final view = ref.watch(equalizerViewProvider).value ?? ref.read(equalizerControllerProvider).view;
    final c = ref.read(equalizerControllerProvider);
    return Scaffold(
      backgroundColor: t.bg,
      body: SingleChildScrollView(
        key: const PageStorageKey<String>('equalizer'),
        padding: EdgeInsets.only(bottom: context.contentBottomOf(AppSpacing.s28)),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _Header(view: view, controller: c),
            if (!view.available) _Note(context.l10n.eqUnavailable),
            _ProfileCard(view: view),
            _Presets(view: view, controller: c),
            _Graph(view: view, controller: c),
            _Preamp(view: view, controller: c),
            _Actions(view: view, controller: c),
          ],
        ),
      ),
    );
  }
}

String _kindLabel(AppLocalizations l10n, AudioOutput kind) => switch (kind) {
  AudioOutput.headphones => l10n.eqProfileHeadphones,
  AudioOutput.car => l10n.eqProfileCar,
  AudioOutput.speaker => l10n.eqProfileSpeaker,
  AudioOutput.bluetoothSpeaker => l10n.eqProfileBluetoothSpeaker,
  AudioOutput.unknown => l10n.eqProfileUnknown,
};

class _Header extends StatelessWidget {
  const _Header({required this.view, required this.controller});

  final EqView view;
  final EqualizerController controller;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final l10n = context.l10n;
    final top = MediaQuery.paddingOf(context).top + AppSpacing.s4;
    return Padding(
      padding: EdgeInsets.fromLTRB(
        AppSpacing.s8,
        top < AppSpacing.pushedHeaderTop ? AppSpacing.pushedHeaderTop : top,
        AppSpacing.s20,
        0,
      ),
      child: Row(
        children: [
          AppIconButton(
            icon: Icons.arrow_back_ios_new_rounded,
            iconSize: AppSizes.iconXS,
            semanticLabel: l10n.commonBack,
            onPressed: () => Navigator.of(context).maybePop(),
          ),
          const SizedBox(width: AppSpacing.s4),
          Expanded(
            child: Semantics(
              header: true,
              child: Text(l10n.eqTitle, style: AppTypography.appBarTitle.copyWith(color: t.textPrimary)),
            ),
          ),
          AppSwitch(
            key: const ValueKey('eqSwitch'),
            value: view.settings.enabled,
            semanticLabel: l10n.eqTitle,
            onChanged: controller.setEnabled,
          ),
        ],
      ),
    );
  }
}

class _Note extends StatelessWidget {
  const _Note(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(AppSpacing.gutter, AppSpacing.s12, AppSpacing.gutter, 0),
    child: Text(text, style: AppTypography.caption.copyWith(color: context.tokens.warnText)),
  );
}

class _ProfileCard extends StatelessWidget {
  const _ProfileCard({required this.view});

  final EqView view;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final l10n = context.l10n;
    final kind = _kindLabel(l10n, view.device.kind);
    final name = view.device.name;
    final caption = [if (view.books) l10n.eqBooksProfile, if (name.isNotEmpty) name].join(' · ');
    return Padding(
      padding: const EdgeInsets.fromLTRB(AppSpacing.gutter, AppSpacing.s16, AppSpacing.gutter, 0),
      child: Container(
        key: const ValueKey('eqProfile'),
        padding: const EdgeInsets.symmetric(horizontal: AppSpacing.s16, vertical: AppSpacing.s12),
        decoration: BoxDecoration(color: t.surface1, borderRadius: AppRadii.all(AppRadii.r14)),
        child: Row(
          children: [
            Icon(_kindIcon(view.device.kind), size: AppSizes.iconM, color: t.accentLight),
            const SizedBox(width: AppSpacing.s12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(l10n.eqProfile(kind), style: AppTypography.cardTitle.copyWith(color: t.textPrimary)),
                  Text(
                    caption.isEmpty ? l10n.eqProfileAuto : caption,
                    style: AppTypography.caption.copyWith(color: t.textSecondary),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  IconData _kindIcon(AudioOutput k) => switch (k) {
    AudioOutput.headphones => Icons.headphones_rounded,
    AudioOutput.car => Icons.directions_car_outlined,
    AudioOutput.speaker => Icons.speaker_phone_outlined,
    AudioOutput.bluetoothSpeaker => Icons.speaker_outlined,
    AudioOutput.unknown => Icons.graphic_eq_rounded,
  };
}

class _Presets extends StatelessWidget {
  const _Presets({required this.view, required this.controller});

  final EqView view;
  final EqualizerController controller;

  String _name(AppLocalizations l10n, EqPreset p) => switch (p) {
    EqPreset.flat => l10n.eqPresetFlat,
    EqPreset.bass => l10n.eqPresetBass,
    EqPreset.vocal => l10n.eqPresetVocal,
    EqPreset.rock => l10n.eqPresetRock,
    EqPreset.electronic => l10n.eqPresetElectronic,
    EqPreset.speech => l10n.eqPresetSpeech,
  };

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final sel = view.settings.presetId;
    return Padding(
      padding: const EdgeInsets.fromLTRB(AppSpacing.gutter, AppSpacing.s16, AppSpacing.gutter, 0),
      child: Wrap(
        spacing: AppSpacing.chipGap,
        runSpacing: AppSpacing.chipGap,
        children: [
          for (final p in EqPreset.values)
            _PresetChip(
              key: ValueKey('eqPreset_${p.id}'),
              label: _name(l10n, p),
              selected: sel == p.id,
              onTap: () => controller.selectPreset(p),
            ),
          for (final p in view.userPresets)
            _PresetChip(
              key: ValueKey('eqPreset_user_${p.id}'),
              label: p.name,
              selected: sel == '$userPresetPrefix${p.id}',
              onTap: () => controller.selectUserPreset(p.id),
              onLongPress: () => _manage(context, p),
            ),
          _PresetChip(
            key: const ValueKey('eqPresetCustom'),
            label: l10n.eqPresetCustom,
            selected: false,
            onTap: () => saveDialog(context, controller),
          ),
        ],
      ),
    );
  }

  Future<void> _manage(BuildContext context, UserPreset p) async {
    final l10n = context.l10n;
    final t = context.tokens;
    final action = await showAppBottomSheet<bool>(
      context: context,
      builder: (ctx) => AppBottomSheet(
        title: p.name,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              key: const ValueKey('eqRename'),
              leading: Icon(Icons.edit_outlined, color: t.textPrimary),
              title: Text(l10n.eqRename, style: AppTypography.body.copyWith(color: t.textPrimary)),
              onTap: () => Navigator.of(ctx).pop(true),
            ),
            ListTile(
              key: const ValueKey('eqDelete'),
              leading: Icon(Icons.delete_outline_rounded, color: t.textPrimary),
              title: Text(l10n.eqPresetDelete, style: AppTypography.body.copyWith(color: t.textPrimary)),
              onTap: () => Navigator.of(ctx).pop(false),
            ),
          ],
        ),
      ),
    );
    if (action == null || !context.mounted) return;
    if (!action) {
      await controller.deletePreset(p.id);
      return;
    }
    final name = await _askName(context, initial: p.name);
    if (name != null) await controller.renamePreset(p.id, name);
  }
}

/// «Сохранить как пресет» dialog; saves the current curve under the entered name.
Future<void> saveDialog(BuildContext context, EqualizerController controller) async {
  final name = await _askName(context);
  if (name != null) await controller.saveAsPreset(name);
}

Future<String?> _askName(BuildContext context, {String initial = ''}) {
  final l10n = context.l10n;
  return showDialog<String>(
    context: context,
    builder: (ctx) {
      final text = TextEditingController(text: initial);
      return AlertDialog(
        title: Text(initial.isEmpty ? l10n.eqSaveAsPreset : l10n.eqRename),
        content: TextField(
          key: const ValueKey('eqPresetName'),
          controller: text,
          autofocus: true,
          maxLength: 24,
          decoration: InputDecoration(labelText: l10n.eqPresetNameLabel),
          onSubmitted: (v) => Navigator.of(ctx).pop(v),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.of(ctx).pop(), child: Text(l10n.commonCancel)),
          TextButton(
            key: const ValueKey('eqPresetSave'),
            onPressed: () => Navigator.of(ctx).pop(text.text),
            child: Text(l10n.eqSave),
          ),
        ],
      );
    },
  );
}

class _PresetChip extends StatelessWidget {
  const _PresetChip({super.key, required this.label, required this.selected, required this.onTap, this.onLongPress});

  final String label;
  final bool selected;
  final VoidCallback onTap;
  final VoidCallback? onLongPress;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return Semantics(
      button: true,
      selected: selected,
      label: label,
      onTap: onTap,
      onLongPress: onLongPress,
      excludeSemantics: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        onLongPress: onLongPress,
        child: Container(
          constraints: const BoxConstraints(minHeight: AppSizes.filterChipHeight),
          padding: const EdgeInsets.symmetric(horizontal: AppSpacing.s16, vertical: AppSpacing.s6),
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: selected ? t.accent : t.surface1,
            borderRadius: AppRadii.all(AppSizes.filterChipHeight / 2),
          ),
          child: Text(
            label,
            style: (selected ? AppTypography.chipSelected : AppTypography.chip).copyWith(
              color: selected ? t.bg : t.textPrimary,
            ),
          ),
        ),
      ),
    );
  }
}

class _Graph extends StatelessWidget {
  const _Graph({required this.view, required this.controller});

  final EqView view;
  final EqualizerController controller;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final l10n = context.l10n;
    final locale = Localizations.localeOf(context).toLanguageTag();
    final scale = AppTypography.small.copyWith(color: t.textTertiary);
    return Padding(
      padding: const EdgeInsets.fromLTRB(AppSpacing.gutter, AppSpacing.s16, AppSpacing.gutter, 0),
      child: Container(
        padding: const EdgeInsets.fromLTRB(AppSpacing.s8, AppSpacing.s14, AppSpacing.s8, AppSpacing.s12),
        decoration: BoxDecoration(color: t.surface1, borderRadius: AppRadii.all(AppRadii.r16)),
        child: Column(
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Flexible(child: Text(l10n.eqDb('+12'), style: scale)),
                Text('0', style: scale),
                Flexible(child: Text(l10n.eqDb('−12'), style: scale)),
              ],
            ),
            const SizedBox(height: AppSpacing.s8),
            Row(
              children: [
                for (var i = 0; i < eqBandCount; i++)
                  Expanded(
                    child: Column(
                      children: [
                        EqBandSlider(
                          key: ValueKey('eqBand$i'),
                          value: view.settings.gains[i],
                          label: l10n.eqBand(_hz(eqBandFrequencies[i])),
                          valueLabel: l10n.eqDb(formatDb(view.settings.gains[i], locale)),
                          increasedLabel: l10n.eqDb(formatDb(clampDb(view.settings.gains[i] + 1), locale)),
                          decreasedLabel: l10n.eqDb(formatDb(clampDb(view.settings.gains[i] - 1), locale)),
                          onChanged: (v) => controller.setBand(i, v),
                        ),
                        const SizedBox(height: AppSpacing.s8),
                        ExcludeSemantics(
                          child: FittedBox(
                            fit: BoxFit.scaleDown,
                            child: Text(_freq(l10n, eqBandFrequencies[i]), style: scale),
                          ),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  static String _hz(double f) => f.round().toString();

  static String _freq(AppLocalizations l10n, double f) =>
      f >= 1000 ? l10n.eqKiloHertz((f / 1000).round().toString()) : _hz(f);
}

class _Preamp extends StatelessWidget {
  const _Preamp({required this.view, required this.controller});

  final EqView view;
  final EqualizerController controller;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final l10n = context.l10n;
    final locale = Localizations.localeOf(context).toLanguageTag();
    final db = view.settings.preampDb;
    String fmt(double v) => l10n.eqDb(formatDb(v, locale));
    return Padding(
      padding: const EdgeInsets.fromLTRB(AppSpacing.gutter, AppSpacing.s20, AppSpacing.gutter, 0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(l10n.eqPreamp, style: AppTypography.rowLabel.copyWith(color: t.textPrimary)),
              ),
              Text(
                fmt(db),
                key: const ValueKey('eqPreampValue'),
                style: AppTypography.rowLabel.copyWith(color: t.textSecondary),
              ),
            ],
          ),
          SliderTheme(
            data: SliderTheme.of(context).copyWith(
              trackHeight: 4,
              activeTrackColor: t.accent,
              inactiveTrackColor: t.sliderTrack,
              thumbColor: t.textPrimary,
              thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 10, elevation: 0, pressedElevation: 0),
              overlayShape: SliderComponentShape.noOverlay,
              trackShape: const RoundedRectSliderTrackShape(),
            ),
            child: Slider(
              key: const ValueKey('eqPreamp'),
              value: db.clamp(eqMinDb, eqMaxDb),
              min: eqMinDb,
              max: eqMaxDb,
              divisions: 48,
              label: null,
              semanticFormatterCallback: fmt,
              onChanged: controller.setPreamp,
            ),
          ),
          Text(l10n.eqPreampCaption, style: AppTypography.caption.copyWith(color: t.textTertiary)),
        ],
      ),
    );
  }
}

class _Actions extends StatelessWidget {
  const _Actions({required this.view, required this.controller});

  final EqView view;
  final EqualizerController controller;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final l10n = context.l10n;
    Widget button(Key key, String label, VoidCallback onPressed) => TextButton(
      key: key,
      onPressed: onPressed,
      child: Text(label, style: AppTypography.button.copyWith(color: t.accentLight)),
    );
    return Padding(
      padding: const EdgeInsets.fromLTRB(AppSpacing.s12, AppSpacing.s12, AppSpacing.s12, 0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            children: [
              button(
                const ValueKey('eqPreampAuto'),
                '${l10n.eqPreamp}: ${l10n.eqPreampAuto}',
                controller.applyAntiClip,
              ),
              button(const ValueKey('eqSaveAsPreset'), l10n.eqSaveAsPreset, () => saveDialog(context, controller)),
              button(const ValueKey('eqReset'), l10n.eqReset, controller.reset),
            ],
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: AppSpacing.s8),
            child: Row(
              children: [
                Expanded(
                  child: Text(l10n.eqBooksSpeech, style: AppTypography.rowLabel.copyWith(color: t.textPrimary)),
                ),
                AppSwitch(
                  key: const ValueKey('eqBooksSpeech'),
                  value: view.booksSpeechByDefault,
                  semanticLabel: l10n.eqBooksSpeech,
                  onChanged: controller.setBooksSpeechDefault,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
