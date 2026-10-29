import 'package:audio_service/audio_service.dart';

import 'media_mapping.dart';
import 'oxwald_audio_handler.dart';

/// Notification channel of the playback service.
const playbackChannelId = 'com.oxwald.player.playback';
const playbackChannelName = 'Воспроизведение';

/// audio_service configuration of OxwaldPlayer.
const oxwaldAudioServiceConfig = AudioServiceConfig(
  androidNotificationChannelId: playbackChannelId,
  androidNotificationChannelName: playbackChannelName,
  androidNotificationIcon: MediaIcons.small,
  androidNotificationOngoing: false,
  androidStopForegroundOnPause: true,
  androidResumeOnClick: true,
  fastForwardInterval: Duration(seconds: 10),
  rewindInterval: Duration(seconds: 10),
);

/// Starts the MediaSession / foreground service with [builder]'s handler. Call once, after the PlaybackFacade
/// exists (MainActivity must extend AudioServiceActivity).
Future<OxwaldAudioHandler> initMediaSession(OxwaldAudioHandler Function() builder) =>
    AudioService.init(builder: builder, config: oxwaldAudioServiceConfig);
