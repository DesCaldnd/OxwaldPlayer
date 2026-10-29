import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:oxwald_core/oxwald_core.dart';
import 'package:oxwald_player/oxwald_player.dart';

import '../../../domain/providers.dart';
import '../../../l10n/l10n.dart';
import '../../../ui/theme/app_theme.dart';
import '../../../ui/widgets/app_bottom_sheet.dart';
import '../../../ui/widgets/setting_row.dart';
import '../player_format.dart';
import '../player_providers.dart';
import '../widgets/sheet_controls.dart';

/// What the timer sheet will start.
enum TimerKind { duration, tracks, endOfTrack }

/// Sleep timer sheet (§10.3, screen 10). Idle: choose minutes (presets,
/// slider ≤ 180), a number of tracks (1–20) or «Конец трека», then
/// «Запустить». Active: remaining time, «Отменить», «+10 мин».
class SleepTimerSheet extends ConsumerStatefulWidget {
  const SleepTimerSheet({super.key, this.onShakeToExtendChanged});

  /// Called when the «Встряхнуть — +10 мин» switch changes (sensor wiring stub).
  final ValueChanged<bool>? onShakeToExtendChanged;

  static const int defaultMinutes = 30;
  static const int defaultTracks = 3;

  @override
  ConsumerState<SleepTimerSheet> createState() => _SleepTimerSheetState();
}

class _SleepTimerSheetState extends ConsumerState<SleepTimerSheet> {
  TimerKind _kind = TimerKind.duration;
  int _minutes = SleepTimerSheet.defaultMinutes;
  int _tracks = SleepTimerSheet.defaultTracks;

  SleepTimerController get _timer => ref.read(playbackProvider).sleepTimer;

  SleepTimerMode get _mode => switch (_kind) {
    TimerKind.duration => SleepAfterDuration(Duration(minutes: _minutes)),
    TimerKind.tracks => SleepAfterTracks(_tracks),
    TimerKind.endOfTrack => const SleepAtEndOfTrack(),
  };

  void _start() {
    _timer.start(_mode);
    Navigator.of(context).maybePop();
  }

  void _setTracks(int n) => setState(() {
    _kind = TimerKind.tracks;
    _tracks = n.clamp(SleepTimerLimits.minTracks, SleepTimerLimits.maxTracks);
  });

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final state = ref.watch(sleepTimerStateProvider).value ?? _timer.state;
    return AppBottomSheet(
      title: l10n.timerTitle,
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: state.active ? _active(context, state) : _idle(context),
        ),
      ),
    );
  }

  List<Widget> _idle(BuildContext context) {
    final t = context.tokens;
    final l10n = context.l10n;
    const maxMinutes = 180;
    return [
      SheetSegmentedControl<TimerKind>(
        options: [
          SegmentOption(TimerKind.duration, l10n.timerByTime),
          SegmentOption(TimerKind.tracks, l10n.timerByTracks),
        ],
        selected: _kind == TimerKind.endOfTrack ? null : _kind,
        onChanged: (k) => setState(() => _kind = k),
      ),
      const SizedBox(height: AppSpacing.s16),
      _BigValue(kind: _kind, minutes: _minutes, tracks: _tracks),
      const SizedBox(height: AppSpacing.s16),
      TickSlider(
        value: _minutes.toDouble(),
        min: 1,
        max: maxMinutes.toDouble(),
        divisions: maxMinutes - 1,
        activeColor: t.teal,
        ticks: ['1', '60', '120', l10n.commonDurationM(maxMinutes)],
        semanticFormatter: (v) => l10n.commonDurationM(v.round()),
        onChanged: (v) => setState(() {
          _kind = TimerKind.duration;
          _minutes = v.round();
        }),
      ),
      const SizedBox(height: AppSpacing.s16),
      PresetGrid(
        columns: 4,
        selectedColor: t.teal,
        items: [
          for (final m in SleepTimerLimits.presetMinutes)
            PresetItem(
              label: l10n.timerPresetLabel(m),
              selected: _kind == TimerKind.duration && _minutes == m,
              onTap: () => setState(() {
                _kind = TimerKind.duration;
                _minutes = m;
              }),
            ),
          PresetItem(
            label: l10n.timerEndOfTrack,
            span: 2,
            selected: _kind == TimerKind.endOfTrack,
            onTap: () => setState(() => _kind = TimerKind.endOfTrack),
          ),
        ],
      ),
      const SizedBox(height: AppSpacing.s16),
      DecoratedBox(
        decoration: BoxDecoration(color: t.sheetCard, borderRadius: AppRadii.all(AppRadii.r14)),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: AppSpacing.s14, vertical: AppSpacing.s6),
          child: Row(
            children: [
              Expanded(
                child: Text(l10n.timerStopAfterTracks, style: AppTypography.meta.copyWith(color: t.textSecondary)),
              ),
              RoundStepButton(
                icon: Icons.remove_rounded,
                size: 36,
                color: t.sliderTrack,
                semanticLabel: l10n.timerLess,
                onPressed: _tracks > SleepTimerLimits.minTracks ? () => _setTracks(_tracks - 1) : null,
              ),
              ConstrainedBox(
                constraints: const BoxConstraints(minWidth: 72),
                child: Text(
                  l10n.commonTracks(_tracks),
                  key: const ValueKey('timerTracksValue'),
                  textAlign: TextAlign.center,
                  style: AppTypography.sectionTitle.copyWith(color: t.textPrimary).withWeight(700),
                ),
              ),
              RoundStepButton(
                icon: Icons.add_rounded,
                size: 36,
                color: t.sliderTrack,
                semanticLabel: l10n.timerMore,
                onPressed: _tracks < SleepTimerLimits.maxTracks ? () => _setTracks(_tracks + 1) : null,
              ),
            ],
          ),
        ),
      ),
      const SizedBox(height: AppSpacing.s8),
      _FadeInfo(seconds: _timer.fadeDuration.inSeconds),
      _ShakeRow(onChanged: widget.onShakeToExtendChanged),
      const SizedBox(height: AppSpacing.s12),
      SheetPrimaryButton(label: l10n.timerStart, onPressed: _start),
    ];
  }

  List<Widget> _active(BuildContext context, SleepTimerState state) {
    final t = context.tokens;
    final l10n = context.l10n;
    final remaining = state.remaining;
    final String big;
    final String caption;
    if (state.mode is SleepAtEndOfTrack && remaining == null) {
      big = l10n.timerEndOfTrack;
      caption = l10n.playerTimerEndOfTrackActive;
    } else if (remaining == null) {
      big = '${state.tracksRemaining ?? 0}';
      caption = l10n.playerTimerTracksLeft(state.tracksRemaining ?? 0);
    } else {
      big = formatDuration(remaining.inMilliseconds);
      caption = state.mode is SleepAtEndOfTrack
          ? l10n.playerTimerEndOfTrackActive
          : l10n.playerTimerRemaining(formatDuration(remaining.inMilliseconds));
    }
    final extendMinutes = SleepTimerLimits.shakeExtension.inMinutes;
    return [
      Semantics(
        liveRegion: true,
        label: '${l10n.playerTimerActive}. $caption',
        excludeSemantics: true,
        child: Column(
          children: [
            Text(
              big,
              key: const ValueKey('timerRemaining'),
              textAlign: TextAlign.center,
              style: (big.length > 8 ? AppTypography.playerTitle : AppTypography.numericXL).copyWith(color: t.teal),
            ),
            const SizedBox(height: AppSpacing.s6),
            Text(
              caption,
              textAlign: TextAlign.center,
              style: AppTypography.meta.copyWith(color: t.textSecondary),
            ),
          ],
        ),
      ),
      const SizedBox(height: AppSpacing.s16),
      Row(
        children: [
          Expanded(
            child: SheetSecondaryButton(label: l10n.playerTimerCancel, onPressed: _timer.cancel),
          ),
          const SizedBox(width: AppSpacing.s8),
          Expanded(
            child: SheetSecondaryButton(
              label: l10n.playerTimerExtend(extendMinutes),
              semanticLabel: l10n.playerTimerExtendLabel(extendMinutes),
              onPressed: () => _timer.extend(),
            ),
          ),
        ],
      ),
      const SizedBox(height: AppSpacing.s8),
      _FadeInfo(seconds: _timer.fadeDuration.inSeconds),
      _ShakeRow(onChanged: widget.onShakeToExtendChanged),
    ];
  }
}

class _BigValue extends StatelessWidget {
  const _BigValue({required this.kind, required this.minutes, required this.tracks});

  final TimerKind kind;
  final int minutes;
  final int tracks;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final l10n = context.l10n;
    if (kind == TimerKind.endOfTrack) {
      return Text(
        l10n.timerEndOfTrack,
        textAlign: TextAlign.center,
        style: AppTypography.playerTitle.copyWith(color: t.textPrimary),
      );
    }
    final (value, unit) = kind == TimerKind.duration
        ? ('$minutes', l10n.timerMinutesUnit)
        : ('$tracks', l10n.commonTracks(tracks).replaceFirst('$tracks', '').trim());
    return MergeSemantics(
      child: Wrap(
        alignment: WrapAlignment.center,
        crossAxisAlignment: WrapCrossAlignment.end,
        spacing: AppSpacing.s6,
        children: [
          Text(
            value,
            key: const ValueKey('timerValue'),
            style: AppTypography.numericXL.copyWith(color: t.textPrimary),
          ),
          Padding(
            padding: const EdgeInsets.only(bottom: AppSpacing.s8),
            child: Text(unit, style: AppTypography.appBarTitle.copyWith(color: t.textSecondary).withWeight(400)),
          ),
        ],
      ),
    );
  }
}

class _FadeInfo extends StatelessWidget {
  const _FadeInfo({required this.seconds});

  final int seconds;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final l10n = context.l10n;
    if (seconds <= 0) return const SizedBox.shrink();
    return MergeSemantics(
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: AppSpacing.s8),
        child: Row(
          children: [
            Icon(Icons.volume_down_rounded, size: AppSizes.iconS, color: t.teal),
            const SizedBox(width: AppSpacing.s12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(l10n.timerFadeOut(seconds), style: AppTypography.body.copyWith(color: t.textPrimary)),
                  Text(l10n.playerTimerFadeInfo, style: AppTypography.caption.copyWith(color: t.textSecondary)),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ShakeRow extends ConsumerWidget {
  const _ShakeRow({this.onChanged});

  final ValueChanged<bool>? onChanged;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = context.tokens;
    return SwitchRow(
      title: context.l10n.timerShakeExtend(SleepTimerLimits.shakeExtension.inMinutes),
      value: ref.watch(shakeToExtendProvider),
      activeColor: t.teal,
      thumbOnColor: t.sheet,
      onChanged: (v) {
        ref.read(shakeToExtendProvider.notifier).set(v);
        onChanged?.call(v);
      },
    );
  }
}
