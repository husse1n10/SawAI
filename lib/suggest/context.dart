import '../drive/compare.dart';
import '../learn/learned.dart';
import '../trips/store.dart';
import 'engine.dart';
import 'need.dart';
import 'record.dart';

/// The input to [decide], built the same way by the recording service
/// (which speaks) and by Home (which explains why it doesn't). [past]: the
/// suggestions of the last [needLookback], today's included.
SuggestInput suggestInputFor({
  required int at,
  required DateTime now,
  required LearnData data,
  required Learned learned,
  required List<Estimate> estimates,
  required int? homeBy,
  required List<SuggestionRecord> past,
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
  suggestedToday: {
    for (final s in past)
      if (!s.madeAt.isBefore(DateTime(now.year, now.month, now.day))) s.stop,
  },
  past: past,
);
