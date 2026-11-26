import 'enums.dart';

/// The two parts of every trip, always in this order.
///
/// In the morning the van first picks the children up at their homes and
/// then drops them at the schools. In the afternoon it first collects
/// them at the schools and then drops them at their homes.
enum TripPhase {
  /// Children get on.
  collecting,

  /// Children get off.
  delivering;

  /// The part a stop of [stopType] belongs to on a [tripType] trip; null
  /// for the point the driver starts from.
  static TripPhase? of(TripType? tripType, StopType? stopType) =>
      switch (stopType) {
        StopType.pickup => collecting,
        StopType.dropoff => delivering,
        StopType.school =>
          tripType == TripType.morning ? delivering : collecting,
        StopType.start || null => null,
      };
}
