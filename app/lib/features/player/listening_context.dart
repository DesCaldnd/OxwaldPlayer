import 'package:oxwald_core/oxwald_core.dart';

import '../../l10n/l10n.dart';

/// What the player shows about the listening context: the core
/// [ListeningContext] plus the real temperature for the weather chip
/// (core only keeps a bucket).
class PlayerContext {
  const PlayerContext(this.context, {this.temperature});

  final ListeningContext context;

  /// °C; null hides the temperature.
  final int? temperature;

  /// Chips in display order: «Вечер», «Пасмурно, +6°», «Будний».
  List<String> chips(AppLocalizations l10n) {
    final weather = weatherLabel(context.weather, l10n);
    return [
      dayPartLabel(context.dayPart, l10n),
      if (weather != null)
        temperature == null ? weather : l10n.playerContextWeatherSigned(weather, signedTemperature(temperature!)),
      dayTypeLabel(context.dayType, l10n),
    ];
  }

  /// Lower-case factors for «Учитывает: вечер, пасмурно +6°, будний, дома, наушники».
  String factors(AppLocalizations l10n) {
    final place = placeLabel(context.place, l10n);
    final output = outputLabel(context.output, l10n);
    return [...chips(l10n), ?place, ?output].map((c) => c.toLowerCase()).join(', ');
  }

  static String dayPartLabel(DayPart p, AppLocalizations l10n) => switch (p) {
    DayPart.morning => l10n.playerContextMorning,
    DayPart.day => l10n.playerContextDay,
    DayPart.evening => l10n.playerContextEvening,
    DayPart.night => l10n.playerContextNight,
  };

  /// Null for [Weather.unknown].
  static String? weatherLabel(Weather w, AppLocalizations l10n) => switch (w) {
    Weather.clear => l10n.playerWeatherClear,
    Weather.cloudy => l10n.playerWeatherPartlyCloudy,
    Weather.overcast => l10n.playerWeatherCloudy,
    Weather.rain => l10n.playerWeatherRain,
    Weather.snow => l10n.playerWeatherSnow,
    Weather.fog => l10n.playerWeatherFog,
    Weather.unknown => null,
  };

  static String dayTypeLabel(DayType d, AppLocalizations l10n) => switch (d) {
    DayType.workday => l10n.playerContextWeekday,
    DayType.weekend => l10n.playerContextWeekend,
    DayType.holiday => l10n.playerContextHoliday,
    DayType.shortened => l10n.playerContextShortened,
  };

  /// Null for [Place.other] / [Place.unknown].
  static String? placeLabel(Place p, AppLocalizations l10n) => switch (p) {
    Place.home => l10n.playerPlaceHome,
    Place.work => l10n.playerPlaceWork,
    Place.onTheRoad => l10n.playerPlaceOnTheRoad,
    Place.otherCity => l10n.playerPlaceOtherCity,
    Place.abroad => l10n.playerPlaceAbroad,
    Place.other || Place.unknown => null,
  };

  /// Null for [AudioOutput.unknown].
  static String? outputLabel(AudioOutput o, AppLocalizations l10n) => switch (o) {
    AudioOutput.headphones => l10n.playerOutputHeadphones,
    AudioOutput.bluetoothSpeaker => l10n.playerOutputBluetoothSpeaker,
    AudioOutput.car => l10n.playerOutputCar,
    AudioOutput.speaker => l10n.playerOutputSpeaker,
    AudioOutput.unknown => null,
  };

  /// "+6", "0", "−3" (U+2212).
  static String signedTemperature(int t) => t > 0 ? '+$t' : (t < 0 ? '−${-t}' : '0');
}
