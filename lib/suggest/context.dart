import '../drive/compare.dart';
import '../learn/learned.dart';
import '../trips/store.dart';
import 'engine.dart';
import 'leaving.dart';
import 'need.dart';
import 'record.dart';

/// The input to [decide], built the same way by the recording service
/// (which speaks) and by Home (which explains why it doesn't). [past]: the
/// suggestions of the last [needLookback], today's included. [leaving]: the
/// driver just opened a map.
SuggestInput suggestInputFor({
  required int at,
  required DateTime now,
  required LearnData data,
  required Learned learned,
  required List<Estimate> estimates,
  required int? homeBy,
  required List<SuggestionRecord> past,
  bool leaving = false,
}) => SuggestInput(
  at: at,
  now: now,
  routines: learned.routines,
  kinds: learned.kinds,
  trips: data.trips,
  visits: data.visits,
  estimates: estimates,
  comparison: DriveComparison.from(data.trips, estimates),
  schedule: data.schedule,
  homeBy: homeBy,
  turnedOff: {
    for (final p in data.places)
      if (p.noSuggest) p.id,
  },
  suggestedToday: _suggestedToday(past, now, leaving: leaving),
  past: past,
  leaving: leaving,
);

/// The stops not to suggest again today.
Set<int> _suggestedToday(List<SuggestionRecord> past, DateTime now, {required bool leaving}) {
  final today = DateTime(now.year, now.month, now.day);
  final byStop = <int, List<SuggestionRecord>>{};
  for (final s in past) {
    if (!s.madeAt.isBefore(today)) (byStop[s.stop] ??= []).add(s);
  }
  return {
    for (final MapEntry(key: stop, value: made) in byStop.entries)
      if (!(leaving && mayRepeat(made, now))) stop,
  };
}
