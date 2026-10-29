import 'dart:ffi';
import 'dart:io';

/// File name of the native library on Linux / Android.
const String oxwNativeLibName = 'liboxw_native.so';

/// Environment variable overriding the host library path (tests, tools).
const String oxwNativeLibEnv = 'OXW_NATIVE_LIB';

/// Where to look for `liboxw_native`:
/// 1. an explicit [path];
/// 2. on Android: the bare file name (the APK ships it in `jniLibs/<abi>/`);
/// 3. `$OXW_NATIVE_LIB`;
/// 4. `native/build-host/liboxw_native.so` in [startDir] (default: the current directory) or any parent
///    (finds the repo build from `packages/ml` when running `dart test`).
List<String> nativeLibraryCandidates({
  String? path,
  bool? isAndroid,
  Map<String, String>? environment,
  String? startDir,
}) {
  if (path != null) return [path];
  if (isAndroid ?? Platform.isAndroid) return const [oxwNativeLibName];
  final env = environment ?? Platform.environment;
  final out = <String>[];
  final fromEnv = env[oxwNativeLibEnv];
  if (fromEnv != null && fromEnv.isNotEmpty) out.add(fromEnv);
  var dir = Directory(startDir ?? Directory.current.path).absolute;
  while (true) {
    final candidate = File('${dir.path}/native/build-host/$oxwNativeLibName');
    if (candidate.existsSync()) out.add(candidate.path);
    final parent = dir.parent;
    if (parent.path == dir.path) break;
    dir = parent;
  }
  return out;
}

/// Opens the first loadable candidate, or returns `null` when none can be opened.
DynamicLibrary? tryOpenNativeLibrary(List<String> candidates) {
  for (final c in candidates) {
    try {
      return DynamicLibrary.open(c);
    } on ArgumentError {
      // Not loadable here (missing file / wrong ABI): try the next candidate.
    }
  }
  return null;
}
