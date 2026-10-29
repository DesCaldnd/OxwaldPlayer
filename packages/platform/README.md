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

## Tests
- Kotlin: `cd app/android && ./gradlew :oxwald_platform:testDebugUnitTest` (fixtures in
  `android/src/test/resources/tags` were generated with ffmpeg; `synced.mp3` got its USLT/SYLT frames via JAudioTagger).
- Dart: `flutter test --coverage` in this package.
