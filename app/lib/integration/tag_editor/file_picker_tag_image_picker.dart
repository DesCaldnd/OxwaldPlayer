import 'dart:io';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';

import '../../features/tag_editor/tag_editor_ports.dart';

/// Picks a single image file; injectable for unit tests.
typedef TagImageFilePicker = Future<PlatformFile?> Function();

/// [TagImagePicker] over `file_picker`: reads via [PlatformFile.readAsBytes] and falls back to reading
/// [PlatformFile.path] from disk.
class FilePickerTagImagePicker implements TagImagePicker {
  const FilePickerTagImagePicker({TagImageFilePicker? pickFile}) : _pickFile = pickFile;

  final TagImageFilePicker? _pickFile;

  static Future<PlatformFile?> _defaultPickFile() => FilePicker.pickFile(type: FileType.image);

  @override
  Future<Uint8List?> pickImage() async {
    final PlatformFile? file;
    try {
      file = await (_pickFile ?? _defaultPickFile)();
    } on Object {
      return null;
    }
    if (file == null) return null;
    try {
      final bytes = await file.readAsBytes();
      if (bytes.isNotEmpty) return bytes;
    } on Object {
      // Fall through to disk path fallback.
    }
    final path = file.path;
    if (path != null && path.isNotEmpty) {
      try {
        final data = await File(path).readAsBytes();
        return data.isNotEmpty ? data : null;
      } on Object {
        return null;
      }
    }
    return null;
  }
}
