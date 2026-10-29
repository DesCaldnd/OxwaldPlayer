import 'package:drift/drift.dart';
import 'package:oxwald_core/oxwald_core.dart';

// Re-exported so `schema.drift` can reference the enums (drift files can't
// import Dart libraries from packages without a drift builder).
export 'package:oxwald_core/oxwald_core.dart'
    show AudioOutput, BookStatus, DayPart, DayType, EndReason, Place, PlaySource, Season, TrackKind, Weather;

/// Stores [Rating] by its spec value (-1/0/1), not by enum index.
class RatingConverter extends TypeConverter<Rating, int> {
  const RatingConverter();
  @override
  Rating fromSql(int fromDb) => Rating.fromValue(fromDb);
  @override
  int toSql(Rating value) => value.value;
}
