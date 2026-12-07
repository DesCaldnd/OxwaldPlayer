import 'package:flutter/widgets.dart';

import 'app_dimens.dart';

/// Where scrollable content must stop so its last row is never covered.
///
/// Inside the tab shell the `Scaffold` already lays the body out *above* the mini player and the bottom nav (and
/// strips their inset from [MediaQuery]), so only the breathing gap is left. On pushed (root) screens there is no
/// shell, so the system navigation bar / gesture inset from [MediaQuery.padding] is added. One helper covers both.
extension ContentInsets on BuildContext {
  /// Bottom inset of the system UI under this screen (0 inside the shell).
  double get contentSystemBottom => MediaQuery.paddingOf(this).bottom;

  /// Padding after the last row of a vertical scrollable: system inset + [gap].
  double contentBottomOf([double gap = AppSpacing.s24]) => contentSystemBottom + gap;

  /// [contentBottomOf] with the default gap.
  double get contentBottomPadding => contentBottomOf();
}
