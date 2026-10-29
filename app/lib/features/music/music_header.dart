import 'package:flutter/material.dart';

import '../../ui/theme/app_theme.dart';

/// What a header-sensitive widget depends on.
enum MusicHeaderAspect {
  /// The header widget itself (rebuilds the app bar sliver).
  content,

  /// Only the header's height (list offsets, alphabet index position).
  extent,
}

/// Hands the header of the music tab to the scroll view of the visible grouping.
///
/// The header is the first sliver of that scroll view ([MusicHeaderSliver]): a floating + snapping app bar for the
/// root header (it hides when scrolling down and returns at once when scrolling up) and a pinned one while searching
/// or selecting. A scope without a [header] (artist / album pages) adds no sliver.
///
/// An [InheritedModel], so the lists depend on the [extent] only and are not rebuilt when the header content changes.
class MusicHeaderScope extends InheritedModel<MusicHeaderAspect> {
  const MusicHeaderScope({
    super.key,
    required this.header,
    required this.extent,
    required this.pinned,
    required super.child,
  });

  /// Header content, laid out in a box of exactly [extent] logical pixels (status bar inset included).
  final Widget? header;

  /// Header height at the current text scale.
  final double extent;

  /// Header stays on screen (search / multiselect) instead of floating.
  final bool pinned;

  static MusicHeaderScope? maybeOf(BuildContext context, MusicHeaderAspect aspect) =>
      InheritedModel.inheritFrom<MusicHeaderScope>(context, aspect: aspect);

  /// Height the header takes at the top of the scroll view (0 without a header).
  static double extentOf(BuildContext context) {
    final scope = maybeOf(context, MusicHeaderAspect.extent);
    return scope?.header == null ? 0 : scope!.extent;
  }

  /// Whether the header stays on screen.
  static bool pinnedOf(BuildContext context) => maybeOf(context, MusicHeaderAspect.extent)?.pinned ?? false;

  @override
  bool updateShouldNotify(MusicHeaderScope oldWidget) =>
      header != oldWidget.header || extent != oldWidget.extent || pinned != oldWidget.pinned;

  @override
  bool updateShouldNotifyDependent(MusicHeaderScope oldWidget, Set<MusicHeaderAspect> dependencies) =>
      (dependencies.contains(MusicHeaderAspect.content) && header != oldWidget.header) ||
      (dependencies.contains(MusicHeaderAspect.extent) &&
          (extent != oldWidget.extent || pinned != oldWidget.pinned || (header == null) != (oldWidget.header == null)));
}

/// First sliver of every scroll view of the music tab: the header from [MusicHeaderScope].
///
/// Floating + snap for the root header; pinned while searching / selecting. When the header height changes (root header
/// -> search bar) the scroll offset follows it, so the rows do not jump under the finger.
class MusicHeaderSliver extends StatefulWidget {
  const MusicHeaderSliver({super.key});

  @override
  State<MusicHeaderSliver> createState() => _MusicHeaderSliverState();
}

class _MusicHeaderSliverState extends State<MusicHeaderSliver> {
  double? _extent;

  void _followExtent(double extent) {
    final previous = _extent;
    _extent = extent;
    if (previous == null || previous == extent) return;
    final position = Scrollable.maybeOf(context)?.position;
    if (position == null || !position.hasPixels || position.pixels <= 0) return;
    final target = (position.pixels + extent - previous).clamp(0.0, double.infinity);
    position.correctBy(target - position.pixels);
  }

  @override
  Widget build(BuildContext context) {
    final scope = MusicHeaderScope.maybeOf(context, MusicHeaderAspect.content);
    final header = scope?.header;
    if (scope == null || header == null) {
      _extent = null;
      return const SliverToBoxAdapter();
    }
    _followExtent(scope.extent);
    final pinned = scope.pinned;
    return SliverAppBar(
      primary: false,
      automaticallyImplyLeading: false,
      toolbarHeight: scope.extent,
      pinned: pinned,
      floating: !pinned,
      snap: !pinned,
      elevation: 0,
      scrolledUnderElevation: 0,
      backgroundColor: context.tokens.bg,
      surfaceTintColor: Colors.transparent,
      flexibleSpace: header,
    );
  }
}

/// Header + a message (loading / empty / error state) that fills the rest of the viewport.
class MusicHeaderedMessage extends StatelessWidget {
  const MusicHeaderedMessage({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => CustomScrollView(
    slivers: [
      const MusicHeaderSliver(),
      SliverFillRemaining(hasScrollBody: false, child: child),
    ],
  );
}

/// Metrics of the music header at the current text scale.
class MusicHeaderMetrics {
  const MusicHeaderMetrics._();

  /// Top inset of the header: status bar + a little air.
  static double top(BuildContext context) => MediaQuery.paddingOf(context).top + AppSpacing.s4;

  /// Row of chips + search / sort buttons.
  static double chipsRow(BuildContext context) {
    final chip = _line(context, AppTypography.chipSelected) + AppSpacing.s8;
    return _max(AppSizes.hitTarget, _max(chip, AppSizes.segmentChipHeight) + AppSpacing.s4 + AppSpacing.s4);
  }

  /// Thin line «600 треков · 40 ч» + shuffle / wave buttons.
  static double summaryRow(BuildContext context) =>
      _max(summaryButton, _line(context, AppTypography.meta) + AppSpacing.s4);

  /// Side of the compact shuffle / wave buttons.
  static const double summaryButton = 40;

  /// Analysis strip: tiny text + a 3 px progress line.
  static double analysisStrip(BuildContext context) =>
      _line(context, AppTypography.micro) + AppSpacing.s4 + analysisLine + AppSpacing.s2;

  /// Thickness of the analysis progress line.
  static const double analysisLine = 3;

  /// Content height of the search bar.
  static double searchContent(BuildContext context) =>
      _max(52, _line(context, AppTypography.body) + AppSpacing.s28) + AppSpacing.s4;

  /// Content height of the multiselect bar.
  static double selectionContent(BuildContext context) =>
      _max(AppSizes.hitTarget + AppSpacing.s8, _line(context, AppTypography.appBarTitle) + AppSpacing.s16) +
      AppSpacing.s4;

  /// Heights of the parts of the root header, measured once so the header and its sliver extent agree.
  static MusicRootHeights rootHeights(BuildContext context) => MusicRootHeights(
    top: top(context),
    chips: chipsRow(context),
    summary: summaryRow(context),
    analysis: analysisStrip(context),
  );

  static double _max(double a, double b) => a > b ? a : b;

  /// One line of [style] at the current text scale. Text inside the header sits under the `Material` of the
  /// `Scaffold`, whose default style is the theme's `bodyMedium`; the screen measures from above that `Material`.
  static double _line(BuildContext context, TextStyle style) {
    final painter = TextPainter(
      text: TextSpan(text: 'Ag', style: (Theme.of(context).textTheme.bodyMedium ?? const TextStyle()).merge(style)),
      textDirection: TextDirection.ltr,
      textScaler: MediaQuery.textScalerOf(context),
      maxLines: 1,
    )..layout();
    final h = painter.height;
    painter.dispose();
    return h;
  }
}

/// Heights of the rows of the root header.
class MusicRootHeights {
  const MusicRootHeights({required this.top, required this.chips, required this.summary, required this.analysis});

  final double top;
  final double chips;
  final double summary;
  final double analysis;

  /// Air under the chips when there is no summary row.
  static const double gap = AppSpacing.s4;

  /// Total height of the header with / without the summary row and the analysis strip.
  double total({required bool summary, required bool analysis}) =>
      top + chips + (summary ? this.summary : gap) + (analysis ? this.analysis : 0);
}
