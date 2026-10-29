import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:oxwald_app/ui/theme/app_theme.dart';

void main() {
  group('AppColors', () {
    test('match DESIGN.md tokens', () {
      expect(AppColors.bg, const Color(0xFF0E0E12));
      expect(AppColors.bgPlayer, const Color(0xFF0D0B1A));
      expect(AppColors.bgQueue, const Color(0xFF121019));
      expect(AppColors.bgLyrics, const Color(0xFF14102A));
      expect(AppColors.bgBook, const Color(0xFF15110E));
      expect(AppColors.surface1, const Color(0xFF17171D));
      expect(AppColors.surfaceInset, const Color(0xFF15151B));
      expect(AppColors.surface2, const Color(0xFF1C1C23));
      expect(AppColors.sheet, const Color(0xFF1A1A21));
      expect(AppColors.sheetTile, const Color(0xFF24242D));
      expect(AppColors.sheetCard, const Color(0xFF202028));
      expect(AppColors.queueChip, const Color(0xFF1E1C27));
      expect(AppColors.queueCard, const Color(0xFF1A1724));
      expect(AppColors.accentCard, const Color(0xFF221E33));
      expect(AppColors.accentCardInner, const Color(0xFF2E2945));
      expect(AppColors.warnCard, const Color(0xFF2A2333));
      expect(AppColors.bookCard, const Color(0xFF221A14));
      expect(AppColors.swipeDelete, const Color(0xFF7A2738));
      expect(AppColors.divider, const Color(0xFF24242C));
      expect(AppColors.navBorder, const Color(0xFF1C1C23));
      expect(AppColors.track, const Color(0xFF26262F));
      expect(AppColors.sliderTrack, const Color(0xFF2C2C36));
      expect(AppColors.outline, const Color(0xFF5A5A68));
      expect(AppColors.grabber, const Color(0xFF3A3A45));
      expect(AppColors.textPrimary, const Color(0xFFF2F1F5));
      expect(AppColors.textOnLight, const Color(0xFF0E0E12));
      expect(AppColors.textSecondaryStrong, const Color(0xFFD6D4DE));
      expect(AppColors.textSecondary, const Color(0xFFA9A7B4));
      expect(AppColors.textTertiary, const Color(0xFF8E8C99));
      expect(AppColors.textQuaternary, const Color(0xFF6E6C7A));
      expect(AppColors.textOnGradient, const Color(0xFFC9C6D6));
      expect(AppColors.textPlayerSecondary, const Color(0xFFCFCBE3));
      expect(AppColors.textGlassChip, const Color(0xFFE4E1F0));
      expect(AppColors.accent, const Color(0xFFA79BFF));
      expect(AppColors.accentLight, const Color(0xFFC6BEFF));
      expect(AppColors.accentOnTint, const Color(0xFFD6D0FF));
      expect(AppColors.accentTint, const Color(0xFF2A2448));
      expect(AppColors.accentMuted, const Color(0xFF6E6A8F));
      expect(AppColors.amber, const Color(0xFFFFB86B));
      expect(AppColors.newBadgeText, const Color(0xFFFFD3A1));
      expect(AppColors.bookTextSecondary, const Color(0xFFC9C0B6));
      expect(AppColors.bookOverline, const Color(0xFFE9C9A1));
      expect(AppColors.teal, const Color(0xFF5BC0BE));
      expect(AppColors.success, const Color(0xFF2F8F6F));
      expect(AppColors.like, const Color(0xFFFF8FA3));
      expect(AppColors.danger, const Color(0xFFFF9AAA));
      expect(AppColors.folder, const Color(0xFFE2B86B));
      expect(AppColors.miniPlayerGradient, const [
        Color(0xFF2B2546),
        Color(0xFF1E2A3A),
      ]);
    });

    test('translucent tokens have design alphas', () {
      expect(AppColors.accentBadgeBg.a, closeTo(0.18, 0.01));
      expect(AppColors.newBadgeBg.a, closeTo(0.18, 0.01));
      expect(AppColors.glass.a, closeTo(0.10, 0.01));
      expect(AppColors.glassDock.a, closeTo(0.07, 0.01));
      expect(AppColors.scrim.a, closeTo(0.62, 0.01));
    });
  });

  group('buildDarkTheme', () {
    final theme = buildDarkTheme();
    final tokens = theme.extension<OxwaldTokens>()!;

    test('is dark with design surfaces', () {
      expect(theme.brightness, Brightness.dark);
      expect(theme.scaffoldBackgroundColor, AppColors.bg);
      expect(theme.colorScheme.primary, AppColors.accent);
      expect(theme.colorScheme.secondary, AppColors.amber);
      expect(theme.colorScheme.tertiary, AppColors.teal);
      expect(theme.colorScheme.error, AppColors.danger);
      expect(theme.colorScheme.onSurface, AppColors.textPrimary);
      expect(theme.bottomSheetTheme.backgroundColor, AppColors.sheet);
    });

    test('extension exposes custom tokens', () {
      expect(tokens.amber, AppColors.amber);
      expect(tokens.newBadgeBg, AppColors.newBadgeBg);
      expect(tokens.teal, AppColors.teal);
      expect(tokens.like, AppColors.like);
      expect(tokens.moodAccents, AppColors.moodAccents);
      expect(tokens.surface1, AppColors.surface1);
    });

    test('text styles use Onest, tab title uses Unbounded', () {
      expect(theme.textTheme.bodyLarge!.fontFamily, AppTypography.onest);
      expect(
        theme.textTheme.displayMedium!.fontFamily,
        AppTypography.unbounded,
      );
      expect(theme.textTheme.displayMedium!.fontSize, 26);
      expect(theme.textTheme.displayMedium!.fontWeight, FontWeight.w600);
      expect(AppTypography.tabTitle.letterSpacing, -0.5);
      expect(AppTypography.numericXL.fontSize, 44);
      expect(AppTypography.listTitle.fontSize, 15);
      expect(AppTypography.overline.fontWeight, FontWeight.w600);
      expect(AppTypography.caption.height, 1.45);
      expect(AppTypography.badge.fontVariations, [
        const FontVariation('wght', 600),
      ]);
    });

    test('switch and slider states resolve to tokens', () {
      final track = theme.switchTheme.trackColor!;
      final thumb = theme.switchTheme.thumbColor!;
      expect(track.resolve({WidgetState.selected}), AppColors.accent);
      expect(track.resolve({}), AppColors.grabber);
      expect(thumb.resolve({WidgetState.selected}), AppColors.bg);
      expect(thumb.resolve({}), AppColors.textTertiary);
      expect(theme.sliderTheme.activeTrackColor, AppColors.accent);
    });
  });

  group('buildLightTheme', () {
    test('is light and readable', () {
      final theme = buildLightTheme();
      final tokens = theme.extension<OxwaldTokens>()!;
      expect(theme.brightness, Brightness.light);
      expect(tokens, same(OxwaldTokens.light));
      expect(theme.scaffoldBackgroundColor, AppColors.lightBg);
      expect(
        tokens.textPrimary.computeLuminance(),
        lessThan(tokens.bg.computeLuminance()),
      );
    });
  });

  group('dynamic colour', () {
    final scheme = ColorScheme.fromSeed(
      seedColor: Colors.green,
      brightness: Brightness.dark,
    );

    test('overrides the accent when enabled and supplied', () {
      final theme = buildDarkTheme(
        dynamicScheme: scheme,
        useDynamicColor: true,
      );
      final tokens = theme.extension<OxwaldTokens>()!;
      expect(theme.colorScheme.primary, scheme.primary);
      expect(tokens.accent, scheme.primary);
      expect(tokens.accentTint, scheme.primaryContainer);
      expect(tokens.accentOnTint, scheme.onPrimaryContainer);
      expect(tokens.moodAccents.first, scheme.primary);
      // Surfaces stay neutral design greys.
      expect(tokens.bg, AppColors.bg);
      expect(tokens.amber, AppColors.amber);
    });

    test('ignored when flag is off or scheme is null', () {
      expect(
        buildDarkTheme(dynamicScheme: scheme).colorScheme.primary,
        AppColors.accent,
      );
      expect(
        buildDarkTheme(useDynamicColor: true).colorScheme.primary,
        AppColors.accent,
      );
      final light = buildLightTheme(
        dynamicScheme: ColorScheme.fromSeed(seedColor: Colors.green),
        useDynamicColor: true,
      );
      expect(light.colorScheme.primary, isNot(AppColors.lightAccent));
    });
  });

  group('OxwaldTokens', () {
    test('copyWith keeps unspecified values', () {
      final copy = OxwaldTokens.dark.copyWith(accent: Colors.red);
      expect(copy.accent, Colors.red);
      expect(copy.bg, AppColors.bg);
      expect(copy.miniPlayerGradient, AppColors.miniPlayerGradient);
      final same = OxwaldTokens.dark.copyWith();
      expect(same.folder, AppColors.folder);
    });

    test('lerp interpolates between dark and light', () {
      final mid = OxwaldTokens.dark.lerp(OxwaldTokens.light, 0.5);
      expect(mid.bg, Color.lerp(AppColors.bg, AppColors.lightBg, 0.5));
      expect(mid.moodAccents.length, 4);
      expect(OxwaldTokens.dark.lerp(null, 0.5), same(OxwaldTokens.dark));
      final end = OxwaldTokens.dark.lerp(OxwaldTokens.light, 1);
      expect(end.accent, AppColors.lightAccent);
    });

    testWidgets('context.tokens falls back to dark tokens', (tester) async {
      late OxwaldTokens tokens;
      await tester.pumpWidget(
        MaterialApp(
          theme: ThemeData(),
          home: Builder(
            builder: (context) {
              tokens = context.tokens;
              return const SizedBox();
            },
          ),
        ),
      );
      expect(tokens, same(OxwaldTokens.dark));
    });
  });

  test('dimensions follow the design', () {
    expect(AppSpacing.gutter, 20);
    expect(AppSpacing.tabHeaderTop, 52);
    expect(AppSizes.bottomNavHeight, 72);
    expect(AppSizes.miniPlayerHeight, 64);
    expect(AppSizes.trackRow, 60);
    expect(
      AppRadii.sheet,
      const BorderRadius.vertical(top: Radius.circular(24)),
    );
    expect(AppRadii.all(14), BorderRadius.circular(14));
  });
}
