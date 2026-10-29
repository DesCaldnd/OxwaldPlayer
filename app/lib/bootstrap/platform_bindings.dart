import 'package:oxwald_context/oxwald_context.dart' show CountryPort;
import 'package:oxwald_library/oxwald_library.dart';
import 'package:oxwald_platform/oxwald_platform.dart';

import '../domain/equalizer.dart';
import '../features/onboarding/onboarding_ports.dart';
import '../integration/library/file_deleter.dart';
import 'feature_wiring.dart';

/// Every platform service the app talks to (Android plugin channels in production, fakes in tests).
class PlatformBindings {
  const PlatformBindings({
    required this.focus,
    required this.output,
    required this.mediaStore,
    required this.tags,
    required this.permissions,
    this.extractCover,
    this.country,
    this.location,
    this.fileDeleter = const IoFileDeleter(),
    this.equalizer = const NoopEqualizerEngine(),
    this.mediaFiles,
  });

  /// The `oxwald_platform` method/event channel implementations.
  factory PlatformBindings.channels() {
    final tags = TagReaderPlatform();
    return PlatformBindings(
      focus: MethodChannelAudioFocus(),
      output: EventChannelOutputDevice(),
      mediaStore: MediaStorePlatform(),
      tags: tags,
      permissions: PlatformPermissionsPort(),
      extractCover: tags.extractCover,
      fileDeleter: MediaFilesDeleter(),
      equalizer: PlatformEqualizerEngine(),
      mediaFiles: MediaFilesPlatform(),
      location: ChannelLocationPlatform(),
    );
  }

  final AudioFocusPlatform focus;
  final OutputDevicePlatform output;
  final MediaStorePort mediaStore;
  final TagReaderPort tags;
  final PermissionsPort permissions;

  /// Extracts the embedded picture of an audio file to a cached image file; returns its path.
  final Future<String?> Function(String path, {int maxPx})? extractCover;

  /// Country override (by default the country comes from [location]).
  final CountryPort? country;

  /// Coarse location, country and the location permission (null: place and weather stay unknown).
  final LocationPlatform? location;

  /// Deletes audio files (MediaStore delete request in production; `dart:io` by default).
  final FileDeleter fileDeleter;

  /// Native equalizer (no-op by default).
  final EqualizerEngine equalizer;

  /// Tag writing / file operations (null: tag editor writes fail gracefully).
  final MediaFilesPlatform? mediaFiles;
}
