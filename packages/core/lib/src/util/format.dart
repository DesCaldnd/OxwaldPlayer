/// "3:41", "1:02:05".
String formatDuration(int ms) {
  if (ms < 0) ms = 0;
  final s = ms ~/ 1000;
  final h = s ~/ 3600, m = (s % 3600) ~/ 60, sec = s % 60;
  final ss = sec.toString().padLeft(2, '0');
  return h > 0 ? '$h:${m.toString().padLeft(2, '0')}:$ss' : '$m:$ss';
}

/// Speed label "1,25×" with Russian decimal comma (§5.2).
String formatSpeed(double speed, {String decimalSeparator = ','}) {
  var s = speed.toStringAsFixed(2);
  if (s.endsWith('0')) s = s.substring(0, s.length - 1);
  return '${s.replaceAll('.', decimalSeparator)}×';
}
