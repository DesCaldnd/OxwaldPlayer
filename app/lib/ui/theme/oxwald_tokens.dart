import 'package:flutter/material.dart';

import 'app_colors.dart';

/// Custom colour tokens (surfaces, amber "new" badge, mood accents, teal
/// timer, like pink, …) exposed as a [ThemeExtension].
@immutable
class OxwaldTokens extends ThemeExtension<OxwaldTokens> {
  const OxwaldTokens({
    required this.bg,
    required this.bgPlayer,
    required this.bgQueue,
    required this.bgLyrics,
    required this.bgBook,
    required this.scrim,
    required this.surface1,
    required this.surfaceInset,
    required this.surfaceInsetBorder,
    required this.surface2,
    required this.sheet,
    required this.sheetTile,
    required this.sheetCard,
    required this.queueChip,
    required this.queueCard,
    required this.queueCardBorder,
    required this.accentCard,
    required this.accentCardInner,
    required this.warnCard,
    required this.warnText,
    required this.bookCard,
    required this.swipeDelete,
    required this.glass,
    required this.glassDock,
    required this.divider,
    required this.navBorder,
    required this.track,
    required this.sliderTrack,
    required this.outline,
    required this.grabber,
    required this.textPrimary,
    required this.textOnLight,
    required this.textSecondaryStrong,
    required this.textSecondary,
    required this.textTertiary,
    required this.textQuaternary,
    required this.textOnGradient,
    required this.textPlayerSecondary,
    required this.textGlassChip,
    required this.accent,
    required this.accentLight,
    required this.accentOnTint,
    required this.accentTint,
    required this.accentBadgeBg,
    required this.accentMuted,
    required this.amber,
    required this.newBadgeBg,
    required this.newBadgeText,
    required this.bookTextSecondary,
    required this.bookOverline,
    required this.teal,
    required this.success,
    required this.like,
    required this.danger,
    required this.folder,
    required this.miniPlayerGradient,
    required this.moodAccents,
  });

  /// Tokens of the dark (default) theme.
  static const OxwaldTokens dark = OxwaldTokens(
    bg: AppColors.bg,
    bgPlayer: AppColors.bgPlayer,
    bgQueue: AppColors.bgQueue,
    bgLyrics: AppColors.bgLyrics,
    bgBook: AppColors.bgBook,
    scrim: AppColors.scrim,
    surface1: AppColors.surface1,
    surfaceInset: AppColors.surfaceInset,
    surfaceInsetBorder: AppColors.surfaceInsetBorder,
    surface2: AppColors.surface2,
    sheet: AppColors.sheet,
    sheetTile: AppColors.sheetTile,
    sheetCard: AppColors.sheetCard,
    queueChip: AppColors.queueChip,
    queueCard: AppColors.queueCard,
    queueCardBorder: AppColors.queueCardBorder,
    accentCard: AppColors.accentCard,
    accentCardInner: AppColors.accentCardInner,
    warnCard: AppColors.warnCard,
    warnText: AppColors.warnText,
    bookCard: AppColors.bookCard,
    swipeDelete: AppColors.swipeDelete,
    glass: AppColors.glass,
    glassDock: AppColors.glassDock,
    divider: AppColors.divider,
    navBorder: AppColors.navBorder,
    track: AppColors.track,
    sliderTrack: AppColors.sliderTrack,
    outline: AppColors.outline,
    grabber: AppColors.grabber,
    textPrimary: AppColors.textPrimary,
    textOnLight: AppColors.textOnLight,
    textSecondaryStrong: AppColors.textSecondaryStrong,
    textSecondary: AppColors.textSecondary,
    textTertiary: AppColors.textTertiary,
    textQuaternary: AppColors.textQuaternary,
    textOnGradient: AppColors.textOnGradient,
    textPlayerSecondary: AppColors.textPlayerSecondary,
    textGlassChip: AppColors.textGlassChip,
    accent: AppColors.accent,
    accentLight: AppColors.accentLight,
    accentOnTint: AppColors.accentOnTint,
    accentTint: AppColors.accentTint,
    accentBadgeBg: AppColors.accentBadgeBg,
    accentMuted: AppColors.accentMuted,
    amber: AppColors.amber,
    newBadgeBg: AppColors.newBadgeBg,
    newBadgeText: AppColors.newBadgeText,
    bookTextSecondary: AppColors.bookTextSecondary,
    bookOverline: AppColors.bookOverline,
    teal: AppColors.teal,
    success: AppColors.success,
    like: AppColors.like,
    danger: AppColors.danger,
    folder: AppColors.folder,
    miniPlayerGradient: AppColors.miniPlayerGradient,
    moodAccents: AppColors.moodAccents,
  );

  /// Tokens of the derived light theme.
  static const OxwaldTokens light = OxwaldTokens(
    bg: AppColors.lightBg,
    bgPlayer: AppColors.lightBgPlayer,
    bgQueue: AppColors.lightBgQueue,
    bgLyrics: AppColors.lightBgLyrics,
    bgBook: AppColors.lightBgBook,
    scrim: AppColors.lightScrim,
    surface1: AppColors.lightSurface1,
    surfaceInset: AppColors.lightSurfaceInset,
    surfaceInsetBorder: AppColors.lightSurfaceInsetBorder,
    surface2: AppColors.lightSurface2,
    sheet: AppColors.lightSheet,
    sheetTile: AppColors.lightSheetTile,
    sheetCard: AppColors.lightSheetCard,
    queueChip: AppColors.lightQueueChip,
    queueCard: AppColors.lightQueueCard,
    queueCardBorder: AppColors.lightQueueCardBorder,
    accentCard: AppColors.lightAccentCard,
    accentCardInner: AppColors.lightAccentCardInner,
    warnCard: AppColors.lightWarnCard,
    warnText: AppColors.lightWarnText,
    bookCard: AppColors.lightBookCard,
    swipeDelete: AppColors.lightSwipeDelete,
    glass: AppColors.lightGlass,
    glassDock: AppColors.lightGlassDock,
    divider: AppColors.lightDivider,
    navBorder: AppColors.lightNavBorder,
    track: AppColors.lightTrack,
    sliderTrack: AppColors.lightSliderTrack,
    outline: AppColors.lightOutline,
    grabber: AppColors.lightGrabber,
    textPrimary: AppColors.lightTextPrimary,
    textOnLight: AppColors.lightTextOnLight,
    textSecondaryStrong: AppColors.lightTextSecondaryStrong,
    textSecondary: AppColors.lightTextSecondary,
    textTertiary: AppColors.lightTextTertiary,
    textQuaternary: AppColors.lightTextQuaternary,
    textOnGradient: AppColors.lightTextOnGradient,
    textPlayerSecondary: AppColors.lightTextPlayerSecondary,
    textGlassChip: AppColors.lightTextGlassChip,
    accent: AppColors.lightAccent,
    accentLight: AppColors.lightAccentLight,
    accentOnTint: AppColors.lightAccentOnTint,
    accentTint: AppColors.lightAccentTint,
    accentBadgeBg: AppColors.lightAccentBadgeBg,
    accentMuted: AppColors.lightAccentMuted,
    amber: AppColors.lightAmber,
    newBadgeBg: AppColors.lightNewBadgeBg,
    newBadgeText: AppColors.lightNewBadgeText,
    bookTextSecondary: AppColors.lightBookTextSecondary,
    bookOverline: AppColors.lightBookOverline,
    teal: AppColors.lightTeal,
    success: AppColors.lightSuccess,
    like: AppColors.lightLike,
    danger: AppColors.lightDanger,
    folder: AppColors.lightFolder,
    miniPlayerGradient: [Color(0xFFE6E1FA), Color(0xFFDCE6F2)],
    moodAccents: [
      AppColors.lightAccent,
      AppColors.lightAmber,
      AppColors.lightTeal,
      AppColors.lightLike,
    ],
  );

  /// Scaffold background of library tabs, editors, settings.
  final Color bg;

  /// Music player background.
  final Color bgPlayer;

  /// Queue screens background.
  final Color bgQueue;

  /// Lyrics background.
  final Color bgLyrics;

  /// Audiobook player background (warm).
  final Color bgBook;

  /// Modal barrier behind bottom sheets (≈0.62).
  final Color scrim;

  /// Standard card / input fill.
  final Color surface1;

  /// Info / outlined card.
  final Color surfaceInset;

  /// Border of surfaceInset cards.
  final Color surfaceInsetBorder;

  /// Neutral chip, secondary button, icon tile.
  final Color surface2;

  /// Bottom-sheet body.
  final Color sheet;

  /// Tiles / preset buttons inside sheets.
  final Color sheetTile;

  /// Inner card inside a sheet.
  final Color sheetCard;

  /// Chips/buttons/dividers on queue screens.
  final Color queueChip;

  /// Cards on queue screen.
  final Color queueCard;

  /// Dashed border of queue empty-state card.
  final Color queueCardBorder;

  /// Purple-tinted card (now playing row etc.).
  final Color accentCard;

  /// Chips / bar tracks inside accentCard.
  final Color accentCardInner;

  /// Warm notice card.
  final Color warnCard;

  /// Text on warnCard.
  final Color warnText;

  /// Cards & control dock on book player.
  final Color bookCard;

  /// Swipe-to-delete background.
  final Color swipeDelete;

  /// Context chips over gradients.
  final Color glass;

  /// Player bottom control dock.
  final Color glassDock;

  /// Row separators, card borders.
  final Color divider;

  /// Top border of the bottom navigation.
  final Color navBorder;

  /// Thin progress-bar tracks.
  final Color track;

  /// Slider tracks, idle input border.
  final Color sliderTrack;

  /// Unchecked checkbox border, dashed tile border.
  final Color outline;

  /// Sheet drag handle; switch-off track.
  final Color grabber;

  /// Primary text & icons.
  final Color textPrimary;

  /// Text on inverted / accent fills.
  final Color textOnLight;

  /// Bright secondary text.
  final Color textSecondaryStrong;

  /// Subtitles, meta, captions.
  final Color textSecondary;

  /// Overlines, hints, inactive nav.
  final Color textTertiary;

  /// Drag-handle icon.
  final Color textQuaternary;

  /// Subtitle on gradient/tinted cards.
  final Color textOnGradient;

  /// Secondary text/icons on player.
  final Color textPlayerSecondary;

  /// Context-chip text on player.
  final Color textGlassChip;

  /// Primary accent.
  final Color accent;

  /// Highlighted accent text.
  final Color accentLight;

  /// Text/icon on accentTint.
  final Color accentOnTint;

  /// Tinted accent button / chip background.
  final Color accentTint;

  /// Mood badge background (accent @ 0.18).
  final Color accentBadgeBg;

  /// Bars in per-track monthly chart.
  final Color accentMuted;

  /// Audiobooks accent, "new" share.
  final Color amber;

  /// «Новое для вас» badge background.
  final Color newBadgeBg;

  /// «Новое для вас» badge text.
  final Color newBadgeText;

  /// Secondary text on book screens.
  final Color bookTextSecondary;

  /// «ПРОДОЛЖИТЬ» overline.
  final Color bookOverline;

  /// Sleep-timer accent.
  final Color teal;

  /// Granted check circle.
  final Color success;

  /// Liked heart.
  final Color like;

  /// Destructive text.
  final Color danger;

  /// Folder icon colour.
  final Color folder;

  /// Mini-player background gradient.
  final List<Color> miniPlayerGradient;

  /// Mood accents (accent, amber, teal, like).
  final List<Color> moodAccents;

  @override
  OxwaldTokens copyWith({
    Color? bg,
    Color? bgPlayer,
    Color? bgQueue,
    Color? bgLyrics,
    Color? bgBook,
    Color? scrim,
    Color? surface1,
    Color? surfaceInset,
    Color? surfaceInsetBorder,
    Color? surface2,
    Color? sheet,
    Color? sheetTile,
    Color? sheetCard,
    Color? queueChip,
    Color? queueCard,
    Color? queueCardBorder,
    Color? accentCard,
    Color? accentCardInner,
    Color? warnCard,
    Color? warnText,
    Color? bookCard,
    Color? swipeDelete,
    Color? glass,
    Color? glassDock,
    Color? divider,
    Color? navBorder,
    Color? track,
    Color? sliderTrack,
    Color? outline,
    Color? grabber,
    Color? textPrimary,
    Color? textOnLight,
    Color? textSecondaryStrong,
    Color? textSecondary,
    Color? textTertiary,
    Color? textQuaternary,
    Color? textOnGradient,
    Color? textPlayerSecondary,
    Color? textGlassChip,
    Color? accent,
    Color? accentLight,
    Color? accentOnTint,
    Color? accentTint,
    Color? accentBadgeBg,
    Color? accentMuted,
    Color? amber,
    Color? newBadgeBg,
    Color? newBadgeText,
    Color? bookTextSecondary,
    Color? bookOverline,
    Color? teal,
    Color? success,
    Color? like,
    Color? danger,
    Color? folder,
    List<Color>? miniPlayerGradient,
    List<Color>? moodAccents,
  }) {
    return OxwaldTokens(
      bg: bg ?? this.bg,
      bgPlayer: bgPlayer ?? this.bgPlayer,
      bgQueue: bgQueue ?? this.bgQueue,
      bgLyrics: bgLyrics ?? this.bgLyrics,
      bgBook: bgBook ?? this.bgBook,
      scrim: scrim ?? this.scrim,
      surface1: surface1 ?? this.surface1,
      surfaceInset: surfaceInset ?? this.surfaceInset,
      surfaceInsetBorder: surfaceInsetBorder ?? this.surfaceInsetBorder,
      surface2: surface2 ?? this.surface2,
      sheet: sheet ?? this.sheet,
      sheetTile: sheetTile ?? this.sheetTile,
      sheetCard: sheetCard ?? this.sheetCard,
      queueChip: queueChip ?? this.queueChip,
      queueCard: queueCard ?? this.queueCard,
      queueCardBorder: queueCardBorder ?? this.queueCardBorder,
      accentCard: accentCard ?? this.accentCard,
      accentCardInner: accentCardInner ?? this.accentCardInner,
      warnCard: warnCard ?? this.warnCard,
      warnText: warnText ?? this.warnText,
      bookCard: bookCard ?? this.bookCard,
      swipeDelete: swipeDelete ?? this.swipeDelete,
      glass: glass ?? this.glass,
      glassDock: glassDock ?? this.glassDock,
      divider: divider ?? this.divider,
      navBorder: navBorder ?? this.navBorder,
      track: track ?? this.track,
      sliderTrack: sliderTrack ?? this.sliderTrack,
      outline: outline ?? this.outline,
      grabber: grabber ?? this.grabber,
      textPrimary: textPrimary ?? this.textPrimary,
      textOnLight: textOnLight ?? this.textOnLight,
      textSecondaryStrong: textSecondaryStrong ?? this.textSecondaryStrong,
      textSecondary: textSecondary ?? this.textSecondary,
      textTertiary: textTertiary ?? this.textTertiary,
      textQuaternary: textQuaternary ?? this.textQuaternary,
      textOnGradient: textOnGradient ?? this.textOnGradient,
      textPlayerSecondary: textPlayerSecondary ?? this.textPlayerSecondary,
      textGlassChip: textGlassChip ?? this.textGlassChip,
      accent: accent ?? this.accent,
      accentLight: accentLight ?? this.accentLight,
      accentOnTint: accentOnTint ?? this.accentOnTint,
      accentTint: accentTint ?? this.accentTint,
      accentBadgeBg: accentBadgeBg ?? this.accentBadgeBg,
      accentMuted: accentMuted ?? this.accentMuted,
      amber: amber ?? this.amber,
      newBadgeBg: newBadgeBg ?? this.newBadgeBg,
      newBadgeText: newBadgeText ?? this.newBadgeText,
      bookTextSecondary: bookTextSecondary ?? this.bookTextSecondary,
      bookOverline: bookOverline ?? this.bookOverline,
      teal: teal ?? this.teal,
      success: success ?? this.success,
      like: like ?? this.like,
      danger: danger ?? this.danger,
      folder: folder ?? this.folder,
      miniPlayerGradient: miniPlayerGradient ?? this.miniPlayerGradient,
      moodAccents: moodAccents ?? this.moodAccents,
    );
  }

  @override
  OxwaldTokens lerp(covariant OxwaldTokens? other, double t) {
    if (other == null) return this;
    Color c(Color a, Color b) => Color.lerp(a, b, t)!;
    List<Color> l(List<Color> a, List<Color> b) => [
      for (var i = 0; i < a.length && i < b.length; i++) c(a[i], b[i]),
    ];
    return OxwaldTokens(
      bg: c(bg, other.bg),
      bgPlayer: c(bgPlayer, other.bgPlayer),
      bgQueue: c(bgQueue, other.bgQueue),
      bgLyrics: c(bgLyrics, other.bgLyrics),
      bgBook: c(bgBook, other.bgBook),
      scrim: c(scrim, other.scrim),
      surface1: c(surface1, other.surface1),
      surfaceInset: c(surfaceInset, other.surfaceInset),
      surfaceInsetBorder: c(surfaceInsetBorder, other.surfaceInsetBorder),
      surface2: c(surface2, other.surface2),
      sheet: c(sheet, other.sheet),
      sheetTile: c(sheetTile, other.sheetTile),
      sheetCard: c(sheetCard, other.sheetCard),
      queueChip: c(queueChip, other.queueChip),
      queueCard: c(queueCard, other.queueCard),
      queueCardBorder: c(queueCardBorder, other.queueCardBorder),
      accentCard: c(accentCard, other.accentCard),
      accentCardInner: c(accentCardInner, other.accentCardInner),
      warnCard: c(warnCard, other.warnCard),
      warnText: c(warnText, other.warnText),
      bookCard: c(bookCard, other.bookCard),
      swipeDelete: c(swipeDelete, other.swipeDelete),
      glass: c(glass, other.glass),
      glassDock: c(glassDock, other.glassDock),
      divider: c(divider, other.divider),
      navBorder: c(navBorder, other.navBorder),
      track: c(track, other.track),
      sliderTrack: c(sliderTrack, other.sliderTrack),
      outline: c(outline, other.outline),
      grabber: c(grabber, other.grabber),
      textPrimary: c(textPrimary, other.textPrimary),
      textOnLight: c(textOnLight, other.textOnLight),
      textSecondaryStrong: c(textSecondaryStrong, other.textSecondaryStrong),
      textSecondary: c(textSecondary, other.textSecondary),
      textTertiary: c(textTertiary, other.textTertiary),
      textQuaternary: c(textQuaternary, other.textQuaternary),
      textOnGradient: c(textOnGradient, other.textOnGradient),
      textPlayerSecondary: c(textPlayerSecondary, other.textPlayerSecondary),
      textGlassChip: c(textGlassChip, other.textGlassChip),
      accent: c(accent, other.accent),
      accentLight: c(accentLight, other.accentLight),
      accentOnTint: c(accentOnTint, other.accentOnTint),
      accentTint: c(accentTint, other.accentTint),
      accentBadgeBg: c(accentBadgeBg, other.accentBadgeBg),
      accentMuted: c(accentMuted, other.accentMuted),
      amber: c(amber, other.amber),
      newBadgeBg: c(newBadgeBg, other.newBadgeBg),
      newBadgeText: c(newBadgeText, other.newBadgeText),
      bookTextSecondary: c(bookTextSecondary, other.bookTextSecondary),
      bookOverline: c(bookOverline, other.bookOverline),
      teal: c(teal, other.teal),
      success: c(success, other.success),
      like: c(like, other.like),
      danger: c(danger, other.danger),
      folder: c(folder, other.folder),
      miniPlayerGradient: l(miniPlayerGradient, other.miniPlayerGradient),
      moodAccents: l(moodAccents, other.moodAccents),
    );
  }
}

/// Shortcut: `context.tokens.accent`.
extension OxwaldTokensContext on BuildContext {
  /// Custom design tokens of the current theme (dark tokens as fallback).
  OxwaldTokens get tokens =>
      Theme.of(this).extension<OxwaldTokens>() ?? OxwaldTokens.dark;
}
