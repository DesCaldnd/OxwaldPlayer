import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import 'oxwald_platform_platform_interface.dart';

/// An implementation of [OxwaldPlatformPlatform] that uses method channels.
class MethodChannelOxwaldPlatform extends OxwaldPlatformPlatform {
  /// The method channel used to interact with the native platform.
  @visibleForTesting
  final methodChannel = const MethodChannel('oxwald_platform');

  @override
  Future<String?> getPlatformVersion() async {
    final version = await methodChannel.invokeMethod<String>(
      'getPlatformVersion',
    );
    return version;
  }
}
