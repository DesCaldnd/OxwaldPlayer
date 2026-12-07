import 'package:flutter/painting.dart';
import 'package:oxwald_design/oxwald_design.dart';

/// Shared Oxwald palette and colors specific to Player screens.
/// Use `context.tokens` for the current brightness and Material You accent.
abstract final class AppColors {
  static const _dark = OxwaldColors.dark;
  static const _light = OxwaldColors.light;
  static const _playerDark = OxwaldAccents.player;
  static final _playerLight = _playerDark.forBrightness(_light.brightness);

  /// Scaffold background of library tabs, editors, settings.
  static final Color bg = _dark.bg;

  /// Music player background.
  static const Color bgPlayer = Color(0xFF0D0B1A);

  /// Queue screens background.
  static const Color bgQueue = Color(0xFF121019);

  /// Lyrics background.
  static const Color bgLyrics = Color(0xFF14102A);

  /// Audiobook player background (warm).
  static const Color bgBook = Color(0xFF15110E);

  /// Modal barrier behind bottom sheets (≈0.62).
  static final Color scrim = _dark.scrim;

  /// Standard card / input fill.
  static final Color surface1 = _dark.surface1;

  /// Info / outlined card.
  static final Color surfaceInset = _dark.surfaceInset;

  /// Border of surfaceInset cards.
  static final Color surfaceInsetBorder = _dark.divider;

  /// Neutral chip, secondary button, icon tile.
  static final Color surface2 = _dark.surface2;

  /// Bottom-sheet body.
  static final Color sheet = _dark.sheet;

  /// Tiles / preset buttons inside sheets.
  static final Color sheetTile = _dark.sheetTile;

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
  static final Color divider = _dark.divider;

  /// Top border of the bottom navigation.
  static final Color navBorder = _dark.divider;

  /// Thin progress-bar tracks.
  static final Color track = _dark.track;

  /// Slider tracks, idle input border.
  static final Color sliderTrack = _dark.track;

  /// Unchecked checkbox border, dashed tile border.
  static final Color outline = _dark.outline;

  /// Sheet drag handle; switch-off track.
  static final Color grabber = _dark.grabber;

  /// Primary text & icons.
  static final Color textPrimary = _dark.textPrimary;

  /// Text on inverted / accent fills.
  static final Color textOnLight = _playerDark.onAccent;

  /// Bright secondary text.
  static final Color textSecondaryStrong = _dark.textSecondary;

  /// Subtitles, meta, captions.
  static final Color textSecondary = _dark.textTertiary;

  /// Overlines, hints, inactive nav.
  static final Color textTertiary = _dark.textMuted;

  /// Drag-handle icon.
  static final Color textQuaternary = _dark.textDisabled;

  /// Subtitle on gradient/tinted cards.
  static const Color textOnGradient = Color(0xFFC9C6D6);

  /// Secondary text/icons on player.
  static const Color textPlayerSecondary = Color(0xFFCFCBE3);

  /// Context-chip text on player.
  static const Color textGlassChip = Color(0xFFE4E1F0);

  /// Primary accent.
  static final Color accent = _playerDark.accent;

  /// Highlighted accent text.
  static final Color accentLight = _playerDark.accentLight;

  /// Text/icon on accentTint.
  static final Color accentOnTint = _playerDark.accentLight;

  /// Tinted accent button / chip background.
  static final Color accentTint = _playerDark.accentTint;

  /// Mood badge background (accent @ 0.18).
  static final Color accentBadgeBg = accent.withValues(alpha: 0.18);

  /// Bars in per-track monthly chart.
  static const Color accentMuted = Color(0xFF6E6A8F);

  /// Audiobooks accent, "new" share.
  static final Color amber = _dark.warn;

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
  static final Color success = _dark.ok;

  /// Liked heart.
  static const Color like = Color(0xFFFF8FA3);

  /// Destructive text.
  static final Color danger = _dark.dangerInk;

  /// Folder icon colour.
  static const Color folder = Color(0xFFE2B86B);

  // Derived light palette.
  static final Color lightBg = _light.bg;
  static const Color lightBgPlayer = Color(0xFFF1EFFA);
  static const Color lightBgQueue = Color(0xFFF4F2F9);
  static const Color lightBgLyrics = Color(0xFFEFEBFB);
  static const Color lightBgBook = Color(0xFFF8F3EE);
  static final Color lightScrim = _light.scrim;
  static final Color lightSurface1 = _light.surface1;
  static final Color lightSurfaceInset = _light.surfaceInset;
  static final Color lightSurfaceInsetBorder = _light.divider;
  static final Color lightSurface2 = _light.surface2;
  static final Color lightSheet = _light.sheet;
  static final Color lightSheetTile = _light.sheetTile;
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
  static final Color lightDivider = _light.divider;
  static final Color lightNavBorder = _light.divider;
  static final Color lightTrack = _light.track;
  static final Color lightSliderTrack = _light.track;
  static final Color lightOutline = _light.outline;
  static final Color lightGrabber = _light.grabber;
  static final Color lightTextPrimary = _light.textPrimary;
  static final Color lightTextOnLight = _playerLight.onAccent;
  static final Color lightTextSecondaryStrong = _light.textSecondary;
  static final Color lightTextSecondary = _light.textTertiary;
  static final Color lightTextTertiary = _light.textMuted;
  static final Color lightTextQuaternary = _light.textDisabled;
  static const Color lightTextOnGradient = Color(0xFF4A4760);
  static const Color lightTextPlayerSecondary = Color(0xFF4E4A66);
  static const Color lightTextGlassChip = Color(0xFF2E2B3D);
  static final Color lightAccent = _playerLight.accent;
  static final Color lightAccentLight = _playerLight.accentLight;
  static final Color lightAccentOnTint = _playerLight.accentLight;
  static final Color lightAccentTint = _playerLight.accentTint;
  static final Color lightAccentBadgeBg = lightAccent.withValues(alpha: 0.18);
  static const Color lightAccentMuted = Color(0xFF9C98BD);
  static final Color lightAmber = _light.warn;
  static const Color lightNewBadgeBg = Color(0x2EB8670F);
  static const Color lightNewBadgeText = Color(0xFF8A4A08);
  static const Color lightBookTextSecondary = Color(0xFF6A5E52);
  static const Color lightBookOverline = Color(0xFF8A6232);
  static const Color lightTeal = Color(0xFF1F7F7D);
  static final Color lightSuccess = _light.ok;
  static const Color lightLike = Color(0xFFD13F62);
  static final Color lightDanger = _light.dangerInk;
  static const Color lightFolder = Color(0xFFB8862A);

  /// Mini-player background gradient (100°).
  static const List<Color> miniPlayerGradient = [Color(0xFF2B2546), Color(0xFF1E2A3A)];

  /// Default player ambient blob colours c1, c2, c3.
  static const List<Color> ambientBlobs = [Color(0xFF5A45C8), Color(0xFF1F5C7A), Color(0xFF7A3E8F)];

  /// Alternative c1 blob colours.
  static const List<Color> ambientAlternatives = [Color(0xFFE07A3F), Color(0xFF2F9C8E), Color(0xFFC2364A)];

  /// Mood-map dots / mood accents: accent, amber, teal, like.
  static final List<Color> moodAccents = List.unmodifiable([accent, amber, teal, like]);

  /// Scan progress gradient (90°).
  static final List<Color> scanGradient = List.unmodifiable([accent, amber]);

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
  static const List<Color> smartEvening = [Color(0xFF6E6A8F), Color(0xFF1F3A5C)];
  static const List<Color> smartUnplayed = [Color(0xFFFFB86B), Color(0xFF8A4A1E)];
}
