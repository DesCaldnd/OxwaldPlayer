// Colour tokens: keep in sync with docs/design/DESIGN.md §1.1.
import 'package:flutter/painting.dart';

/// Raw colour tokens from DESIGN.md (dark, the default) plus a derived light
/// palette (`light*`). Widgets should read colours through [OxwaldTokens]
/// (`context.tokens`) so that light mode and Material You work.
abstract final class AppColors {
  /// Scaffold background of library tabs, editors, settings.
  static const Color bg = Color(0xFF0E0E12);

  /// Music player background.
  static const Color bgPlayer = Color(0xFF0D0B1A);

  /// Queue screens background.
  static const Color bgQueue = Color(0xFF121019);

  /// Lyrics background.
  static const Color bgLyrics = Color(0xFF14102A);

  /// Audiobook player background (warm).
  static const Color bgBook = Color(0xFF15110E);

  /// Modal barrier behind bottom sheets (≈0.62).
  static const Color scrim = Color(0x9E050508);

  /// Standard card / input fill.
  static const Color surface1 = Color(0xFF17171D);

  /// Info / outlined card.
  static const Color surfaceInset = Color(0xFF15151B);

  /// Border of surfaceInset cards.
  static const Color surfaceInsetBorder = Color(0xFF24242C);

  /// Neutral chip, secondary button, icon tile.
  static const Color surface2 = Color(0xFF1C1C23);

  /// Bottom-sheet body.
  static const Color sheet = Color(0xFF1A1A21);

  /// Tiles / preset buttons inside sheets.
  static const Color sheetTile = Color(0xFF24242D);

  /// Inner card inside a sheet.
  static const Color sheetCard = Color(0xFF202028);

  /// Chips/buttons/dividers on queue screens.
  static const Color queueChip = Color(0xFF1E1C27);

  /// Cards on queue screen.
  static const Color queueCard = Color(0xFF1A1724);

  /// Dashed border of queue empty-state card.
  static const Color queueCardBorder = Color(0xFF3A3550);

  /// Purple-tinted card (now playing row etc.).
  static const Color accentCard = Color(0xFF221E33);

  /// Chips / bar tracks inside accentCard.
  static const Color accentCardInner = Color(0xFF2E2945);

  /// Warm notice card.
  static const Color warnCard = Color(0xFF2A2333);

  /// Text on warnCard.
  static const Color warnText = Color(0xFFE9D9B8);

  /// Cards & control dock on book player.
  static const Color bookCard = Color(0xFF221A14);

  /// Swipe-to-delete background.
  static const Color swipeDelete = Color(0xFF7A2738);

  /// Context chips over gradients.
  static const Color glass = Color(0x1AFFFFFF);

  /// Player bottom control dock.
  static const Color glassDock = Color(0x12FFFFFF);

  /// Row separators, card borders.
  static const Color divider = Color(0xFF24242C);

  /// Top border of the bottom navigation.
  static const Color navBorder = Color(0xFF1C1C23);

  /// Thin progress-bar tracks.
  static const Color track = Color(0xFF26262F);

  /// Slider tracks, idle input border.
  static const Color sliderTrack = Color(0xFF2C2C36);

  /// Unchecked checkbox border, dashed tile border.
  static const Color outline = Color(0xFF5A5A68);

  /// Sheet drag handle; switch-off track.
  static const Color grabber = Color(0xFF3A3A45);

  /// Primary text & icons.
  static const Color textPrimary = Color(0xFFF2F1F5);

  /// Text on inverted / accent fills.
  static const Color textOnLight = Color(0xFF0E0E12);

  /// Bright secondary text.
  static const Color textSecondaryStrong = Color(0xFFD6D4DE);

  /// Subtitles, meta, captions.
  static const Color textSecondary = Color(0xFFA9A7B4);

  /// Overlines, hints, inactive nav.
  static const Color textTertiary = Color(0xFF8E8C99);

  /// Drag-handle icon.
  static const Color textQuaternary = Color(0xFF6E6C7A);

  /// Subtitle on gradient/tinted cards.
  static const Color textOnGradient = Color(0xFFC9C6D6);

  /// Secondary text/icons on player.
  static const Color textPlayerSecondary = Color(0xFFCFCBE3);

  /// Context-chip text on player.
  static const Color textGlassChip = Color(0xFFE4E1F0);

  /// Primary accent.
  static const Color accent = Color(0xFFA79BFF);

  /// Highlighted accent text.
  static const Color accentLight = Color(0xFFC6BEFF);

  /// Text/icon on accentTint.
  static const Color accentOnTint = Color(0xFFD6D0FF);

  /// Tinted accent button / chip background.
  static const Color accentTint = Color(0xFF2A2448);

  /// Mood badge background (accent @ 0.18).
  static const Color accentBadgeBg = Color(0x2EA79BFF);

  /// Bars in per-track monthly chart.
  static const Color accentMuted = Color(0xFF6E6A8F);

  /// Audiobooks accent, "new" share.
  static const Color amber = Color(0xFFFFB86B);

  /// «Новое для вас» badge background.
  static const Color newBadgeBg = Color(0x2EFFB86B);

  /// «Новое для вас» badge text.
  static const Color newBadgeText = Color(0xFFFFD3A1);

  /// Secondary text on book screens.
  static const Color bookTextSecondary = Color(0xFFC9C0B6);

  /// «ПРОДОЛЖИТЬ» overline.
  static const Color bookOverline = Color(0xFFE9C9A1);

  /// Sleep-timer accent.
  static const Color teal = Color(0xFF5BC0BE);

  /// Granted check circle.
  static const Color success = Color(0xFF2F8F6F);

  /// Liked heart.
  static const Color like = Color(0xFFFF8FA3);

  /// Destructive text.
  static const Color danger = Color(0xFFFF9AAA);

  /// Folder icon colour.
  static const Color folder = Color(0xFFE2B86B);

  // Derived light palette.
  static const Color lightBg = Color(0xFFF7F6FA);
  static const Color lightBgPlayer = Color(0xFFF1EFFA);
  static const Color lightBgQueue = Color(0xFFF4F2F9);
  static const Color lightBgLyrics = Color(0xFFEFEBFB);
  static const Color lightBgBook = Color(0xFFF8F3EE);
  static const Color lightScrim = Color(0x66050508);
  static const Color lightSurface1 = Color(0xFFFFFFFF);
  static const Color lightSurfaceInset = Color(0xFFF0EFF5);
  static const Color lightSurfaceInsetBorder = Color(0xFFE0DFE7);
  static const Color lightSurface2 = Color(0xFFEBEAF1);
  static const Color lightSheet = Color(0xFFFFFFFF);
  static const Color lightSheetTile = Color(0xFFEFEEF4);
  static const Color lightSheetCard = Color(0xFFF4F3F8);
  static const Color lightQueueChip = Color(0xFFECE9F4);
  static const Color lightQueueCard = Color(0xFFF1EEF8);
  static const Color lightQueueCardBorder = Color(0xFFCFC8E6);
  static const Color lightAccentCard = Color(0xFFEDE9FB);
  static const Color lightAccentCardInner = Color(0xFFDCD5F7);
  static const Color lightWarnCard = Color(0xFFFBF3E4);
  static const Color lightWarnText = Color(0xFF6B5420);
  static const Color lightBookCard = Color(0xFFF1E8DF);
  static const Color lightSwipeDelete = Color(0xFFF6D3DA);
  static const Color lightGlass = Color(0x14000000);
  static const Color lightGlassDock = Color(0x0D000000);
  static const Color lightDivider = Color(0xFFE2E1E8);
  static const Color lightNavBorder = Color(0xFFE6E5EC);
  static const Color lightTrack = Color(0xFFE3E2EA);
  static const Color lightSliderTrack = Color(0xFFDAD9E2);
  static const Color lightOutline = Color(0xFF9A98A6);
  static const Color lightGrabber = Color(0xFFC9C8D2);
  static const Color lightTextPrimary = Color(0xFF16151C);
  static const Color lightTextOnLight = Color(0xFFFFFFFF);
  static const Color lightTextSecondaryStrong = Color(0xFF3A3946);
  static const Color lightTextSecondary = Color(0xFF5F5D6B);
  static const Color lightTextTertiary = Color(0xFF6F6D7B);
  static const Color lightTextQuaternary = Color(0xFF8D8B98);
  static const Color lightTextOnGradient = Color(0xFF4A4760);
  static const Color lightTextPlayerSecondary = Color(0xFF4E4A66);
  static const Color lightTextGlassChip = Color(0xFF2E2B3D);
  static const Color lightAccent = Color(0xFF6352D6);
  static const Color lightAccentLight = Color(0xFF5444C2);
  static const Color lightAccentOnTint = Color(0xFF3A2F9A);
  static const Color lightAccentTint = Color(0xFFE6E2FF);
  static const Color lightAccentBadgeBg = Color(0x2E6352D6);
  static const Color lightAccentMuted = Color(0xFF9C98BD);
  static const Color lightAmber = Color(0xFFB8670F);
  static const Color lightNewBadgeBg = Color(0x2EB8670F);
  static const Color lightNewBadgeText = Color(0xFF8A4A08);
  static const Color lightBookTextSecondary = Color(0xFF6A5E52);
  static const Color lightBookOverline = Color(0xFF8A6232);
  static const Color lightTeal = Color(0xFF1F7F7D);
  static const Color lightSuccess = Color(0xFF2F8F6F);
  static const Color lightLike = Color(0xFFD13F62);
  static const Color lightDanger = Color(0xFFC2364A);
  static const Color lightFolder = Color(0xFFB8862A);

  /// Mini-player background gradient (100°).
  static const List<Color> miniPlayerGradient = [
    Color(0xFF2B2546),
    Color(0xFF1E2A3A),
  ];

  /// Default player ambient blob colours c1, c2, c3.
  static const List<Color> ambientBlobs = [
    Color(0xFF5A45C8),
    Color(0xFF1F5C7A),
    Color(0xFF7A3E8F),
  ];

  /// Alternative c1 blob colours.
  static const List<Color> ambientAlternatives = [
    Color(0xFFE07A3F),
    Color(0xFF2F9C8E),
    Color(0xFFC2364A),
  ];

  /// Mood-map dots / mood accents: accent, amber, teal, like.
  static const List<Color> moodAccents = [accent, amber, teal, like];

  /// Scan progress gradient (90°).
  static const List<Color> scanGradient = [accent, amber];

  /// Placeholder cover gradient pairs (135°), picked by hash.
  static const List<List<Color>> coverGradients = [
    [Color(0xFF5B4BB5), Color(0xFF1F3A5C)],
    [Color(0xFFE58A4E), Color(0xFF7A2E4F)],
    [Color(0xFF3E8E9C), Color(0xFF1B2F4A)],
    [Color(0xFFB33A3A), Color(0xFF2A1218)],
    [Color(0xFFE0B44E), Color(0xFF8A4A1E)],
    [Color(0xFF6E6A8F), Color(0xFF1F3A5C)],
    [Color(0xFF2F9C8E), Color(0xFF1E2A3A)],
    [Color(0xFF8FA3B8), Color(0xFF2A3A4A)],
  ];

  /// Smart playlist gradients.
  static const List<Color> smartLiked = [Color(0xFFFF7A90), Color(0xFF7A2E4F)];
  static const List<Color> smartEvening = [
    Color(0xFF6E6A8F),
    Color(0xFF1F3A5C),
  ];
  static const List<Color> smartUnplayed = [
    Color(0xFFFFB86B),
    Color(0xFF8A4A1E),
  ];
}
