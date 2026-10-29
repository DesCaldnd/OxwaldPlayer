
import 'oxwald_platform_platform_interface.dart';

class OxwaldPlatform {
  Future<String?> getPlatformVersion() {
    return OxwaldPlatformPlatform.instance.getPlatformVersion();
  }
}
