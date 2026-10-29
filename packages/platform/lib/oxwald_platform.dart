/// Android platform services for OxwaldPlayer: audio focus / call handling and output device monitoring (§5.3),
/// coarse location (LocationManager) and offline country, MediaStore listing, storage permissions, native tag reading (§3.1), tag writing / file deletion (§10.2) and PCM
/// decoding for the mood embedder (§7.1) and the native equalizer (§5.4).
library;

export 'src/audio_focus.dart';
export 'src/equalizer.dart';
export 'src/location.dart';
export 'src/media_files.dart';
export 'src/media_store.dart';
export 'src/output_device.dart';
export 'src/pcm_decoder.dart';
export 'src/storage_permissions.dart';
export 'src/tag_reader.dart';
