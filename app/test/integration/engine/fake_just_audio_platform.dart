import 'dart:async';

import 'package:just_audio_platform_interface/just_audio_platform_interface.dart';

/// In-memory just_audio platform: records requests and lets tests push playback events.
class FakeJustAudioPlatform extends JustAudioPlatform {
  final List<FakePlatformPlayer> players = [];
  final List<String> disposed = [];

  /// When set, `load` throws for sources whose uri contains this text.
  String? failUriContaining;

  int _sessionId = 100;

  @override
  Future<AudioPlayerPlatform> init(InitRequest request) async {
    final p = FakePlatformPlayer(request.id, this, sessionId: _sessionId++);
    players.add(p);
    return p;
  }

  @override
  Future<DisposePlayerResponse> disposePlayer(DisposePlayerRequest request) async {
    disposed.add(request.id);
    return DisposePlayerResponse();
  }

  @override
  Future<DisposeAllPlayersResponse> disposeAllPlayers(DisposeAllPlayersRequest request) async =>
      DisposeAllPlayersResponse();
}

/// One fake native player.
class FakePlatformPlayer extends AudioPlayerPlatform {
  FakePlatformPlayer(super.id, this.platform, {required this.sessionId});

  final FakeJustAudioPlatform platform;
  final int sessionId;
  final _events = StreamController<PlaybackEventMessage>.broadcast();

  /// Children of the loaded playlist.
  final List<IndexedAudioSourceMessage> children = [];
  final List<String> calls = [];
  final List<double> volumes = [];
  double? speed;
  double? pitch;
  bool playing = false;
  int? usage;
  int index = 0;
  Duration position = Duration.zero;
  Duration? duration = const Duration(minutes: 3);
  ProcessingStateMessage state = ProcessingStateMessage.idle;

  double? get volume => volumes.isEmpty ? null : volumes.last;

  /// Uris (with clip suffix) of the playlist children.
  List<String> get uris => [for (final c in children) describe(c)];

  static String describe(IndexedAudioSourceMessage m) {
    if (m is ClippingAudioSourceMessage) {
      return '${m.child.uri}[${m.start?.inMilliseconds}-${m.end?.inMilliseconds}]';
    }
    return (m as UriAudioSourceMessage).uri;
  }

  @override
  Stream<PlaybackEventMessage> get playbackEventMessageStream => _events.stream;

  /// Pushes a playback event (fields default to the current fake state).
  void emit({ProcessingStateMessage? state, Duration? position, int? index, Duration? duration}) {
    if (state != null) this.state = state;
    if (position != null) this.position = position;
    if (index != null) this.index = index;
    if (duration != null) this.duration = duration;
    _broadcast();
  }

  /// Pushes a platform error.
  void fail(int code, String message) {
    _errorCode = code;
    _errorMessage = message;
    _broadcast();
  }

  int? _errorCode;
  String? _errorMessage;

  void _broadcast() => _events.add(
    PlaybackEventMessage(
      processingState: state,
      updateTime: DateTime.now(),
      updatePosition: position,
      bufferedPosition: position,
      duration: duration,
      icyMetadata: null,
      currentIndex: children.isEmpty ? null : index,
      androidAudioSessionId: sessionId,
      errorCode: _errorCode,
      errorMessage: _errorMessage,
    ),
  );

  @override
  Future<LoadResponse> load(LoadRequest request) async {
    calls.add('load');
    final playlist = request.audioSourceMessage as ConcatenatingAudioSourceMessage;
    children
      ..clear()
      ..addAll(playlist.children.cast<IndexedAudioSourceMessage>());
    final fail = platform.failUriContaining;
    if (fail != null && uris.any((u) => u.contains(fail))) {
      state = ProcessingStateMessage.idle;
      throw Exception('cannot load');
    }
    index = request.initialIndex ?? 0;
    position = request.initialPosition ?? Duration.zero;
    state = ProcessingStateMessage.ready;
    _broadcast();
    return LoadResponse(duration: duration);
  }

  @override
  Future<PlayResponse> play(PlayRequest request) async {
    calls.add('play');
    playing = true;
    return PlayResponse();
  }

  @override
  Future<PauseResponse> pause(PauseRequest request) async {
    calls.add('pause');
    playing = false;
    _broadcast();
    return PauseResponse();
  }

  @override
  Future<SeekResponse> seek(SeekRequest request) async {
    calls.add('seek ${request.position?.inMilliseconds}');
    position = request.position ?? Duration.zero;
    if (request.index != null) index = request.index!;
    _broadcast();
    return SeekResponse();
  }

  @override
  Future<SetVolumeResponse> setVolume(SetVolumeRequest request) async {
    volumes.add(request.volume);
    return SetVolumeResponse();
  }

  @override
  Future<SetSpeedResponse> setSpeed(SetSpeedRequest request) async {
    speed = request.speed;
    return SetSpeedResponse();
  }

  @override
  Future<SetPitchResponse> setPitch(SetPitchRequest request) async {
    pitch = request.pitch;
    return SetPitchResponse();
  }

  @override
  Future<SetSkipSilenceResponse> setSkipSilence(SetSkipSilenceRequest request) async => SetSkipSilenceResponse();

  @override
  Future<SetLoopModeResponse> setLoopMode(SetLoopModeRequest request) async => SetLoopModeResponse();

  @override
  Future<SetShuffleModeResponse> setShuffleMode(SetShuffleModeRequest request) async => SetShuffleModeResponse();

  @override
  Future<SetShuffleOrderResponse> setShuffleOrder(SetShuffleOrderRequest request) async => SetShuffleOrderResponse();

  @override
  Future<SetAutomaticallyWaitsToMinimizeStallingResponse> setAutomaticallyWaitsToMinimizeStalling(
    SetAutomaticallyWaitsToMinimizeStallingRequest request,
  ) async => SetAutomaticallyWaitsToMinimizeStallingResponse();

  @override
  Future<SetAndroidAudioAttributesResponse> setAndroidAudioAttributes(SetAndroidAudioAttributesRequest request) async {
    usage = request.usage;
    return SetAndroidAudioAttributesResponse();
  }

  @override
  Future<ConcatenatingInsertAllResponse> concatenatingInsertAll(ConcatenatingInsertAllRequest request) async {
    calls.add('insert ${request.index}');
    children.insertAll(request.index, request.children.cast<IndexedAudioSourceMessage>());
    return ConcatenatingInsertAllResponse();
  }

  @override
  Future<ConcatenatingRemoveRangeResponse> concatenatingRemoveRange(ConcatenatingRemoveRangeRequest request) async {
    calls.add('remove ${request.startIndex}-${request.endIndex}');
    children.removeRange(request.startIndex, request.endIndex);
    if (index >= request.endIndex) {
      index -= request.endIndex - request.startIndex;
    }
    _broadcast();
    return ConcatenatingRemoveRangeResponse();
  }

  @override
  Future<DisposeResponse> dispose(DisposeRequest request) async {
    calls.add('dispose');
    await _events.close();
    return DisposeResponse();
  }
}
