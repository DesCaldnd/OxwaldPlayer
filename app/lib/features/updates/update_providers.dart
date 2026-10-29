import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'update_checker.dart';

/// Overridden in main() with a dart:io/http based implementation (and in tests with fakes).
final updateHttpProvider = Provider<HttpGetPort>((ref) => throw UnimplementedError('override'));

final updateKvProvider = Provider<UpdateKvPort>((ref) => MemoryUpdateKv());

/// Installed version name (package_info_plus), overridden in main().
final currentVersionProvider = Provider<String>((ref) => '0.0.0');

/// Device ABIs in preference order (from Build.SUPPORTED_ABIS), overridden in main().
final deviceAbisProvider = Provider<List<String>>((ref) => const ['arm64-v8a']);

/// Opens the APK URL (url_launcher `launchUrl(..., mode: externalApplication)`), overridden in main().
final urlOpenerProvider = Provider<UrlOpener>(
  (ref) =>
      (_) async => false,
);

final updateCheckerProvider = Provider<UpdateChecker>(
  (ref) => UpdateChecker(
    http: ref.watch(updateHttpProvider),
    kv: ref.watch(updateKvProvider),
    currentVersion: ref.watch(currentVersionProvider),
    abis: ref.watch(deviceAbisProvider),
  ),
);

/// Rate-limited automatic check (once per 24 h); data is null when skipped, up to date or unavailable.
final availableUpdateProvider = FutureProvider<UpdateInfo?>((ref) async {
  final r = await ref.watch(updateCheckerProvider).check();
  return r.info;
});

/// Manual check for the settings button: ignores the rate limit; returns the full result.
final manualUpdateCheckProvider = Provider<Future<UpdateCheckResult> Function()>(
  (ref) =>
      () => ref.read(updateCheckerProvider).check(force: true),
);
