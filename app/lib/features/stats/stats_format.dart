import 'package:intl/intl.dart';
import 'package:oxwald_core/oxwald_core.dart';

import '../../domain/stats.dart';
import '../../l10n/l10n.dart';
import '../player/listening_context.dart';

const int _msPerMinute = 60000;
const int _msPerHour = 3600000;

/// «41 ч», «4 ч 20 мин», «35 мин» (rounded down to minutes).
String formatListened(int ms, AppLocalizations l10n) {
  final minutes = ms ~/ _msPerMinute;
  final h = minutes ~/ 60, m = minutes % 60;
  if (h == 0) return l10n.commonDurationM(m);
  if (h >= 10 || m == 0) return l10n.commonDurationH(h);
  return l10n.commonDurationHm(h, m);
}

/// Hours with one decimal below 10 («1,5 ч»), whole hours above.
String formatHours(double hours, String locale, AppLocalizations l10n) {
  if (hours >= 10 || hours == hours.roundToDouble()) return l10n.commonDurationH(hours.round());
  final f = NumberFormat('0.#', locale).format(hours);
  return l10n.commonDurationH(0).replaceFirst('0', f);
}

/// Locale-aware integer: «2 104».
String formatCount(int n, String locale) => NumberFormat.decimalPattern(locale).format(n);

/// Percent of a 0..1 ratio, rounded.
int percentOf(double ratio) => (ratio * 100).round();

String _noDots(String s) => s.replaceAll('.', '').trim();

/// Date formatting in the stats [LocalTimeZone].
class StatsDates {
  StatsDates(this.zone, this.locale) : _cal = LocalCalendar(zone);

  final LocalTimeZone zone;
  final String locale;
  final LocalCalendar _cal;

  DateTime wall(int utcMs) => _cal.wall(utcMs);

  /// «1 окт».
  String dayMonth(int utcMs) => _noDots(DateFormat('d MMM', locale).format(wall(utcMs)));

  /// «окт».
  String month(int utcMs) => _noDots(DateFormat('LLL', locale).format(wall(utcMs)));

  /// «окт 2025».
  String monthYear(int utcMs) => _noDots(DateFormat('LLL y', locale).format(wall(utcMs)));

  /// «12 янв 2025».
  String full(int utcMs) => _noDots(DateFormat('d MMM y', locale).format(wall(utcMs)));

  /// «пн».
  String weekday(int mondayBased) => _noDots(DateFormat('E', locale).format(DateTime.utc(2024, 1, 1 + mondayBased)));

  /// Bucket label for a chart (day or month granularity).
  String bucket(int utcMs, ChartGranularity g) => g == ChartGranularity.day ? dayMonth(utcMs) : monthYear(utcMs);

  /// «сегодня», «вчера», «3 дня назад», or the full date after 60 days.
  String relative(int utcMs, DateTime now, AppLocalizations l10n) {
    final a = wall(utcMs), b = wall(now.millisecondsSinceEpoch);
    final days = DateTime.utc(b.year, b.month, b.day).difference(DateTime.utc(a.year, a.month, a.day)).inDays;
    if (days <= 0) return l10n.commonToday;
    if (days == 1) return l10n.commonYesterday;
    if (days <= 60) return l10n.commonDaysAgo(days);
    return full(utcMs);
  }
}

/// Localized label of one context value ([ContextFeature.valueOf]).
String contextValueLabel(ContextFeature f, Object value, AppLocalizations l10n) => switch (f) {
  ContextFeature.dayPart => PlayerContext.dayPartLabel(value as DayPart, l10n),
  ContextFeature.dayType => PlayerContext.dayTypeLabel(value as DayType, l10n),
  ContextFeature.season => switch (value as Season) {
    Season.winter => l10n.trackStatsSeasonWinter,
    Season.spring => l10n.trackStatsSeasonSpring,
    Season.summer => l10n.trackStatsSeasonSummer,
    Season.autumn => l10n.trackStatsSeasonAutumn,
  },
  ContextFeature.weather => PlayerContext.weatherLabel(value as Weather, l10n) ?? '',
  ContextFeature.temperature => switch (value as int) {
    <= 0 => l10n.trackStatsTempFrost,
    1 => l10n.trackStatsTempCold,
    2 => l10n.trackStatsTempCool,
    3 => l10n.trackStatsTempWarm,
    _ => l10n.trackStatsTempHot,
  },
  ContextFeature.light => (value as bool) ? l10n.trackStatsDark : l10n.trackStatsLight,
  ContextFeature.place => PlayerContext.placeLabel(value as Place, l10n) ?? l10n.trackStatsPlaceOther,
  ContextFeature.output => PlayerContext.outputLabel(value as AudioOutput, l10n) ?? '',
};

/// «Вечер, ночь»: first value as is, the rest lower-cased.
String contextHighlightLabel(ContextHighlight h, AppLocalizations l10n) {
  final labels = [for (final v in h.values) contextValueLabel(h.feature, v, l10n)].where((s) => s.isNotEmpty).toList();
  return [for (var i = 0; i < labels.length; i++) i == 0 ? labels[i] : labels[i].toLowerCase()].join(', ');
}

/// Quadrant of mood coordinates (valence/arousal centred on 0).
enum MoodArea { energeticBright, energeticDark, calmBright, calmDark }

MoodArea moodAreaOf(double valence, double arousal) => arousal >= 0
    ? (valence >= 0 ? MoodArea.energeticBright : MoodArea.energeticDark)
    : (valence >= 0 ? MoodArea.calmBright : MoodArea.calmDark);

String moodAreaLabel(MoodArea a, AppLocalizations l10n) => switch (a) {
  MoodArea.energeticBright => l10n.statsMoodAreaEnergeticBright,
  MoodArea.energeticDark => l10n.statsMoodAreaEnergeticDark,
  MoodArea.calmBright => l10n.statsMoodAreaCalmBright,
  MoodArea.calmDark => l10n.statsMoodAreaCalmDark,
};

/// «FLAC · 44,1 кГц · 320 кбит/с» (empty parts skipped).
String formatAudioMeta(Track t, String locale, AppLocalizations l10n) {
  final parts = <String>[
    if (t.format.isNotEmpty) t.format.toUpperCase(),
    if (t.sampleRate != null && t.sampleRate! > 0)
      l10n.trackStatsSampleRate(NumberFormat('0.#', locale).format(t.sampleRate! / 1000)),
    if (t.bitrate != null && t.bitrate! > 0)
      l10n.trackStatsBitrate(t.bitrate! >= 10000 ? t.bitrate! ~/ 1000 : t.bitrate!),
  ];
  return parts.join(' · ');
}

/// «7:02».
String formatClock(int ms) {
  final s = ms ~/ 1000;
  final h = s ~/ 3600, m = (s % 3600) ~/ 60, sec = s % 60;
  final mm = h > 0 ? m.toString().padLeft(2, '0') : '$m';
  return '${h > 0 ? '$h:' : ''}$mm:${sec.toString().padLeft(2, '0')}';
}

/// Value of a chart bucket in the chart's unit: minutes (day bars) or hours (month bars).
double bucketValue(ChartBucket b, ChartGranularity g) =>
    g == ChartGranularity.day ? b.listenedMs / _msPerMinute : b.listenedMs / _msPerHour;
