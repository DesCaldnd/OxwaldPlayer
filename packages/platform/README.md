# oxwald_platform

Android plugin (Kotlin) for OxwaldPlayer. Pure logic lives in plain Kotlin classes covered by JUnit
(`android/src/test`); Android classes are thin wrappers. Dart APIs talk to them over these channels:

| Channel | Dart API | Native |
|---|---|---|
| `oxwald/audio_focus`, `oxwald/audio_focus/events` | `MethodChannelAudioFocus` | `AudioFocusController`, `FocusPolicy` |
| `oxwald/output_device` | `EventChannelOutputDevice` | `OutputDeviceMonitor`, `OutputDeviceMapping` |
| `oxwald/media_store`, `oxwald/media_store/changes` | `MediaStorePlatform` (`MediaStorePort`) | `MediaStoreSource`, `MediaStoreRows` |
| `oxwald/permissions` | `StoragePermissions` | `StoragePermissions`, `PermissionPolicy` |
| `oxwald/tags` | `TagReaderPlatform` (`TagReaderPort`) | `TagReaderService`, `TagPipeline`, `JaudiotaggerReader`, `Mp4Parser` |
| `oxwald/media_files` | `MediaFilesPlatform` | `MediaFileOps`, `MediaConsent`, `MediaUriResolver`, `MediaPaths`, `FileBatch`, `JaudiotaggerWriter`, `TagEdit` |
| `oxwald/pcm` | `PcmDecoderPlatform` (`PcmDecoderPort` of oxwald_ml) | `PcmDecoder`, `PcmWindow`, `PcmConvert`, `PcmAccumulator` |

## MediaStore
`queryAudio({afterId, pageSize})` returns `{rows, lastId, hasMore}`: every `MediaStore.Audio.Media` row (music,
audiobooks, podcasts, ringtones; the scanner filters by duration) with `_ID > afterId`, 2000 rows per page by default
(at most 5000) to stay under the binder limit. The path is `_data`, or volume + `RELATIVE_PATH` + `DISPLAY_NAME`
when `_data` is empty. `changes` emits once per ContentObserver notification on `EXTERNAL_CONTENT_URI`.

## Permissions
The plugin manifest declares `READ_MEDIA_AUDIO`, `READ_EXTERNAL_STORAGE` (maxSdk 32), `MANAGE_EXTERNAL_STORAGE`
and `POST_NOTIFICATIONS`. `permanentlyDenied` is only reported as the result of `request()`.

## Tags
Per file: JAudioTagger 3.0.1 (mp3, flac, ogg, mp4/m4a/m4b/m4p, wma, wav, aiff, dsf/dff), else
MediaMetadataRetriever (ape, wv, opus, tta, mpc, ac3, dts…), else path-derived title/track. MP4 containers also go
through `Mp4Parser` (codec from the sample entry, e.g. ALAC; DRM from `drms`/`drmi`/`enca`/`sinf`; chapters from a
QuickTime chapter track, else Nero `chpl`). Lyrics: SYLT (as LRC) > USLT > `TXXX:LYRICS|USLT` for MP3,
`LYRICS`/`UNSYNCEDLYRICS` for FLAC/Vorbis, `©lyr` for MP4. Bitrate is in kbit/s. Reads run on a background pool;
`readTags` takes a batch of paths and returns one `{path, tags}` / `{path, error}` per path. `extractCover` writes a
≤ 512 px JPEG into `cacheDir/covers` and returns its path.

R8: `android/consumer-proguard-rules.pro` keeps JAudioTagger (reflective frame-body loading).

## Tag writing and deletion (§10.2)
`writeTags({edits: [{path, fields, cover?, removeCover?}]})` / `deleteFiles({paths})` → one
`{path, ok, code?, error?}` per input (`code`: `declined`, `not_found`, `unsupported`, `failed`). Fields: `title`,
`artist`, `albumArtist`, `album`, `genre` (String), `year`, `trackNo`, `discNo` (int); a present key with null removes
the field, absent keys are kept. Cover: bytes replace every picture (front cover; FLAC/Vorbis dimensions parsed from
the JPEG/PNG header), `removeCover` deletes them.

- API ≤ 29 (`WRITE_EXTERNAL_STORAGE`, maxSdk 29 — on API 29 the app also needs `requestLegacyExternalStorage`) or
  "All files access": JAudioTagger edits the file in place; `File.delete`.
- API 30+: paths are resolved to MediaStore URIs (`_data`, then volume + `RELATIVE_PATH` + `DISPLAY_NAME`) and ONE
  `createWriteRequest` / `createDeleteRequest` dialog covers the batch (`startIntentSenderForResult` through
  `ActivityAware`). JAudioTagger needs a seekable `File`, so each original is copied to `cacheDir/tag_edit`, edited and
  re-parsed there, then streamed back with `openOutputStream(uri, "wt")`. **Risk**: "wt" truncates the original before
  the copy-back; a crash, kill or full disk mid-copy leaves it truncated (the edited copy is removed in `finally`, so
  it is not recoverable from the cache either). Mitigations: free space is checked first, the original is only opened
  for writing after the edited copy was written and verified, and the byte count of the write-back is checked. Files
  not in MediaStore fall back to direct `File` access (app-owned only). Declining the dialog marks those files
  `declined`; nothing is written.
- Afterwards `MediaScannerConnection.scanFile` refreshes MediaStore for the files that succeeded.

`MediaFilesPlatform.delete(paths) → Set<String>` has the app's `FileDeleter` contract (gone = deleted or absent).
`resolveUris({paths})` → `{path: content URI}`.

## PCM decoding (§7.1 step 1)
`decode({path, startMs, durationMs})` → `{pcm, sampleRate, channels}`: MediaExtractor seeks to the previous sync
sample, MediaCodec decodes, frames before `startMs` are dropped and decoding stops when the window (≤ 12 s) is full.
16-bit, 8-bit, float, 24-bit packed and 32-bit PCM outputs (`KEY_PCM_ENCODING`) become interleaved floats in [-1, 1]
at the source rate/channel count. `pcm` is little-endian float32 bytes, viewed as a `Float32List` on the Dart side
without a copy when aligned. Two background threads, 20 s timeout per call; errors `bad_args`, `not_found`,
`unsupported`, `timeout`, `decode_failed` (→ `PcmDecodeException`).

## Tests
- Kotlin: `cd app/android && ./gradlew :oxwald_platform:testDebugUnitTest` (fixtures in
  `android/src/test/resources/tags` were generated with ffmpeg; `synced.mp3` got its USLT/SYLT frames via
  JAudioTagger). `TagWriterTest` writes to copies of them (mp3, flac, m4a, ogg) through the same `JaudiotaggerWriter`
  code paths (in place and via a cache copy) and reads them back.
- Dart: `flutter test --coverage` in this package.
