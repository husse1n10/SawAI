import '../learn/learned.dart';
import '../privacy/sent.dart';
import '../suggest/views.dart';
import '../trips/store.dart';
import 'now.dart';

/// Everything the Home tab shows.
class HomeView {
  const HomeView({
    required this.now,
    required this.learned,
    required this.cards,
    required this.timeline,
  });

  static final empty = HomeView(
    now: HomeNow.off,
    learned: Learned.empty,
    cards: SuggestionCards.none,
    timeline: const [],
  );

  final HomeNow now;
  final Learned learned;
  final SuggestionCards cards;

  /// Today's stops and drives, newest first.
  final List<TimelineItem> timeline;
}

/// Everything the Privacy tab shows.
class PrivacyView {
  const PrivacyView({
    required this.today,
    required this.sent,
    required this.sentTotal,
    required this.online,
    required this.learned,
  });

  static final empty = PrivacyView(
    today: const DaySummary(),
    sent: const [],
    sentTotal: 0,
    online: false,
    learned: Learned.empty,
  );

  final DaySummary today;

  /// The latest requests that left the phone, newest first.
  final List<SentRecord> sent;
  final int sentTotal;

  /// Online drive-time comparison allowed.
  final bool online;

  /// For place names.
  final Learned learned;
}

enum Perm { location, notifications, battery }

/// Everything Settings shows.
class SettingsView {
  const SettingsView({required this.homeBy, required this.suggestionsOn, required this.granted});

  /// Minutes after midnight, or null for no goal.
  final int? homeBy;
  final bool suggestionsOn;

  /// Which permissions are granted (battery: not restricted).
  final Set<Perm> granted;
}
