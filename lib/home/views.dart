import '../ask/answer.dart';
import '../learn/learned.dart';
import '../learn/schedule.dart';
import '../privacy/sent.dart';
import '../stops/offers.dart';
import '../stops/prefs.dart';
import '../suggest/added.dart';
import '../suggest/views.dart';
import '../trips/phone_use.dart';
import '../trips/store.dart';
import 'now.dart';
import 'other_stop.dart';

/// Everything the Home tab shows.
class HomeView {
  const HomeView({
    required this.now,
    required this.learned,
    required this.cards,
    required this.timeline,
    this.other,
    this.added,
    this.readAloud = false,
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

  /// Another shop on the way that fits when the usual stop doesn't, or that
  /// has an offer.
  final OtherStop? other;

  /// The stop they said yes to, while it is still ahead.
  final AddedStop? added;

  /// Read a new suggestion aloud when it shows up.
  final bool readAloud;
}

/// Everything the Privacy tab shows.
class PrivacyView {
  const PrivacyView({
    required this.today,
    required this.sent,
    required this.sentTotal,
    required this.online,
    required this.learned,
    this.askOnline = false,
    this.downloads = false,
    this.hasServer = false,
    this.privateMode = false,
    this.phoneUse = false,
    this.phoneUseAccess = PhoneUseAccess.none,
  });

  static final empty = PrivacyView(
    today: const DaySummary(),
    sent: const [],
    sentTotal: 0,
    online: false,
    learned: Learned.empty,
  );

  final DaySummary today;

  /// Opening a map while parked may count as leaving, and whether Android
  /// lets SawAI see it.
  final bool phoneUse;
  final PhoneUseAccess phoneUseAccess;

  /// The latest requests that left the phone, newest first.
  final List<SentRecord> sent;
  final int sentTotal;

  /// Online drive-time comparison allowed.
  final bool online;

  /// For place names.
  final Learned learned;

  /// Ask SawAI may send redacted questions to the server.
  final bool askOnline;

  /// The offers and shop lists may be downloaded.
  final bool downloads;

  /// This build has a SawAI server to talk to.
  final bool hasServer;

  /// No request gets out, whatever the other switches say.
  final bool privateMode;
}

/// One question and SawAI's answer.
class AskReply {
  const AskReply(this.answer, {required this.learned, this.sent, this.askId});

  final Answer answer;

  /// For place names in the answer's stops and offers.
  final Learned learned;

  /// Set in study mode, to ask "Did this answer your question?".
  final int? askId;

  /// The redacted question, when it was sent to the server to understand.
  final String? sent;
}

/// Everything the Offers tab shows.
class OffersView {
  const OffersView({
    required this.on,
    required this.hasServer,
    required this.learned,
    this.matches = const [],
    this.elsewhere = 0,
    this.loaded = false,
    this.sample = false,
    this.privateMode = false,
    this.budget,
  });

  static final empty = OffersView(on: false, hasServer: false, learned: Learned.empty);

  /// Downloading the lists is allowed.
  final bool on;
  final bool hasServer;
  final Learned learned;

  /// Offers near the driver's places and drives, on the way first.
  final List<OfferMatch> matches;

  /// Offers that are valid but nowhere near.
  final int elsewhere;

  /// The list has been downloaded at least once.
  final bool loaded;

  /// Some of the offers are test data.
  final bool sample;

  /// Private mode is on: the list can't be downloaded.
  final bool privateMode;

  /// The most they want to spend at a stop, in dollars.
  final double? budget;
}

/// The weekly classes, and whether SawAI knows where they are.
class ScheduleView {
  const ScheduleView({required this.schedule, required this.campusKnown});

  final Schedule schedule;
  final bool campusKnown;
}

enum Perm { location, notifications, battery }

/// Everything Settings shows.
class SettingsView {
  const SettingsView({
    required this.homeBy,
    required this.suggestionsOn,
    required this.granted,
    this.readAloud = false,
    this.studyCode,
    this.classes = 0,
    this.prefs = StopPrefs.none,
  });

  /// Minutes after midnight, or null for no goal.
  final int? homeBy;
  final bool suggestionsOn;
  final bool readAloud;

  /// The participant code in study mode.
  final String? studyCode;

  /// How many classes the schedule has.
  final int classes;

  /// A student or not, their budget and the food they like.
  final StopPrefs prefs;

  /// Which permissions are granted (battery: not restricted).
  final Set<Perm> granted;
}
