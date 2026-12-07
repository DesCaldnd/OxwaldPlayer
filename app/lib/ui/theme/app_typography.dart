import 'package:flutter/painting.dart';
import 'package:oxwald_design/oxwald_design.dart';

/// Text roles from DESIGN.md §1.2. Styles carry no colour: colour comes from
/// the theme (`TextTheme`) or is applied with `copyWith(color: …)`.
///
/// Both bundled fonts are variable, so each style sets the `wght` axis via
/// [FontVariation] in addition to [FontWeight].
abstract final class AppTypography {
  /// Default family for everything.
  static const String onest = OxwaldTypography.fontFamily;

  /// Display family: tab-root titles, brand wordmark, big numeric readouts.
  static const String unbounded = 'Unbounded';

  static TextStyle _style(String family, double size, int weight, {double? letterSpacing, double? height}) {
    return TextStyle(
      fontFamily: family,
      package: family == onest ? OxwaldTypography.fontPackage : null,
      fontSize: size,
      fontWeight: FontWeight.values[(weight ~/ 100) - 1],
      fontVariations: [FontVariation.weight(weight.toDouble())],
      letterSpacing: letterSpacing,
      height: height,
    );
  }

  /// Unbounded 26/600, ls −0.5 — Музыка, Книги, Плейлисты, Обзор, Я.
  static final TextStyle tabTitle = _style(unbounded, 26, 600, letterSpacing: -0.5);

  /// Unbounded 22/600 — OxwaldPlayer wordmark.
  static final TextStyle brand = _style(unbounded, 22, 600);

  /// Unbounded 44/600, ls −1 — speed «1,25×», timer «30».
  static final TextStyle numericXL = _style(unbounded, 44, 600, letterSpacing: -1);

  /// Onest 26/700 lh 1.2 — onboarding h1.
  static final TextStyle displayTitle = _style(onest, 26, 700, height: 1.2);

  /// Onest 24/700 lh 1.3 — lyrics line.
  static final TextStyle lyricLine = _style(onest, 24, 700, height: 1.3);

  /// Onest 22/700 — player track title, stat tile value.
  static final TextStyle playerTitle = _style(onest, 22, 700);

  /// Onest 20/700 — «Очередь», book title.
  static final TextStyle screenTitle = _style(onest, 20, 700);

  /// Onest 18/600 — pushed-screen titles.
  static final TextStyle appBarTitle = _style(onest, 18, 600);

  /// Onest 18/700 — sheet titles, empty-state title.
  static final TextStyle sheetTitle = _style(onest, 18, 700);

  /// Onest 16/600 — section titles.
  static final TextStyle sectionTitle = _style(onest, 16, 600);

  /// Onest 16/700 — «continue» book title.
  static final TextStyle cardTitleL = _style(onest, 16, 700);

  /// Onest 15/500 — track/folder row title.
  static final TextStyle listTitle = _style(onest, 15, 500);

  /// Onest 15/600 — playlist/book/card row title.
  static final TextStyle listTitleStrong = _style(onest, 15, 600);

  /// Onest 15/400 — sheet labels, inputs, switch labels.
  static final TextStyle body = _style(onest, 15, 400);

  /// Onest 14.5/600 — card headings.
  static final TextStyle cardTitle = _style(onest, 14.5, 600);

  /// Onest 14.5/400 — settings rows.
  static final TextStyle rowLabel = _style(onest, 14.5, 400);

  /// Onest 14/500 — SegmentChips (unselected).
  static final TextStyle chip = _style(onest, 14, 500);

  /// Onest 14/600 — SegmentChips (selected).
  static final TextStyle chipSelected = _style(onest, 14, 600);

  /// Onest 14/600 — buttons.
  static final TextStyle button = _style(onest, 14, 600);

  /// Onest 14/600 — mini-player title.
  static final TextStyle miniTitle = _style(onest, 14, 600);

  /// Onest 13/400 — row subtitles, counters, small buttons.
  static final TextStyle meta = _style(onest, 13, 400);

  /// Onest 13/600 — small text buttons (e.g. «Все»).
  static final TextStyle metaStrong = _style(onest, 13, 600);

  /// Onest 12.5/400 lh 1.45 — descriptions and hints.
  static final TextStyle caption = _style(onest, 12.5, 400, height: 1.45);

  /// Onest 12/400 — small subtitles (mini-player, sheet rows).
  static final TextStyle small = _style(onest, 12, 400);

  /// Onest 12/600 ls 0.5 — UPPERCASE section headers.
  static final TextStyle overline = _style(onest, 12, 600, letterSpacing: 0.5);

  /// Onest 11.5/600 — badges, player overline.
  static final TextStyle badge = _style(onest, 11.5, 600);

  /// Onest 11.5/400 — inactive BottomNav label.
  static final TextStyle navLabel = _style(onest, 11.5, 400);

  /// Onest 11.5/600 — active BottomNav label.
  static final TextStyle navLabelActive = _style(onest, 11.5, 600);

  /// Onest 11/400 — control dock labels, chart axis.
  static final TextStyle dockLabel = _style(onest, 11, 400);

  /// Onest 10.5/600 — A–Z index, EQ freq labels.
  static final TextStyle micro = _style(onest, 10.5, 600);
}
