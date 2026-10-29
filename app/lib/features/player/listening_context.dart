import '../../l10n/l10n.dart';

/// Part of the day shown as the first context chip.
enum DayPeriod { morning, day, evening, night }

/// Calendar kind of the day (production calendar, §8.2).
enum DayType { weekday, weekend, holiday }

/// Coarse weather condition.
enum WeatherCondition { clear, cloudy, rain, snow }

/// Listening context shown as chips on the player («Вечер · Пасмурно, +6° · Будний»).
class ListeningContext {
  const ListeningContext({this.period, this.weather, this.temperature, this.dayType});

  final DayPeriod? period;
  final WeatherCondition? weather;

  /// °C; shown only together with [weather].
  final int? temperature;
  final DayType? dayType;

  /// Localized chip labels in display order; empty parts are skipped.
  List<String> chips(AppLocalizations l10n) {
    return [
      if (period != null) periodLabel(period!, l10n),
      if (weather != null)
        temperature == null
            ? weatherLabel(weather!, l10n)
            : l10n.playerContextWeatherSigned(weatherLabel(weather!, l10n), signedTemperature(temperature!)),
      if (dayType != null) dayTypeLabel(dayType!, l10n),
    ];
  }

  /// Lower-case comma-separated factors for «Учитывает: …».
  String factors(AppLocalizations l10n) => chips(l10n).map((c) => c.toLowerCase()).join(', ');

  static String periodLabel(DayPeriod p, AppLocalizations l10n) => switch (p) {
    DayPeriod.morning => l10n.playerContextMorning,
    DayPeriod.day => l10n.playerContextDay,
    DayPeriod.evening => l10n.playerContextEvening,
    DayPeriod.night => l10n.playerContextNight,
  };

  static String weatherLabel(WeatherCondition w, AppLocalizations l10n) => switch (w) {
    WeatherCondition.clear => l10n.playerWeatherClear,
    WeatherCondition.cloudy => l10n.playerWeatherCloudy,
    WeatherCondition.rain => l10n.playerWeatherRain,
    WeatherCondition.snow => l10n.playerWeatherSnow,
  };

  static String dayTypeLabel(DayType d, AppLocalizations l10n) => switch (d) {
    DayType.weekday => l10n.playerContextWeekday,
    DayType.weekend => l10n.playerContextWeekend,
    DayType.holiday => l10n.playerContextHoliday,
  };

  /// "+6", "0", "−3" (U+2212).
  static String signedTemperature(int t) => t > 0 ? '+$t' : (t < 0 ? '−${-t}' : '0');
}
