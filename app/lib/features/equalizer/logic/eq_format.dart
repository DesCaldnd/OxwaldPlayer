import 'package:intl/intl.dart';

/// «+6», «−3», «0», «+1,5» (locale decimal separator, real minus sign).
String formatDb(double db, String locale) {
  if (db == 0) return '0';
  final body = NumberFormat('0.#', locale).format(db.abs());
  return '${db > 0 ? '+' : '−'}$body';
}
