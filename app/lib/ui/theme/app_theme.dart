import 'package:flutter/material.dart';

import 'app_colors.dart';
import 'app_dimens.dart';
import 'app_typography.dart';
import 'oxwald_tokens.dart';

export 'app_colors.dart';
export 'app_dimens.dart';
export 'app_typography.dart';
export 'oxwald_tokens.dart';

/// Dark theme — the default, matching the mockups.
///
/// When [useDynamicColor] is true and a [dynamicScheme] (Material You, e.g.
/// from the `dynamic_color` plugin) is supplied, its primary colours replace
/// the purple accent family. Surfaces stay the design's neutral greys.
ThemeData buildDarkTheme({
  ColorScheme? dynamicScheme,
  bool useDynamicColor = false,
}) {
  return _buildTheme(
    Brightness.dark,
    _applyDynamic(OxwaldTokens.dark, dynamicScheme, useDynamicColor),
  );
}

/// Light theme derived from the dark tokens (see [OxwaldTokens.light]).
ThemeData buildLightTheme({
  ColorScheme? dynamicScheme,
  bool useDynamicColor = false,
}) {
  return _buildTheme(
    Brightness.light,
    _applyDynamic(OxwaldTokens.light, dynamicScheme, useDynamicColor),
  );
}

/// Replaces the accent family of [base] with colours of [scheme] when
/// dynamic colour is enabled and available.
OxwaldTokens _applyDynamic(
  OxwaldTokens base,
  ColorScheme? scheme,
  bool useDynamicColor,
) {
  if (!useDynamicColor || scheme == null) return base;
  final primary = scheme.primary;
  return base.copyWith(
    accent: primary,
    accentLight: Color.alphaBlend(
      scheme.onPrimary.withValues(alpha: 0.25),
      primary,
    ),
    accentTint: scheme.primaryContainer,
    accentOnTint: scheme.onPrimaryContainer,
    accentBadgeBg: primary.withValues(alpha: 0.18),
    accentCard: Color.alphaBlend(
      primary.withValues(alpha: 0.12),
      base.surface1,
    ),
    accentCardInner: Color.alphaBlend(
      primary.withValues(alpha: 0.22),
      base.surface1,
    ),
    accentMuted: Color.alphaBlend(
      base.bg.withValues(alpha: 0.4),
      primary,
    ),
    moodAccents: [primary, ...base.moodAccents.skip(1)],
  );
}

TextTheme _textTheme(OxwaldTokens t) {
  final primary = t.textPrimary;
  final secondary = t.textSecondary;
  return TextTheme(
    displayLarge: AppTypography.numericXL.copyWith(color: primary),
    displayMedium: AppTypography.tabTitle.copyWith(color: primary),
    displaySmall: AppTypography.brand.copyWith(color: primary),
    headlineLarge: AppTypography.displayTitle.copyWith(color: primary),
    headlineMedium: AppTypography.playerTitle.copyWith(color: primary),
    headlineSmall: AppTypography.screenTitle.copyWith(color: primary),
    titleLarge: AppTypography.appBarTitle.copyWith(color: primary),
    titleMedium: AppTypography.sectionTitle.copyWith(color: primary),
    titleSmall: AppTypography.cardTitle.copyWith(color: primary),
    bodyLarge: AppTypography.body.copyWith(color: primary),
    bodyMedium: AppTypography.rowLabel.copyWith(color: primary),
    bodySmall: AppTypography.meta.copyWith(color: secondary),
    labelLarge: AppTypography.button.copyWith(color: primary),
    labelMedium: AppTypography.badge.copyWith(color: primary),
    labelSmall: AppTypography.navLabel.copyWith(color: t.textTertiary),
  );
}

ThemeData _buildTheme(Brightness brightness, OxwaldTokens t) {
  final scheme = ColorScheme(
    brightness: brightness,
    primary: t.accent,
    onPrimary: t.textOnLight,
    primaryContainer: t.accentTint,
    onPrimaryContainer: t.accentOnTint,
    secondary: t.amber,
    onSecondary: t.textOnLight,
    tertiary: t.teal,
    onTertiary: t.textOnLight,
    error: t.danger,
    onError: t.textOnLight,
    surface: t.bg,
    onSurface: t.textPrimary,
    onSurfaceVariant: t.textSecondary,
    surfaceContainerLowest: t.bg,
    surfaceContainerLow: t.surfaceInset,
    surfaceContainer: t.surface1,
    surfaceContainerHigh: t.sheet,
    surfaceContainerHighest: t.surface2,
    outline: t.outline,
    outlineVariant: t.divider,
    scrim: t.scrim,
    inverseSurface: t.textPrimary,
    onInverseSurface: t.bg,
  );
  final textTheme = _textTheme(t);
  return ThemeData(
    useMaterial3: true,
    brightness: brightness,
    colorScheme: scheme,
    fontFamily: AppTypography.onest,
    textTheme: textTheme,
    scaffoldBackgroundColor: t.bg,
    canvasColor: t.bg,
    dividerColor: t.divider,
    splashFactory: InkSparkle.splashFactory,
    extensions: [t],
    iconTheme: IconThemeData(color: t.textPrimary, size: AppSizes.iconL),
    dividerTheme: DividerThemeData(color: t.divider, thickness: 1, space: 1),
    appBarTheme: AppBarTheme(
      backgroundColor: t.bg,
      foregroundColor: t.textPrimary,
      elevation: 0,
      scrolledUnderElevation: 0,
      titleTextStyle: textTheme.titleLarge,
    ),
    bottomSheetTheme: BottomSheetThemeData(
      backgroundColor: t.sheet,
      modalBarrierColor: t.scrim,
      elevation: 0,
      shape: const RoundedRectangleBorder(borderRadius: AppRadii.sheet),
      showDragHandle: false,
    ),
    switchTheme: SwitchThemeData(
      trackColor: WidgetStateProperty.resolveWith(
        (s) => s.contains(WidgetState.selected) ? t.accent : t.grabber,
      ),
      thumbColor: WidgetStateProperty.resolveWith(
        (s) => s.contains(WidgetState.selected) ? t.bg : t.textTertiary,
      ),
      trackOutlineColor: const WidgetStatePropertyAll(Colors.transparent),
    ),
    sliderTheme: SliderThemeData(
      activeTrackColor: t.accent,
      inactiveTrackColor: t.sliderTrack,
      thumbColor: t.textPrimary,
      trackHeight: 6,
    ),
    progressIndicatorTheme: ProgressIndicatorThemeData(
      color: t.accent,
      linearTrackColor: t.track,
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: t.surface1,
      hintStyle: AppTypography.body.copyWith(color: t.textTertiary),
      border: OutlineInputBorder(
        borderRadius: AppRadii.all(AppRadii.r10),
        borderSide: BorderSide(color: t.sliderTrack),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: AppRadii.all(AppRadii.r10),
        borderSide: BorderSide(color: t.sliderTrack),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: AppRadii.all(AppRadii.r10),
        borderSide: BorderSide(color: t.accent, width: 1.5),
      ),
    ),
    tooltipTheme: TooltipThemeData(
      decoration: BoxDecoration(
        color: t.surface2,
        borderRadius: AppRadii.all(AppRadii.r8),
      ),
      textStyle: AppTypography.meta.copyWith(color: t.textPrimary),
    ),
  );
}
