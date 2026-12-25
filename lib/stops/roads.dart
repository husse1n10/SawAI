import '../learn/learned.dart';
import '../learn/places.dart';
import '../learn/routines.dart';
import '../learn/schedule.dart' show placeOf;
import 'corridor.dart';

/// Which drives to read the recorded road of, as (from, to): the usual ones,
/// and from [here] every drive ever made, home, campus and [to].
///
/// Someone who always stops on the way never made the whole drive in one go.
/// Its road is known all the same ([latestWay] joins the halves), so the drives
/// with a usual stop in the middle count as one.
Set<(int, int)> roadsFor(Learned learned, List<TripRecord> trips, {int? here, int? to}) {
  final all = [...learned.routines, ...learned.shopRoutines];
  return {
    for (final r in learned.routines)
      if (r.type == RoutineType.trip && r.fromPlace != null) (r.fromPlace!, r.place),
    for (final first in all)
      if (first.type == RoutineType.trip && first.fromPlace != null)
        for (final stop in all)
          if (stop.type == RoutineType.stop && stop.place == first.place && stop.nextPlace != null)
            (first.fromPlace!, stop.nextPlace!),
    if (here != null) ...{
      for (final t in trips)
        if (t.fromPlace == here) (here, t.toPlace),
      for (final d in [
        to,
        placeOf(PlaceKind.home, learned.kinds),
        placeOf(PlaceKind.campus, learned.kinds),
      ])
        if (d != null) (here, d),
    },
  }..removeWhere((r) => r.$1 == r.$2);
}
