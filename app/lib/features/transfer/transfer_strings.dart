import 'package:oxwald_transfer/oxwald_transfer.dart' show groupThousands;

/// 18420 → «18 420».
String countNumber(int n) => groupThousands(n);

/// «45%».
String percent(double f) => '${(f * 100).round()}%';

/// Last path segment of a folder.
String folderName(String path) {
  final parts = path.split('/').where((s) => s.isNotEmpty).toList();
  return parts.isEmpty ? path : parts.last;
}
