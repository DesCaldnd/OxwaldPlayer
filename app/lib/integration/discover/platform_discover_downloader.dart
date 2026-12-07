import 'dart:io';

import 'package:oxwald_platform/oxwald_platform.dart';

import '../../domain/discover.dart';
import '../../features/discover/data/io_ports.dart';

/// [DiscoverDownloader] that commits downloaded audio through Android MediaStore (`oxwald/media_files`) on Android
/// (Scoped Storage) and falls back to direct file writes on other platforms.
class PlatformDiscoverDownloader implements DiscoverDownloader {
  PlatformDiscoverDownloader(
    MediaFilesPlatform mediaFiles, {
    HttpClient? client,
    Duration timeout = const Duration(seconds: 30),
    Directory? tempDir,
    bool? useMediaStore,
  }) : _inner = IoDiscoverDownloader(
         client: client,
         timeout: timeout,
         tempDir: tempDir,
         commit: (useMediaStore ?? Platform.isAndroid)
             ? ({required sourcePath, required relativeDir, required fileName}) => mediaFiles.saveDownloadedAudio(
                 sourcePath: sourcePath,
                 relativeDir: relativeDir,
                 fileName: fileName,
               )
             : null,
       );

  final IoDiscoverDownloader _inner;

  @override
  Future<void> download(Uri url, String destPath, {void Function(int received, int? total)? onProgress}) =>
      _inner.download(url, destPath, onProgress: onProgress);
}
