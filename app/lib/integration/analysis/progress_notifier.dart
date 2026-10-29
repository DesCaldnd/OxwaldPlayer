import 'package:flutter_local_notifications/flutter_local_notifications.dart';

import 'analysis_models.dart';
import 'analysis_scheduler.dart';

/// Shows the analysis progress in the foreground-service notification (title «Анализ настроения», text
/// «3 120 / 4 830»).
abstract interface class ProgressNotifier {
  Future<void> update(int done, int total);

  /// Total not known yet (models are loading): an indeterminate bar.
  Future<void> indeterminate(String text);
  Future<void> clear();
}

/// Limits [ProgressNotifier] / WorkManager progress updates: at most one per [interval], the last one always passes
/// through via [flush].
class ProgressThrottle {
  ProgressThrottle(this.interval, this._nowMs);

  final Duration interval;
  final int Function() _nowMs;
  int? _lastMs;

  /// True when an update may be sent now.
  bool ready() {
    final now = _nowMs();
    final last = _lastMs;
    if (last != null && now - last < interval.inMilliseconds) return false;
    _lastMs = now;
    return true;
  }
}

/// [ProgressNotifier] over `flutter_local_notifications`: re-posts the foreground notification (same id as the
/// WorkManager foreground service) with a determinate progress bar.
class LocalProgressNotifier implements ProgressNotifier {
  LocalProgressNotifier({FlutterLocalNotificationsPlugin? plugin, this.notice = analysisNotice})
    : _plugin = plugin ?? FlutterLocalNotificationsPlugin();

  final FlutterLocalNotificationsPlugin _plugin;
  final ForegroundNotice notice;
  Future<void>? _init;

  /// Initialises the plugin once; a failed attempt is not cached (the next update tries again).
  Future<void> _ensureInit() => _init ??= _plugin
      .initialize(settings: const InitializationSettings(android: AndroidInitializationSettings('@mipmap/ic_launcher')))
      .then(
        (_) {},
        onError: (Object e) {
          _init = null;
          throw e;
        },
      );

  @override
  Future<void> indeterminate(String text) async {
    await _ensureInit();
    await _plugin.show(
      id: notice.id,
      title: notice.title,
      body: text,
      notificationDetails: NotificationDetails(
        android: AndroidNotificationDetails(
          notice.channelId,
          notice.channelName,
          importance: Importance.low,
          priority: Priority.low,
          ongoing: true,
          onlyAlertOnce: true,
          showProgress: true,
          indeterminate: true,
          category: AndroidNotificationCategory.progress,
        ),
      ),
    );
  }

  @override
  Future<void> update(int done, int total) async {
    await _ensureInit();
    await _plugin.show(
      id: notice.id,
      title: notice.title,
      body: progressText(done, total),
      notificationDetails: NotificationDetails(
        android: AndroidNotificationDetails(
          notice.channelId,
          notice.channelName,
          importance: Importance.low,
          priority: Priority.low,
          ongoing: true,
          onlyAlertOnce: true,
          showProgress: true,
          maxProgress: total <= 0 ? 1 : total,
          progress: done.clamp(0, total <= 0 ? 1 : total),
          category: AndroidNotificationCategory.progress,
        ),
      ),
    );
  }

  @override
  Future<void> clear() async {
    await _ensureInit();
    await _plugin.cancel(id: notice.id);
  }
}
