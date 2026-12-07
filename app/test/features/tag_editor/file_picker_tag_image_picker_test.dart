import 'dart:io';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:oxwald_app/integration/tag_editor/file_picker_tag_image_picker.dart';

final class _FakePlatformFile extends PlatformFile {
  _FakePlatformFile({
    required this.name,
    Uint8List? bytes,
    String? path,
    bool throwOnRead = false,
  }) : _bytes = bytes,
       _path = path,
       _throwOnRead = throwOnRead;

  @override
  final String name;
  final Uint8List? _bytes;
  final String? _path;
  final bool _throwOnRead;

  @override
  Uri get uri => _path != null ? Uri.file(_path) : Uri.parse('memory://$name');

  @override
  Never get xFile => throw UnimplementedError();

  @override
  int? lengthSync() => _bytes?.length;

  @override
  Future<int?> length() async => _bytes?.length;

  @override
  Future<Uint8List> readAsBytes() async {
    if (_throwOnRead) throw StateError('read failed');
    return _bytes ?? Uint8List(0);
  }

  @override
  Stream<Uint8List> readAsByteStream() async* {
    yield await readAsBytes();
  }
}

void main() {
  group('FilePickerTagImagePicker', () {
    test('returns bytes directly when PlatformFile.readAsBytes is non-empty', () async {
      final expected = Uint8List.fromList([0xFF, 0xD8, 0xFF, 0xE0]);
      final picker = FilePickerTagImagePicker(
        pickFile: () async => _FakePlatformFile(name: 'cover.jpg', bytes: expected),
      );
      expect(await picker.pickImage(), expected);
    });

    test('falls back to reading from PlatformFile.path when readAsBytes throws or is empty', () async {
      final dir = Directory.systemTemp.createTempSync('oxwald_img_pick_');
      addTearDown(() => dir.deleteSync(recursive: true));
      final imgBytes = Uint8List.fromList([0x89, 0x50, 0x4E, 0x47]);
      final file = File('${dir.path}/cover.png')..writeAsBytesSync(imgBytes);

      final fromThrow = FilePickerTagImagePicker(
        pickFile: () async => _FakePlatformFile(name: 'cover.png', path: file.path, throwOnRead: true),
      );
      expect(await fromThrow.pickImage(), imgBytes);

      final fromEmptyBytes = FilePickerTagImagePicker(
        pickFile: () async => _FakePlatformFile(name: 'cover.png', bytes: Uint8List(0), path: file.path),
      );
      expect(await fromEmptyBytes.pickImage(), imgBytes);
    });

    test('returns null when cancelled or file has no bytes/path', () async {
      final cancelled = FilePickerTagImagePicker(pickFile: () async => null);
      expect(await cancelled.pickImage(), isNull);

      final empty = FilePickerTagImagePicker(
        pickFile: () async => _FakePlatformFile(name: 'empty.jpg', bytes: Uint8List(0)),
      );
      expect(await empty.pickImage(), isNull);
    });

    test('returns null when path file is empty or missing, or picker throws', () async {
      final dir = Directory.systemTemp.createTempSync('oxwald_img_pick_empty_');
      addTearDown(() => dir.deleteSync(recursive: true));
      final emptyFile = File('${dir.path}/empty.jpg')..writeAsBytesSync(const []);

      final emptyDisk = FilePickerTagImagePicker(
        pickFile: () async => _FakePlatformFile(name: 'empty.jpg', path: emptyFile.path),
      );
      expect(await emptyDisk.pickImage(), isNull);

      final missingDisk = FilePickerTagImagePicker(
        pickFile: () async => _FakePlatformFile(name: 'missing.jpg', path: '${dir.path}/nope.jpg'),
      );
      expect(await missingDisk.pickImage(), isNull);

      final throwing = FilePickerTagImagePicker(pickFile: () => Future.error(StateError('picker failed')));
      expect(await throwing.pickImage(), isNull);
    });
  });
}
