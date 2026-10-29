import 'package:flutter/painting.dart';
import 'package:intl/intl.dart';
import 'package:oxwald_core/oxwald_core.dart';

import '../../l10n/l10n.dart';

/// Locale-aware number formatting used by the player and its sheets.
extension PlayerFormat on AppLocalizations {
  String get _decimalSeparator => NumberFormat.decimalPattern(localeName).symbols.DECIMAL_SEP;

  /// Speed with at least one decimal: «1,0×», «1,25×» (dock, big readout).
  String speedLabel(double speed) => formatSpeed(speed, decimalSeparator: _decimalSeparator);

  /// Speed without trailing zeros: «2×», «1,5×», «0,25×» (presets, ticks).
  String speedCompact(double speed) => commonSpeed(decimalCompact(speed));

  /// «1,5», «2», «0,25».
  String decimalCompact(double v) {
    var s = v.toStringAsFixed(2);
    while (s.contains('.') && (s.endsWith('0') || s.endsWith('.'))) {
      s = s.substring(0, s.length - 1);
    }
    return s.replaceAll('.', _decimalSeparator);
  }

  /// «−3:00».
  String remainingLabel(int ms) => commonRemainingTime(formatDuration(ms));

  /// Sleep-timer preset label: «15 мин», «1 ч», «1,5 ч».
  String timerPresetLabel(int minutes) {
    if (minutes < 60) return commonDurationM(minutes);
    if (minutes % 60 == 0) return commonDurationH(minutes ~/ 60);
    return playerTimerHours(decimalCompact(minutes / 60));
  }
}

/// Weight override that also moves the variable-font `wght` axis.
extension TextStyleWeight on TextStyle {
  TextStyle withWeight(int weight) => copyWith(
    fontWeight: FontWeight.values[(weight ~/ 100) - 1],
    fontVariations: [FontVariation.weight(weight.toDouble())],
  );
}
