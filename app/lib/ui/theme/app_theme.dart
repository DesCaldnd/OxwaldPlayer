import 'package:flutter/material.dart';
import 'package:oxwald_design/oxwald_design.dart';

import 'app_dimens.dart';
import 'app_typography.dart';
import 'oxwald_tokens.dart';

export 'app_colors.dart';
export 'app_dimens.dart';
export 'content_insets.dart';
export 'app_typography.dart';
export 'oxwald_tokens.dart';

/// Player's ecosystem theme in dark mode, optionally using Material You.
ThemeData buildDarkTheme({ColorScheme? dynamicScheme, bool useDynamicColor = false}) {
  final accent = _dynamicAccent(dynamicScheme, useDynamicColor, Brightness.dark);
  return _playerTheme(OxwaldTheme.dark(accent: accent ?? OxwaldAccents.player), OxwaldTokens.dark, accent);
}

/// Player's ecosystem theme in light mode, optionally using Material You.
ThemeData buildLightTheme({ColorScheme? dynamicScheme, bool useDynamicColor = false}) {
  final accent = _dynamicAccent(dynamicScheme, useDynamicColor, Brightness.light);
  return _playerTheme(OxwaldTheme.light(accent: accent ?? OxwaldAccents.player), OxwaldTokens.light, accent);
}

OxwaldAccentTheme? _dynamicAccent(ColorScheme? scheme, bool enabled, Brightness brightness) {
  if (!enabled || scheme == null || scheme.brightness != brightness) return null;
  final derived = OxwaldAccentTheme.fromSeed(scheme.primary, brightness: brightness);
  return derived.copyWith(
    accent: scheme.primary,
    onAccent: scheme.onPrimary,
    accentLight: scheme.onPrimaryContainer,
    accentTint: scheme.primaryContainer,
    accentTint2: scheme.primaryContainer,
  );
}

ThemeData _playerTheme(ThemeData base, OxwaldTokens defaults, OxwaldAccentTheme? dynamicAccent) {
  final tokens = dynamicAccent == null
      ? defaults
      : defaults.copyWith(
          accent: dynamicAccent.accent,
          textOnLight: dynamicAccent.onAccent,
          accentLight: dynamicAccent.accentLight,
          accentTint: dynamicAccent.accentTint,
          accentOnTint: dynamicAccent.accentLight,
          accentBadgeBg: dynamicAccent.accent.withValues(alpha: 0.18),
          accentCard: Color.alphaBlend(dynamicAccent.accent.withValues(alpha: 0.12), defaults.surface1),
          accentCardInner: Color.alphaBlend(dynamicAccent.accent.withValues(alpha: 0.22), defaults.surface1),
          accentMuted: Color.alphaBlend(defaults.bg.withValues(alpha: 0.4), dynamicAccent.accent),
          moodAccents: [dynamicAccent.accent, ...defaults.moodAccents.skip(1)],
        );
  final textTheme = base.textTheme.copyWith(
    displayLarge: AppTypography.numericXL.copyWith(color: tokens.textPrimary),
    displayMedium: AppTypography.tabTitle.copyWith(color: tokens.textPrimary),
    displaySmall: AppTypography.brand.copyWith(color: tokens.textPrimary),
  );
  final typography = base.extension<OxwaldTypography>()!;

  return base.copyWith(
    extensions: {
      ...base.extensions,
      OxwaldTokens: tokens,
      // The compact navigation label gets 17px after icon and padding.
      OxwaldTypography: typography.copyWith(overline: typography.overline.copyWith(height: 1.1)),
    }.values,
    textTheme: textTheme,
    appBarTheme: AppBarTheme(
      backgroundColor: tokens.bg,
      foregroundColor: tokens.textPrimary,
      elevation: 0,
      scrolledUnderElevation: 0,
      titleTextStyle: textTheme.titleLarge,
    ),
    bottomSheetTheme: BottomSheetThemeData(
      backgroundColor: tokens.sheet,
      modalBarrierColor: tokens.scrim,
      elevation: 0,
      shape: const RoundedRectangleBorder(borderRadius: AppRadii.sheet),
      showDragHandle: false,
    ),
    switchTheme: SwitchThemeData(
      trackColor: WidgetStateProperty.resolveWith(
        (s) => s.contains(WidgetState.selected) ? tokens.accent : tokens.grabber,
      ),
      thumbColor: WidgetStateProperty.resolveWith(
        (s) => s.contains(WidgetState.selected) ? tokens.bg : tokens.textTertiary,
      ),
      trackOutlineColor: const WidgetStatePropertyAll(Colors.transparent),
    ),
    sliderTheme: SliderThemeData(
      activeTrackColor: tokens.accent,
      inactiveTrackColor: tokens.sliderTrack,
      thumbColor: tokens.textPrimary,
      trackHeight: 6,
    ),
    progressIndicatorTheme: ProgressIndicatorThemeData(color: tokens.accent, linearTrackColor: tokens.track),
    tooltipTheme: TooltipThemeData(
      decoration: BoxDecoration(color: tokens.surface2, borderRadius: AppRadii.all(AppRadii.r8)),
      textStyle: AppTypography.meta.copyWith(color: tokens.textPrimary),
    ),
  );
}
