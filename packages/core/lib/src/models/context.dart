/// Listening context features (§8.4).
enum DayPart { night, morning, day, evening }

enum DayType { workday, weekend, holiday, shortened }

enum Season { winter, spring, summer, autumn }

enum Weather { clear, cloudy, overcast, rain, snow, fog, unknown }

/// Where the user is (§8.4).
///
/// - [onTheRoad]: moving between places (sustained speed, in-vehicle activity, car audio).
/// - [otherCity]: staying far from home (> 50 km) in the home country.
/// - [abroad]: staying in another country (network/geocoder country differs from home).
enum Place { home, work, other, onTheRoad, otherCity, abroad, unknown }

enum AudioOutput { headphones, bluetoothSpeaker, car, speaker, unknown }

/// Snapshot of context at the start of a play (§8.4, §12 play_event.ctx_*).
class ListeningContext {
  const ListeningContext({
    required this.dayPart,
    required this.hour,
    required this.dayType,
    required this.season,
    required this.dayOfYear,
    this.weather = Weather.unknown,
    this.temperatureBucket,
    this.isDark,
    this.place = Place.unknown,
    this.output = AudioOutput.unknown,
  });

  final DayPart dayPart;

  /// 0..23, used as a cyclic feature.
  final int hour;
  final DayType dayType;
  final Season season;

  /// 1..366, used as a cyclic feature.
  final int dayOfYear;
  final Weather weather;

  /// 0..4 (5 buckets), null when weather is disabled/unknown.
  final int? temperatureBucket;
  final bool? isDark;
  final Place place;
  final AudioOutput output;

  ListeningContext copyWith({
    Weather? weather,
    int? temperatureBucket,
    bool? isDark,
    Place? place,
    AudioOutput? output,
  }) =>
      ListeningContext(
        dayPart: dayPart,
        hour: hour,
        dayType: dayType,
        season: season,
        dayOfYear: dayOfYear,
        weather: weather ?? this.weather,
        temperatureBucket: temperatureBucket ?? this.temperatureBucket,
        isDark: isDark ?? this.isDark,
        place: place ?? this.place,
        output: output ?? this.output,
      );

  @override
  bool operator ==(Object other) =>
      other is ListeningContext &&
      other.dayPart == dayPart &&
      other.hour == hour &&
      other.dayType == dayType &&
      other.season == season &&
      other.dayOfYear == dayOfYear &&
      other.weather == weather &&
      other.temperatureBucket == temperatureBucket &&
      other.isDark == isDark &&
      other.place == place &&
      other.output == output;

  @override
  int get hashCode => Object.hash(dayPart, hour, dayType, season, dayOfYear, weather,
      temperatureBucket, isDark, place, output);
}
