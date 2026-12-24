import '../learn/learned.dart';
import '../stops/poi.dart';
import 'record.dart';
import 'replay.dart';

/// What the logger screen shows about suggestions.
class SuggestionCards {
  const SuggestionCards({this.active, this.ask});

  /// What to show at [now] from the last day's suggestions, newest first.
  /// One that came with a notification goes before a deferred one.
  factory SuggestionCards.at(DateTime now, List<SuggestionRecord> recent) {
    final active = recent.where((s) => s.activeAt(now));
    return SuggestionCards(
      active: active.where((s) => !s.held).firstOrNull ?? active.firstOrNull,
      ask: recent.where((s) => s.askFeedbackAt(now)).firstOrNull,
    );
  }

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
    this.kindsOff = const [],
  });

  final Learned learned;

  /// Minutes after midnight, or null for no goal.
  final int? homeBy;

  /// Newest first.
  final List<SuggestionRecord> recent;
  final ReplayReport replay;

  /// The kinds of shop turned off for suggestions.
  final List<Category> kindsOff;
}
