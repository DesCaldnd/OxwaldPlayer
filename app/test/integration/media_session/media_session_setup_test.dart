import 'dart:io';

import 'package:audio_service_platform_interface/audio_service_platform_interface.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:oxwald_app/domain/playback.dart';
import 'package:oxwald_app/integration/media_session/media_session_setup.dart';
import 'package:oxwald_app/integration/media_session/oxwald_audio_handler.dart';

import '../../fakes/fake_playback_facade.dart';

class FakeAudioServicePlatform extends AudioServicePlatform {
  ConfigureRequest? configured;
  final List<SetStateRequest> states = [];

  @override
  Future<void> configure(ConfigureRequest request) async => configured = request;

  @override
  Future<void> setState(SetStateRequest request) async => states.add(request);

  @override
  Future<void> setQueue(SetQueueRequest request) async {}

  @override
  Future<void> setMediaItem(SetMediaItemRequest request) async {}

  @override
  void setHandlerCallbacks(AudioHandlerCallbacks callbacks) {}
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('config uses the "Воспроизведение" channel', () {
    expect(oxwaldAudioServiceConfig.androidNotificationChannelName, 'Воспроизведение');
    expect(oxwaldAudioServiceConfig.androidNotificationChannelId, playbackChannelId);
    expect(oxwaldAudioServiceConfig.androidStopForegroundOnPause, isTrue);
  });

  test('initMediaSession configures audio_service', () async {
    final tmp = Directory.systemTemp.createTempSync('oxw_as');
    addTearDown(() => tmp.deleteSync(recursive: true));
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(
      const MethodChannel('plugins.flutter.io/path_provider'),
      (call) async => tmp.path,
    );
    final platform = FakeAudioServicePlatform();
    AudioServicePlatform.instance = platform;
    final facade = FakePlaybackFacade(initial: const PlaybackSnapshot());
    final handler = await initMediaSession(() => OxwaldAudioHandler(facade));
    await pumpEventQueue();
    expect(platform.configured!.config.androidNotificationChannelName, 'Воспроизведение');
    expect(platform.states, isNotEmpty);
    await handler.close();
  });
}
