import 'package:flutter/painting.dart';
import 'package:oxwald_design/oxwald_design.dart';

/// Spacing scale from DESIGN.md §1.4.
abstract final class AppSpacing {
  static const double s2 = 2;
  static const double s4 = OxwaldSpacing.s4;
  static const double s6 = 6;
  static const double s8 = OxwaldSpacing.s8;
  static const double s10 = 10;
  static const double s12 = OxwaldSpacing.s12;
  static const double s14 = 14;
  static const double s16 = OxwaldSpacing.s16;
  static const double s18 = 18;
  static const double s20 = OxwaldSpacing.s20;
  static const double s22 = 22;
  static const double s24 = OxwaldSpacing.s24;
  static const double s28 = 28;
  static const double s32 = OxwaldSpacing.s32;

  /// Page horizontal gutter.
  static const double gutter = 20;

  /// Onboarding horizontal gutter.
  static const double gutterOnboarding = 24;

  /// Header top padding of tab roots (status bar included).
  static const double tabHeaderTop = 52;

  /// Header top padding of pushed screens.
  static const double pushedHeaderTop = 48;

  /// Header top padding of full players.
  static const double playerHeaderTop = 44;

  /// Bottom safe padding on screens without nav.
  static const double bottomSafe = 28;

  /// Cover ↔ text gap in rows.
  static const double rowGap = 12;

  /// Gap between chips.
  static const double chipGap = 8;
}

/// Corner radii from DESIGN.md §1.3.
abstract final class AppRadii {
  static const double r2 = 2;
  static const double r3 = 3;
  static const double r4 = 4;
  static const double r6 = OxwaldRadius.xs;
  static const double r7 = 7;
  static const double r8 = OxwaldRadius.sm;
  static const double r9 = 9;
  static const double r10 = 10;
  static const double r12 = OxwaldRadius.md;
  static const double r14 = OxwaldRadius.tile;
  static const double r16 = OxwaldRadius.button;
  static const double r18 = OxwaldRadius.card;
  static const double r20 = 20;
  static const double r22 = OxwaldRadius.dialog;
  static const double r24 = 24;

  /// Bottom-sheet top corners.
  static const BorderRadius sheet = BorderRadius.vertical(top: Radius.circular(r24));

  /// Fully rounded pill for any height.
  static const BorderRadius pill = OxwaldRadius.pillBorder;

  /// Convenience: circular [BorderRadius] of [r].
  static BorderRadius all(double r) => BorderRadius.all(Radius.circular(r));
}

/// Fixed dimensions from DESIGN.md §1.6 (used as minimums so that large
/// font scales can grow rows instead of overflowing).
abstract final class AppSizes {
  static const double trackRow = 60;
  static const double trackRowCompact = 56;
  static const double cover = 44;
  static const double miniPlayerHeight = 64;
  static const double miniPlayerArt = 48;
  static const double hitTarget = 44;
  static const double overflowButtonWidth = 36;
  static const double dragHandleWidth = 40;
  static const double segmentChipHeight = 36;
  static const double filterChipHeight = 34;
  static const double badgeHeight = 22;
  static const double checkbox = 24;
  static const double switchWidth = 44;
  static const double switchHeight = 26;
  static const double switchThumb = 20;
  static const double grabberWidth = 40;
  static const double grabberHeight = 4;
  static const double settingRow = 48;
  static const double settingRowWithCaption = 56;
  static const double iconL = 24;
  static const double iconM = 22;
  static const double iconS = 20;
  static const double iconXS = 18;
}
