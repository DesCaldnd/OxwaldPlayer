import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Image source for «Из галереи» (the integration binds it to the system picker).
abstract interface class TagImagePicker {
  /// JPEG/PNG bytes of the chosen image; null when cancelled.
  Future<Uint8List?> pickImage();
}

/// Default: nothing can be picked.
class NoTagImagePicker implements TagImagePicker {
  const NoTagImagePicker();

  @override
  Future<Uint8List?> pickImage() async => null;
}

final tagImagePickerProvider = Provider<TagImagePicker>((ref) => const NoTagImagePicker());
