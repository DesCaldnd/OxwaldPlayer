/// OxwaldPlayer ML: log-mel front-end (native C++ via dart:ffi, with a pure-Dart fallback),
/// resampling to 16 kHz mono and analysis fragment placement (spec §7.1); the factorization machine
/// `ctx(c)` (spec §8.4, native C++ training with a bit-compatible pure-Dart reference).
library;

export 'src/fm/context_model.dart';
export 'src/fm/dart_fm.dart' show DartFm;
export 'src/fm/factorization_machine.dart';
export 'src/fm/fm_bindings.dart';
export 'src/fm/fm_trainer.dart';
export 'src/fm/native_fm.dart';

export 'src/mel/dart_mel_frontend.dart' show DartMelFrontend, fragmentOffsets, resampledLength;
export 'src/mel/mel_frontend.dart';
export 'src/native/native_library.dart';
export 'src/native/native_mel_frontend.dart';
export 'src/native/oxw_native_bindings.dart';
