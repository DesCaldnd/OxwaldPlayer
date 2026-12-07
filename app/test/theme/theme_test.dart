import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:oxwald_app/ui/theme/app_theme.dart';
import 'package:oxwald_design/oxwald_design.dart';

void main() {
  group('AppColors', () {
    test('retains the player, queue, lyrics and audiobook palettes', () {
      expect(AppColors.bgPlayer, const Color(0xFF0D0B1A));
      expect(AppColors.bgQueue, const Color(0xFF121019));
      expect(AppColors.bgLyrics, const Color(0xFF14102A));
      expect(AppColors.bgBook, const Color(0xFF15110E));
      expect(AppColors.bookCard, const Color(0xFF221A14));
      expect(AppColors.amber, const Color(0xFFFFB86B));
      expect(AppColors.bookTextSecondary, const Color(0xFFC9C0B6));
      expect(AppColors.bookOverline, const Color(0xFFE9C9A1));
      expect(AppColors.miniPlayerGradient, const [Color(0xFF2B2546), Color(0xFF1E2A3A)]);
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
      expect(theme.extension<OxwaldColors>(), OxwaldColors.dark);
      expect(theme.extension<OxwaldAccentTheme>(), OxwaldAccents.player);
      expect(theme.scaffoldBackgroundColor, OxwaldColors.dark.bg);
      expect(theme.colorScheme.primary, OxwaldAccents.player.accent);
      expect(theme.colorScheme.onSurface, OxwaldColors.dark.textPrimary);
      expect(theme.bottomSheetTheme.backgroundColor, OxwaldColors.dark.sheet);
      expect(theme.splashFactory, NoSplash.splashFactory);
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
      final font = 'packages/${OxwaldTypography.fontPackage}/${OxwaldTypography.fontFamily}';
      expect(theme.textTheme.bodyLarge!.fontFamily, font);
      expect(AppTypography.body.fontFamily, font);
      expect(theme.textTheme.displayMedium!.fontFamily, AppTypography.unbounded);
      expect(theme.textTheme.displayMedium!.fontSize, 26);
      expect(theme.textTheme.displayMedium!.fontWeight, FontWeight.w600);
      expect(AppTypography.tabTitle.letterSpacing, -0.5);
      expect(AppTypography.numericXL.fontSize, 44);
      expect(AppTypography.listTitle.fontSize, 15);
      expect(AppTypography.overline.fontWeight, FontWeight.w600);
      expect(AppTypography.caption.height, 1.45);
      expect(AppTypography.badge.fontVariations, [const FontVariation('wght', 600)]);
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
      expect(theme.extension<OxwaldColors>(), OxwaldColors.light);
      expect(theme.extension<OxwaldAccentTheme>(), OxwaldAccents.player.forBrightness(Brightness.light));
      expect(theme.scaffoldBackgroundColor, OxwaldColors.light.bg);
      expect(tokens.accent, theme.colorScheme.primary);
      expect(tokens.textPrimary.computeLuminance(), lessThan(tokens.bg.computeLuminance()));
    });
  });

  group('dynamic colour', () {
    final scheme = ColorScheme.fromSeed(seedColor: Colors.green, brightness: Brightness.dark);

    test('overrides the accent when enabled and supplied', () {
      final theme = buildDarkTheme(dynamicScheme: scheme, useDynamicColor: true);
      final tokens = theme.extension<OxwaldTokens>()!;
      expect(theme.colorScheme.primary, scheme.primary);
      expect(tokens.accent, scheme.primary);
      expect(tokens.accentTint, scheme.primaryContainer);
      expect(tokens.accentOnTint, scheme.onPrimaryContainer);
      expect(theme.extension<OxwaldAccentTheme>()!.accent, scheme.primary);
      expect(tokens.textOnLight, scheme.onPrimary);
      expect(tokens.moodAccents.first, scheme.primary);
      expect(tokens.bg, AppColors.bg);
      expect(tokens.amber, AppColors.amber);
    });

    test('ignored when flag is off or scheme is null', () {
      expect(buildDarkTheme(dynamicScheme: scheme).colorScheme.primary, AppColors.accent);
      expect(buildDarkTheme(useDynamicColor: true).colorScheme.primary, AppColors.accent);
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
    expect(AppSizes.miniPlayerHeight, 64);
    expect(AppSizes.trackRow, 60);
    expect(AppRadii.sheet, const BorderRadius.vertical(top: Radius.circular(24)));
    expect(AppRadii.all(14), BorderRadius.circular(14));
  });
}
