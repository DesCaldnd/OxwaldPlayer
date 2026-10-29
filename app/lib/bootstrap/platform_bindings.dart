import 'package:oxwald_context/oxwald_context.dart' show CountryPort;
import 'package:oxwald_library/oxwald_library.dart';
import 'package:oxwald_platform/oxwald_platform.dart';

import '../features/onboarding/onboarding_ports.dart';
import '../integration/library/file_deleter.dart';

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
    this.fileDeleter = const IoFileDeleter(),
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
    );
  }

  final AudioFocusPlatform focus;
  final OutputDevicePlatform output;
  final MediaStorePort mediaStore;
  final TagReaderPort tags;
  final PermissionsPort permissions;

  /// Extracts the embedded picture of an audio file to a cached image file; returns its path.
  final Future<String?> Function(String path)? extractCover;

  /// Network country ISO (none on the platform channel yet).
  final CountryPort? country;

  /// Deletes audio files (MediaStore delete request once the platform exposes it; `dart:io` until then).
  final FileDeleter fileDeleter;
}
