import 'package:plugin_platform_interface/plugin_platform_interface.dart';

import 'oxwald_platform_method_channel.dart';

abstract class OxwaldPlatformPlatform extends PlatformInterface {
  /// Constructs a OxwaldPlatformPlatform.
  OxwaldPlatformPlatform() : super(token: _token);

  static final Object _token = Object();

  static OxwaldPlatformPlatform _instance = MethodChannelOxwaldPlatform();

  /// The default instance of [OxwaldPlatformPlatform] to use.
  ///
  /// Defaults to [MethodChannelOxwaldPlatform].
  static OxwaldPlatformPlatform get instance => _instance;

  /// Platform-specific implementations should set this with their own
  /// platform-specific class that extends [OxwaldPlatformPlatform] when
  /// they register themselves.
  static set instance(OxwaldPlatformPlatform instance) {
    PlatformInterface.verifyToken(instance, _token);
    _instance = instance;
  }

  Future<String?> getPlatformVersion() {
    throw UnimplementedError('platformVersion() has not been implemented.');
  }
}
