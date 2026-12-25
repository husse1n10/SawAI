import '../learn/learned.dart';
import '../learn/places.dart';
import '../stops/poi.dart';
import 'local_parser.dart' show foodIn;
import 'redact.dart';

/// The questions Ask SawAI can answer. Each one is answered on the phone,
/// from the driver's own data. A parser, on the phone or online, only picks
/// which one was asked.
enum Ask {
  /// "Will I be home by 6?"
  onTime,

  /// "When should I leave to be home by 6?"
  whenLeave,

  /// "How long to campus?"
  driveTime,

  /// "Can I stop at the pharmacy and still be home by 6?"
  canStop,

  /// "Fuel on the way?", "Pizza under \$5?"
  findStop,

  /// "When do I usually leave campus on Fridays?"
  usual,

  /// "Where did I go today?"
  today,

  /// "Why are you quiet?"
  whyQuiet,

  /// "Any offers on my way?"
  offers,

  /// "What did you send?"
  sent,

  /// Anything else: SawAI says what it can answer.
  help,
}

/// A question, with places and times as the phone's own references.
class Question {
  const Question(
    this.ask, {
    this.place,
    this.to,
    this.by,
    this.category,
    this.food,
    this.budget,
    this.weekday,
  });

  final Ask ask;

  /// canStop: the stop. driveTime and usual: where from.
  final int? place;

  /// Where to.
  final int? to;

  /// A time, in minutes after midnight.
  final int? by;
  final Category? category;

  /// "pizza": the kind of food, when [category] is a place to eat.
  final Food? food;

  /// The most to spend, in dollars.
  final double? budget;

  /// [DateTime.monday] to [DateTime.sunday].
  final int? weekday;
}

/// Turns a parser's answer into a [Question]. Both parsers, the one on the
/// phone and the one online, return the same shape:
///
///     {"ask": "canStop", "place": "P1", "to": "home", "by": "T1",
///      "category": null, "weekday": null}
///
/// Places can only be a token from [r] ("P1"), "home" or "campus"; times only
/// a token ("T1"). Anything else is dropped, so a parser can't put a place or
/// a time into the answer that the driver didn't ask about. An amount of money
/// and the kind of food don't come from the parser at all: the phone knows them
/// from the question.
Question resolve(Map<String, Object?> j, Redacted r, Learned learned) {
  int? kind(PlaceKind k) {
    for (final e in learned.kinds.entries) {
      if (e.value == k) return e.key;
    }
    return null;
  }

  int? place(Object? v) => switch (v) {
    'home' => kind(PlaceKind.home),
    'campus' => kind(PlaceKind.campus),
    final String token => r.places[token],
    _ => null,
  };
  final weekday = j['weekday'];
  final category = Category.values.asNameMap()[j['category']];
  return Question(
    Ask.values.asNameMap()[j['ask']] ?? Ask.help,
    place: place(j['place']),
    to: place(j['to']),
    by: r.times[j['by']],
    category: category,
    food: category == Category.food ? foodIn(r.text) : null,
    budget: r.money.values.firstOrNull,
    weekday: weekday is int && weekday >= 1 && weekday <= 7 ? weekday : null,
  );
}
