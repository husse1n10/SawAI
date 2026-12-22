/// What the driver did with a suggestion.
enum SuggestionResponse {
  /// "Add stop".
  add,

  /// "Go straight home".
  straight,

  /// "Don't suggest this place".
  never,
}

/// A suggestion as stored, with the driver's answers.
class SuggestionRecord {
  const SuggestionRecord({
    required this.id,
    required this.madeAt,
    required this.at,
    required this.stop,
    required this.dest,
    required this.departAt,
    required this.arriveAt,
    required this.promised,
    required this.dwell,
    required this.weekdays,
    this.extra,
    this.response,
    this.useful,
    this.held = false,
    this.need,
  });

  final int id;
  final DateTime madeAt;
  final int at;
  final int stop;
  final int dest;
  final DateTime departAt;
  final DateTime arriveAt;
  final DateTime promised;
  final Duration dwell;
  final Set<int> weekdays;
  final Duration? extra;
  final SuggestionResponse? response;

  /// The one feedback question: was it useful? Null until answered.
  final bool? useful;

  /// Deferred: no notification, it only waited on Home.
  final bool held;

  /// The need score it was made with, 0 to 1.
  final double? need;

  /// The driver didn't want it: they went straight, or it wasn't useful.
  bool get dismissed => response == SuggestionResponse.straight || useful == false;

  /// Still worth showing: made today, unanswered, and the usual departure
  /// is less than 20 minutes past.
  bool activeAt(DateTime now) =>
      response == null &&
      now.difference(madeAt) < const Duration(hours: 12) &&
      now.isBefore(departAt.add(const Duration(minutes: 20)));

  /// Time to ask once whether it helped: the promised time has passed, it
  /// was made in the last day, and it wasn't turned off. A deferred one
  /// nobody answered may never have been seen, so it isn't asked about.
  bool askFeedbackAt(DateTime now) =>
      useful == null &&
      response != SuggestionResponse.never &&
      !(held && response == null) &&
      now.isAfter(promised) &&
      now.difference(madeAt) < const Duration(hours: 24);
}
