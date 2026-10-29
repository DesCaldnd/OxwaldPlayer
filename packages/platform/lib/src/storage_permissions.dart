import 'package:flutter/services.dart';

/// State of one permission.
enum PermissionState {
  granted,
  denied,

  /// Denied with "don't ask again": only [StoragePermissions.openAppSettings] can fix it. Android reports this only
  /// as the result of [StoragePermissions.request]; [StoragePermissions.status] says [denied] instead.
  permanentlyDenied,

  /// Does not exist on this Android version (notifications below 13, all-files access below 11).
  notApplicable;

  static PermissionState fromWire(Object? raw) =>
      values.where((v) => v.name == raw).firstOrNull ?? PermissionState.denied;

  /// Granted, or nothing to grant.
  bool get isSatisfied => this == granted || this == notApplicable;
}

/// Permissions the library scan and playback notification need.
class StoragePermissionStatus {
  const StoragePermissionStatus({
    required this.audio,
    required this.notifications,
    required this.manageAllFiles,
  });

  factory StoragePermissionStatus.fromMap(Object? raw) {
    final m = raw is Map ? raw : const {};
    return StoragePermissionStatus(
      audio: PermissionState.fromWire(m['audio']),
      notifications: PermissionState.fromWire(m['notifications']),
      manageAllFiles: PermissionState.fromWire(m['manageAllFiles']),
    );
  }

  /// READ_MEDIA_AUDIO (Android 13+) or READ_EXTERNAL_STORAGE (≤ 12): MediaStore listing and reading audio files.
  final PermissionState audio;

  /// POST_NOTIFICATIONS (Android 13+).
  final PermissionState notifications;

  /// MANAGE_EXTERNAL_STORAGE ("All files access", Android 11+): optional, for folders MediaStore does not index.
  final PermissionState manageAllFiles;

  /// The library can be scanned.
  bool get canScan => audio == PermissionState.granted;

  @override
  bool operator ==(Object other) =>
      other is StoragePermissionStatus &&
      other.audio == audio &&
      other.notifications == notifications &&
      other.manageAllFiles == manageAllFiles;

  @override
  int get hashCode => Object.hash(audio, notifications, manageAllFiles);

  @override
  String toString() =>
      'StoragePermissionStatus(audio: ${audio.name}, notifications: ${notifications.name}, '
      'manageAllFiles: ${manageAllFiles.name})';
}

/// Storage/notification permissions via the `oxwald/permissions` channel.
///
/// [request] needs a foreground activity (PlatformException `no_activity` otherwise) and fails with `busy` while
/// another request is showing.
class StoragePermissions {
  StoragePermissions({MethodChannel? channel}) : _channel = channel ?? const MethodChannel(channelName);

  static const channelName = 'oxwald/permissions';

  final MethodChannel _channel;

  /// Current state, without prompting.
  Future<StoragePermissionStatus> status() async =>
      StoragePermissionStatus.fromMap(await _channel.invokeMethod<Object?>('status'));

  /// Asks for audio access (and POST_NOTIFICATIONS when [notifications]) in one system dialog; already granted
  /// permissions are not asked again.
  Future<StoragePermissionStatus> request({bool notifications = false}) async =>
      StoragePermissionStatus.fromMap(await _channel.invokeMethod<Object?>('request', {'notifications': notifications}));

  /// Opens the "All files access" screen for this app. False when unsupported (Android < 11) or unavailable. The
  /// result is not reported back: call [status] when the app resumes.
  Future<bool> openManageAllFilesSettings() async =>
      await _channel.invokeMethod<bool>('openManageAllFilesSettings') ?? false;

  /// Opens the app's system settings page (to grant a [PermissionState.permanentlyDenied] permission).
  Future<bool> openAppSettings() async => await _channel.invokeMethod<bool>('openAppSettings') ?? false;
}
