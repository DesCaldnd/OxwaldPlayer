import 'package:audio_service/audio_service.dart' as svc;
import 'package:oxwald_core/oxwald_core.dart';
import 'package:oxwald_player/oxwald_player.dart';

import '../../domain/playback.dart';

/// Custom MediaSession action names.
abstract final class MediaActions {
  static const like = 'like';
  static const dislike = 'dislike';
}

/// Notification drawables (app/android/app/src/main/res/drawable).
abstract final class MediaIcons {
  static const like = 'drawable/ic_oxw_like';
  static const liked = 'drawable/ic_oxw_like_filled';
  static const dislike = 'drawable/ic_oxw_dislike';
  static const disliked = 'drawable/ic_oxw_dislike_filled';
  static const small = 'drawable/ic_stat_oxwald';
}

/// Texts of the notification (content descriptions and the sleep-timer subtitle). Defaults are Russian; the app can
/// pass localized ones.
class MediaSessionStrings {
  const MediaSessionStrings({
    this.like = 'Нравится',
    this.dislike = 'Не нравится',
    this.previous = 'Назад',
    this.play = 'Играть',
    this.pause = 'Пауза',
    this.next = 'Далее',
    this.sleepIn = _sleepIn,
    this.sleepTracks = _sleepTracks,
    this.sleepEndOfTrack = 'Сон: в конце трека',
  });

  final String like;
  final String dislike;
  final String previous;
  final String play;
  final String pause;
  final String next;

  /// Formatted remaining time (see [formatSleepRemaining]) → subtitle part.
  final String Function(String remaining) sleepIn;

  /// Tracks left → subtitle part.
  final String Function(int tracks) sleepTracks;
  final String sleepEndOfTrack;

  static String _sleepIn(String remaining) => 'Сон через $remaining';
  static String _sleepTracks(int tracks) => 'Сон: ещё $tracks тр.';
}

/// `12 мин` while a minute or more is left (minutes rounded up, so the notification changes once a minute),
/// `0:45` in the last minute, `1 ч 05 мин` beyond an hour.
String formatSleepRemaining(Duration d) {
  if (d < const Duration(minutes: 1)) {
    final s = d.inSeconds < 0 ? 0 : d.inSeconds;
    return '0:${s.toString().padLeft(2, '0')}';
  }
  final minutes = (d.inSeconds + 59) ~/ 60;
  if (minutes < 60) return '$minutes мин';
  return '${minutes ~/ 60} ч ${(minutes % 60).toString().padLeft(2, '0')} мин';
}

/// Sleep timer part of the notification subtitle; null when the timer is off.
String? sleepTimerText(SleepTimerState? t, MediaSessionStrings strings) {
  if (t == null || !t.active) return null;
  final remaining = t.remaining;
  if (remaining != null) return strings.sleepIn(formatSleepRemaining(remaining));
  final tracks = t.tracksRemaining;
  if (tracks != null && t.mode is SleepAfterTracks) return strings.sleepTracks(tracks);
  return strings.sleepEndOfTrack;
}

/// Default cover mapping: file covers become `file://` URIs; embedded pictures need a resolver from the app.
Uri? defaultArtUri(Track t) {
  final ref = t.coverRef;
  if (ref == null || !ref.startsWith('/')) return null;
  return Uri.file(ref);
}

svc.Rating ratingFor(Rating r) => switch (r) {
  Rating.like => const svc.Rating.newThumbRating(true),
  Rating.dislike => const svc.Rating.newThumbRating(false),
  Rating.none => const svc.Rating.newUnratedRating(svc.RatingStyle.thumbUpDown),
};

Rating ratingFromSession(svc.Rating r) {
  if (!r.isRated()) return Rating.none;
  if (r.getRatingStyle() == svc.RatingStyle.heart) return r.hasHeart() ? Rating.like : Rating.none;
  return r.isThumbUp() ? Rating.like : Rating.dislike;
}

/// MediaItem of [track] (also used by Bluetooth AVRCP / Android Auto for metadata).
svc.MediaItem mediaItemFor(
  Track track, {
  int? durationMs,
  Rating rating = Rating.none,
  String? sleepText,
  int? uid,
  Uri? Function(Track) artUri = defaultArtUri,
}) {
  final artist = track.displayArtist;
  final subtitle = sleepText == null
      ? artist
      : artist.isEmpty
      ? sleepText
      : '$artist · $sleepText';
  final d = durationMs != null && durationMs > 0 ? durationMs : track.durationMs;
  return svc.MediaItem(
    id: uid == null ? 'track:${track.id}' : 'queue:$uid',
    title: track.title.isEmpty ? track.fileName : track.title,
    artist: artist.isEmpty ? null : artist,
    album: track.album.isEmpty ? null : track.album,
    genre: track.genre.isEmpty ? null : track.genre,
    duration: d > 0 ? Duration(milliseconds: d) : null,
    artUri: artUri(track),
    displaySubtitle: subtitle.isEmpty ? null : subtitle,
    rating: ratingFor(rating),
    extras: {'trackId': track.id, 'uid': ?uid},
  );
}

/// Current MediaItem of [s]; null when nothing is loaded.
svc.MediaItem? currentMediaItem(
  PlaybackSnapshot s, {
  MediaSessionStrings strings = const MediaSessionStrings(),
  Uri? Function(Track) artUri = defaultArtUri,
}) {
  final t = s.current;
  if (t == null) return null;
  return mediaItemFor(
    t,
    durationMs: s.durationMs,
    rating: s.rating,
    sleepText: sleepTimerText(s.sleepTimer, strings),
    uid: s.queue?.current?.uid,
    artUri: artUri,
  );
}

/// Queue published to the session: the current item plus the next one only when the queue view allows it — a
/// concealed (hidden) queue never exposes the next track (§6.3) unless the user added it themselves.
List<svc.MediaItem> sessionQueue(
  PlaybackSnapshot s, {
  Track? Function(int trackId)? trackLookup,
  MediaSessionStrings strings = const MediaSessionStrings(),
  Uri? Function(Track) artUri = defaultArtUri,
}) {
  final cur = currentMediaItem(s, strings: strings, artUri: artUri);
  if (cur == null) return const [];
  final next = s.queue?.visibleNext;
  final nextTrack = next == null || trackLookup == null ? null : trackLookup(next.trackId);
  return [cur, if (nextTrack != null && next != null) mediaItemFor(nextTrack, uid: next.uid, artUri: artUri)];
}

/// Notification buttons: dislike, previous, play/pause, next, like.
List<svc.MediaControl> controlsFor(PlaybackSnapshot s, MediaSessionStrings strings) => [
  svc.MediaControl.custom(
    androidIcon: s.rating == Rating.dislike ? MediaIcons.disliked : MediaIcons.dislike,
    label: strings.dislike,
    name: MediaActions.dislike,
  ),
  svc.MediaControl(
    androidIcon: svc.MediaControl.skipToPrevious.androidIcon,
    label: strings.previous,
    action: svc.MediaAction.skipToPrevious,
  ),
  if (s.playing)
    svc.MediaControl(
      androidIcon: svc.MediaControl.pause.androidIcon,
      label: strings.pause,
      action: svc.MediaAction.pause,
    )
  else
    svc.MediaControl(androidIcon: svc.MediaControl.play.androidIcon, label: strings.play, action: svc.MediaAction.play),
  svc.MediaControl(
    androidIcon: svc.MediaControl.skipToNext.androidIcon,
    label: strings.next,
    action: svc.MediaAction.skipToNext,
  ),
  svc.MediaControl.custom(
    androidIcon: s.rating == Rating.like ? MediaIcons.liked : MediaIcons.like,
    label: strings.like,
    name: MediaActions.like,
  ),
];

/// Compact (collapsed notification) buttons: previous, play/pause, next.
const compactActionIndices = [1, 2, 3];

const sessionSystemActions = {
  svc.MediaAction.seek,
  svc.MediaAction.seekForward,
  svc.MediaAction.seekBackward,
  svc.MediaAction.playPause,
  svc.MediaAction.skipToNext,
  svc.MediaAction.skipToPrevious,
  svc.MediaAction.setRating,
  svc.MediaAction.setRepeatMode,
  svc.MediaAction.setShuffleMode,
  svc.MediaAction.setSpeed,
};

svc.AudioServiceRepeatMode repeatModeFor(RepeatMode m) => switch (m) {
  RepeatMode.off => svc.AudioServiceRepeatMode.none,
  RepeatMode.one => svc.AudioServiceRepeatMode.one,
  RepeatMode.all => svc.AudioServiceRepeatMode.all,
};

RepeatMode repeatModeFromSession(svc.AudioServiceRepeatMode m) => switch (m) {
  svc.AudioServiceRepeatMode.none => RepeatMode.off,
  svc.AudioServiceRepeatMode.one => RepeatMode.one,
  svc.AudioServiceRepeatMode.all || svc.AudioServiceRepeatMode.group => RepeatMode.all,
};

svc.AudioServiceShuffleMode shuffleModeFor(QueueOrder o) =>
    o == QueueOrder.shuffle ? svc.AudioServiceShuffleMode.all : svc.AudioServiceShuffleMode.none;

QueueOrder orderFromSession(svc.AudioServiceShuffleMode m) =>
    m == svc.AudioServiceShuffleMode.none ? QueueOrder.sequential : QueueOrder.shuffle;

/// Full session PlaybackState of [s] at [now].
svc.PlaybackState playbackStateFor(
  PlaybackSnapshot s, {
  required DateTime now,
  MediaSessionStrings strings = const MediaSessionStrings(),
}) => svc.PlaybackState(
  controls: controlsFor(s, strings),
  androidCompactActionIndices: compactActionIndices,
  systemActions: sessionSystemActions,
  processingState: s.current == null
      ? svc.AudioProcessingState.idle
      : s.buffering
      ? svc.AudioProcessingState.buffering
      : svc.AudioProcessingState.ready,
  playing: s.playing,
  updatePosition: Duration(milliseconds: s.positionMs),
  bufferedPosition: Duration(milliseconds: s.positionMs),
  speed: s.speed,
  updateTime: now,
  repeatMode: repeatModeFor(s.repeat),
  shuffleMode: shuffleModeFor(s.order),
  queueIndex: s.current == null ? null : 0,
);

/// Whether [next] differs from [last] in anything but the naturally advancing position: a position that drifts from
/// the extrapolated one by more than [tolerance] (seek, stall) also counts.
bool playbackStateChanged(
  svc.PlaybackState? last,
  svc.PlaybackState next, {
  Duration tolerance = const Duration(milliseconds: 1500),
}) {
  if (last == null) return true;
  if (last.processingState != next.processingState ||
      last.playing != next.playing ||
      last.speed != next.speed ||
      last.repeatMode != next.repeatMode ||
      last.shuffleMode != next.shuffleMode ||
      last.queueIndex != next.queueIndex) {
    return true;
  }
  final lc = last.controls;
  final nc = next.controls;
  if (lc.length != nc.length) return true;
  for (var i = 0; i < lc.length; i++) {
    if (lc[i].androidIcon != nc[i].androidIcon || lc[i].action != nc[i].action) return true;
  }
  var expected = last.updatePosition;
  if (last.playing && last.processingState == svc.AudioProcessingState.ready) {
    expected += (next.updateTime.difference(last.updateTime)) * last.speed;
  }
  return (next.updatePosition - expected).abs() > tolerance;
}

/// Identity of what the notification shows for a MediaItem (MediaItem equality only compares ids).
String mediaItemKey(svc.MediaItem? m) => m == null
    ? ''
    : [m.id, m.title, m.artist, m.album, m.duration?.inMilliseconds, m.artUri, m.displaySubtitle, m.rating].join('|');
