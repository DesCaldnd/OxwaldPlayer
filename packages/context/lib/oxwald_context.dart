/// OxwaldPlayer listening context (§8.4): time of day, production-calendar day type, season, weather, place and
/// audio output, plus the ML feature encoding. Pure Dart; network, location and platform data come through ports.
library;

export 'src/calendar/calendar_parsers.dart';
export 'src/calendar/calendar_provider.dart';
export 'src/calendar/ru_calendar_data.dart';
export 'src/calendar/year_calendar.dart';
export 'src/context_service.dart';
export 'src/features.dart';
export 'src/output.dart';
export 'src/place/place_tracker.dart';
export 'src/ports.dart';
export 'src/time_features.dart';
export 'src/weather/open_meteo.dart';
