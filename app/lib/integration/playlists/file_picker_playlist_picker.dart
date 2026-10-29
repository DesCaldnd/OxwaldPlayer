import 'package:file_picker/file_picker.dart';

import '../../features/playlists/playlists_ports.dart';

/// [PlaylistFilePicker] over the system picker. Thin platform glue (not unit-tested).
// coverage:ignore-file
class FilePickerPlaylistPicker implements PlaylistFilePicker {
  const FilePickerPlaylistPicker();

  @override
  Future<String?> pickPlaylistFile() async =>
      (await FilePicker.pickFile(type: FileType.custom, allowedExtensions: const ['m3u', 'm3u8']))?.path;

  @override
  Future<String?> pickExportDirectory() => FilePicker.getDirectoryPath();

  @override
  Future<String?> pickCoverImage() async => (await FilePicker.pickFile(type: FileType.image))?.path;
}
