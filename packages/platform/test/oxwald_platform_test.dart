import 'package:flutter_test/flutter_test.dart';
import 'package:oxwald_platform/oxwald_platform.dart';
import 'package:oxwald_platform/oxwald_platform_platform_interface.dart';
import 'package:oxwald_platform/oxwald_platform_method_channel.dart';
import 'package:plugin_platform_interface/plugin_platform_interface.dart';

class MockOxwaldPlatformPlatform
    with MockPlatformInterfaceMixin
    implements OxwaldPlatformPlatform {
  @override
  Future<String?> getPlatformVersion() => Future.value('42');
}

void main() {
  final OxwaldPlatformPlatform initialPlatform = OxwaldPlatformPlatform.instance;

  test('$MethodChannelOxwaldPlatform is the default instance', () {
    expect(initialPlatform, isInstanceOf<MethodChannelOxwaldPlatform>());
  });

  test('getPlatformVersion', () async {
    OxwaldPlatform oxwaldPlatformPlugin = OxwaldPlatform();
    MockOxwaldPlatformPlatform fakePlatform = MockOxwaldPlatformPlatform();
    OxwaldPlatformPlatform.instance = fakePlatform;

    expect(await oxwaldPlatformPlugin.getPlatformVersion(), '42');
  });
}
