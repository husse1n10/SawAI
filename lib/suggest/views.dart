import '../learn/learned.dart';
import 'record.dart';
import 'replay.dart';

/// What the logger screen shows about suggestions.
class SuggestionCards {
  const SuggestionCards({this.active, this.ask});

  static const none = SuggestionCards();

  /// A suggestion to act on now.
  final SuggestionRecord? active;

  /// A past suggestion to ask about, once.
  final SuggestionRecord? ask;
}

/// Everything the suggestions screen shows.
class SuggestionsView {
  const SuggestionsView({
    required this.learned,
    required this.homeBy,
    required this.recent,
    required this.replay,
  });

  final Learned learned;

  /// Minutes after midnight, or null for no goal.
  final int? homeBy;

  /// Newest first.
  final List<SuggestionRecord> recent;
  final ReplayReport replay;
}
