import '../drive/compare.dart';
import '../drive/route_time.dart';
import '../home/now.dart';
import '../l10n/strings.dart';
import '../learn/learned.dart';
import '../learn/places.dart';
import '../learn/routines.dart';
import '../learn/shop_habits.dart';
import '../stops/corridor.dart';
import '../stops/money.dart';
import '../stops/offers.dart';
import '../stops/poi.dart';
import '../stops/prefs.dart';
import '../stops/rank.dart';
import '../suggest/engine.dart';
import '../trips/segmenter.dart' show TripMode;
import '../trips/store.dart';
import 'question.dart';

/// Everything on the phone that an answer can draw on.
class AskContext {
  const AskContext({
    required this.now,
    required this.home,
    required this.learned,
    required this.data,
    this.estimates = const [],
    this.homeBy,
    this.timeline = const [],
    this.sentToday = 0,
    this.sentTotal = 0,
    this.pois = const {},
    this.paths = const {},
    this.offers = const [],
    this.downloads = false,
    this.privateMode = false,
    this.position,
    this.prefs = StopPrefs.none,
  });

  final DateTime now;

  /// Where the driver is, the next drive, and why SawAI is quiet.
  final HomeNow home;
  final Learned learned;
  final LearnData data;
  final List<Estimate> estimates;
  final int? homeBy;
  final List<TimelineItem> timeline;
  final int sentToday;
  final int sentTotal;

  /// The downloaded lists. A missing category hasn't been downloaded.
  final Map<Category, List<Poi>> pois;

  /// The latest recorded path for each (from, to) pair.
  final Map<(int, int), List<LatLng>> paths;
  final List<Offer> offers;

  /// The driver allowed downloading the lists.
  final bool downloads;

  /// Private mode is on: a missing list can't be downloaded.
  final bool privateMode;

  /// The phone's last location, while driving.
  final LatLng? position;

  /// A student or not, their budget and the food they like.
  final StopPrefs prefs;
}

/// What SawAI says back. Every time and place in it comes from the phone.
class Answer {
  const Answer(
    this.text, {
    this.detail,
    this.ways = const [],
    this.to,
    this.priceAsked = false,
    this.offers = const [],
    this.examples = const [],
  });

  final Bi text;

  /// How SawAI knows: which drive times, what it counted.
  final Bi? detail;

  /// The best stops on the way, the first one first.
  final List<StopChoice> ways;

  /// Where [ways] lead.
  final int? to;

  /// The question had a price in it, so a stop says when its price isn't known.
  final bool priceAsked;
  final List<OfferMatch> offers;
  final List<Bi> examples;
}

/// Answers [q] from [c]. Pure: the same question on the same data gives the
/// same answer, which is what makes it testable and explainable.
Answer answer(Question q, AskContext c) => _Answerer(q, c).run();

class _Answerer {
  _Answerer(this.q, this.c) : comparison = DriveComparison.from(c.data.trips, c.estimates);

  final Question q;
  final AskContext c;
  final DriveComparison comparison;

  DateTime get now => c.now;
  DateTime get today => DateTime(now.year, now.month, now.day);
  DateTime at(int minutes) => today.add(Duration(minutes: minutes));

  /// "a café" for a kind of shop.
  Bi name(int? id) {
    final shop = id == null ? null : kindOfShop(id);
    return shop == null ? c.learned.label(id) : S.aCategory(shop);
  }

  int? kind(PlaceKind k) {
    for (final e in c.learned.kinds.entries) {
      if (e.value == k) return e.key;
    }
    return null;
  }

  Leg? leg(int from, int to, DateTime depart) => driveLeg(
    from,
    to,
    depart,
    trips: c.data.trips,
    estimates: c.estimates,
    comparison: comparison,
  );

  bool get parked => c.home.activity == Activity.parked;
  bool get moving => c.home.activity == Activity.moving;
  int? get here => parked ? c.home.place : null;

  /// When [here] isn't known.
  Answer get nowhere => Answer(c.home.activity == Activity.unsure ? S.askUnsure : S.askWhereAreYou);

  /// Where to: the place asked about, else the next usual drive, else home.
  int? get dest {
    final next = c.home.next?.to;
    // A café on the way isn't where they are heading.
    return q.to ?? (next == null || kindOfShop(next) != null ? null : next) ?? kind(PlaceKind.home);
  }

  /// The usual departure if it is still to come and heads to [to] (or to
  /// [via], a stop on the way), else now.
  DateTime departFor(int to, {int? via}) {
    final n = c.home.next;
    if (parked && n != null && (n.to == to || n.to == via) && n.leaveAt.isAfter(now)) {
      return n.leaveAt;
    }
    return now;
  }

  /// The time asked about, else the "be home by" goal when going home, or
  /// the next class when going to campus.
  int? goalFor(int to) =>
      q.by ??
      switch (c.learned.kindOf(to)) {
        PlaceKind.home => c.homeBy,
        PlaceKind.campus => switch (c.data.schedule.classFor(now)) {
          final start? => minuteOf(start),
          null => null,
        },
        PlaceKind.other => null,
      };

  Bi source(Leg l) => switch (l.source) {
    DriveSource.history => S.askFromHistory,
    DriveSource.google || DriveSource.googleTraffic => S.askFromGoogle,
    DriveSource.osrm => S.askFromOsrm,
  };

  Answer unknown(int from, int to) => Answer(S.askUnknownDrive(name(from), name(to)));

  Answer run() => switch (q.ask) {
    Ask.onTime => onTime(),
    Ask.whenLeave => whenLeave(),
    Ask.driveTime => driveTime(),
    Ask.canStop => canStop(),
    Ask.findStop => onTheWayFor(q.category!, checkGoal: q.by != null),
    Ask.usual => usual(),
    Ask.today => todaySoFar(),
    Ask.whyQuiet => whyQuiet(),
    Ask.offers => offers(),
    Ask.sent => sent(),
    Ask.help => const Answer(S.askHelp, examples: S.askExamples),
  };

  Answer onTime() {
    final to = dest;
    if (to == null) return const Answer(S.askNoDest);
    final goal = goalFor(to);
    final d = c.home.drive;
    if (moving && d != null && d.to == to && d.leg != null) {
      return verdict(d.since.add(d.leg!.duration), d.leg!, to, goal, S.askOnThisDrive);
    }
    final from = here;
    if (from == null) return nowhere;
    if (from == to) return Answer(S.askAlreadyThere(name(to)));
    final depart = departFor(to);
    final l = leg(from, to, depart);
    if (l == null) return unknown(from, to);
    return verdict(depart.add(l.duration), l, to, goal, S.askLeavingAt(clockOf(depart)));
  }

  Answer verdict(DateTime arrive, Leg l, int to, int? goal, Bi lead) {
    final t = clockOf(arrive);
    if (goal == null) return Answer(S.askArriveAround(lead, name(to), t), detail: source(l));
    final spare = at(goal).difference(arrive);
    final text = spare >= l.margin
        ? S.askYes(lead, name(to), t, spare, clockBi(goal))
        : !spare.isNegative
        ? S.askClose(lead, name(to), t, l.margin, clockBi(goal))
        : S.askNo(lead, name(to), t, -spare, clockBi(goal));
    return Answer(text, detail: source(l));
  }

  Answer whenLeave() {
    if (moving) return onTime();
    final to = dest;
    if (to == null) return const Answer(S.askNoDest);
    final goal = goalFor(to);
    if (goal == null) return const Answer(S.askByWhen);
    final from = here;
    if (from == null) return nowhere;
    if (from == to) return Answer(S.askAlreadyThere(name(to)));
    final l = leg(from, to, departFor(to));
    if (l == null) return unknown(from, to);
    final latest = _floor5(at(goal).subtract(l.duration + l.margin));
    if (latest.isBefore(now)) {
      return Answer(
        S.askLeftAlready(clockOf(latest), name(to), clockOf(now.add(l.duration))),
        detail: source(l),
      );
    }
    return Answer(
      S.askLeaveBy(clockOf(latest), name(to), clockBi(goal), l.duration, l.margin),
      detail: source(l),
    );
  }

  Answer driveTime() {
    final to = dest;
    if (to == null) return const Answer(S.askNoDest);
    final d = c.home.drive;
    if (q.place == null && moving && d != null && d.to == to && d.leg != null) {
      final left = d.since.add(d.leg!.duration).difference(now);
      return Answer(
        S.askTimeLeft(left.isNegative ? Duration.zero : left, name(to)),
        detail: source(d.leg!),
      );
    }
    final from = q.place ?? here;
    if (from == null) return nowhere;
    if (from == to) return Answer(S.askAlreadyThere(name(to)));
    final l = leg(from, to, now);
    if (l == null) return unknown(from, to);
    return Answer(S.askDriveTime(name(from), name(to), l.duration, l.margin), detail: source(l));
  }

  Answer canStop() {
    final stop = q.place;
    if (stop == null) {
      final cat = q.category;
      return cat == null ? const Answer(S.askStopWhere) : onTheWayFor(cat, checkGoal: true);
    }
    final to = dest;
    if (to == null) return const Answer(S.askNoDest);
    final from = here;
    if (from == null) return nowhere;
    if (from == stop || stop == to) return Answer(S.askAlreadyThere(name(stop)));
    final depart = departFor(to, via: stop);
    // How long they usually stay there, else ten minutes.
    final usualStay = c.learned.routines
        .where((r) => r.type == RoutineType.stop && r.place == stop)
        .fold<Routine?>(null, (best, r) => best == null || r.count > best.count ? r : best);
    final dwell = usualStay?.typical ?? const Duration(minutes: 10);
    final toStop = leg(from, stop, depart);
    if (toStop == null) return unknown(from, stop);
    final onward = leg(stop, to, depart.add(toStop.duration + dwell));
    if (onward == null) return unknown(stop, to);
    final total = toStop.duration + dwell + onward.duration;
    final margin = together([toStop.margin, onward.margin, usualStay?.varies ?? Duration.zero]);
    final promised = ceilTo5(depart.add(total + margin));
    final goal = goalFor(to);
    final direct = leg(from, to, depart);
    var detail = S.askStopCounts(dwell, name(stop));
    if (direct != null && total > direct.duration) {
      detail = _join(detail, S.askStopAdds(total - direct.duration));
    }
    if (goal != null && promised.isAfter(at(goal))) {
      return Answer(
        S.askStopNo(name(stop), name(to), clockOf(promised), clockBi(goal)),
        detail: detail,
      );
    }
    return Answer(
      S.askStopYes(S.askLeavingAt(clockOf(depart)), name(stop), name(to), clockOf(promised)),
      detail: detail,
    );
  }

  /// Shops of one kind on the road the driver drove last time, ranked.
  Answer onTheWayFor(Category cat, {required bool checkGoal}) {
    final to = dest;
    if (to == null) return const Answer(S.askNoDest);
    final from = here ?? (moving ? c.home.drive?.from : null);
    if (from == null) return nowhere;
    if (from == to) return Answer(S.askAlreadyThere(name(to)));
    final pois = c.pois[cat];
    if (pois == null) {
      return Answer(
        c.privateMode
            ? S.askNoListPrivate(cat)
            : c.downloads
            ? S.askNoList(cat)
            : S.askTurnOnLists(cat),
      );
    }
    final path = c.paths[(from, to)];
    if (path == null) return Answer(S.askNoPath(name(from), name(to)));
    // While driving, part of the road is behind.
    final position = moving ? c.position : null;
    if (position != null && offRoadM(path, position) > offRoadLimitM) {
      return Answer(S.askOffRoad(name(to)));
    }

    // Times only when parked: SawAI doesn't know how much of the drive is left.
    final depart = departFor(to);
    final direct = parked ? leg(from, to, depart) : null;
    final goal = goalFor(to);
    final found = rankStops(
      cat,
      path: path,
      position: position,
      pois: pois,
      offers: c.offers,
      places: c.data.places,
      kinds: c.learned.kinds,
      visits: c.data.visits,
      now: now,
      prefs: c.prefs,
      maxPrice: q.budget,
      food: q.food,
      arriveBy: (w) => direct == null ? null : arriveWith(w, depart, direct),
      goal: goal == null ? null : at(goal),
    );
    if (found.isEmpty) {
      return Answer(
        position == null ? S.askNoneOnWay(cat, name(to)) : S.askNoneAhead(cat, name(to)),
      );
    }

    // Asked for a price or a kind of food: say first whether SawAI knows any.
    final wish = q.budget == null && q.food == null ? null : S.wish(q.food, q.budget);
    final known = [
      for (final c in found)
        if (c.unmet == 0) c,
    ];
    Bi withWish(Bi text) =>
        wish == null || known.isNotEmpty ? text : _join(text, S.askNoneWith(wish));

    final first = found.first;
    final detail = found.length == 1
        ? S.askCatDetail(usualStop(cat))
        : _join(S.askCatDetail(usualStop(cat)), S.askCatOrder(cat));
    Answer reply(Bi text) => Answer(
      text,
      detail: detail,
      ways: found.take(3).toList(),
      to: to,
      priceAsked: q.budget != null,
    );
    if (checkGoal && goal != null && direct != null) {
      if (first.late) return reply(S.askCatNo(cat, name(to), clockBi(goal)));
      final yes = S.askCatYes(stopName(first), name(to), clockOf(first.arriveBy!));
      return reply(
        known.isNotEmpty && first.unmet > 0
            ? _join(S.askWishLate(cat, wish!, name(to), clockBi(goal)), yes)
            : withWish(yes),
      );
    }
    Duration quickest(List<StopChoice> of) =>
        of.map((c) => c.way.added).reduce((a, b) => a < b ? a : b);
    if (wish != null && known.isNotEmpty) {
      return reply(S.askWithFound(known.length, cat, wish, name(to), quickest(known)));
    }
    return reply(withWish(S.askCatFound(found.length, cat, name(to), quickest(found))));
  }

  Answer usual() {
    final from = q.place ?? here ?? kind(PlaceKind.home);
    if (from == null) return nowhere;
    final weekday = q.weekday ?? now.weekday;
    final days = S.days({weekday});
    List<Routine> drivesIn(List<Routine> routines) =>
        routines
            .where(
              (r) =>
                  r.type == RoutineType.trip &&
                  r.fromPlace == from &&
                  r.weekdays.contains(weekday) &&
                  (q.to == null || r.place == q.to),
            )
            .toList()
          ..sort((a, b) => a.minuteOfDay.compareTo(b.minuteOfDay));
    var drives = drivesIn(c.learned.routines);
    if (drives.isEmpty) drives = drivesIn(c.learned.shopRoutines);
    if (drives.isEmpty) return Answer(S.askNoUsual(name(from), days));
    // Today: the next one still to come. Another day: the first.
    final nowMin = minuteOf(now);
    final r = weekday == now.weekday
        ? drives.where((r) => r.minuteOfDay >= nowMin - 30).firstOrNull ?? drives.first
        : drives.first;
    var text = S.askUsual(days, name(from), clockBi(r.minuteOfDay), name(r.place), r.typical);
    // A habit at one place says more than one at a kind of shop.
    for (final s in c.learned.routines.followedBy(c.learned.shopHabits)) {
      if (s.type == RoutineType.stop &&
          s.weekdays.contains(weekday) &&
          s.nextPlace == r.place &&
          s.place != from) {
        text = _join(text, S.askUsualStop(name(s.place), clockBi(s.minuteOfDay)));
        break;
      }
    }
    return Answer(text);
  }

  Answer todaySoFar() {
    if (c.timeline.isEmpty) return const Answer(S.askNothingToday);
    var stops = 0, drives = 0;
    var road = Duration.zero;
    for (final item in c.timeline) {
      switch (item) {
        case StopItem():
          stops++;
        case MoveItem(mode: TripMode.drive):
          drives++;
          road += item.end.difference(item.start);
        case MoveItem():
          break;
      }
    }
    var text = S.askToday(stops, drives, road);
    final since = c.home.since;
    if (parked && here != null && since != null) {
      text = _join(text, S.askAtSince(name(here), clockOf(since)));
    }
    return Answer(text);
  }

  Answer whyQuiet() {
    final hush = c.home.hush;
    return switch (c.home.activity) {
      Activity.off => const Answer(S.askRecordingOff),
      Activity.waiting when hush == null => const Answer(S.askWaiting),
      Activity.unsure => const Answer(S.askUnsure),
      _ when hush == null => const Answer(S.askHasSuggestion),
      _ => Answer(hush.why, detail: S.askQuietRule),
    };
  }

  Answer offers() {
    if (c.offers.isEmpty) {
      return Answer(
        c.privateMode
            ? S.askNoOffersPrivate
            : c.downloads
            ? S.askNoOffersYet
            : S.askTurnOnOffers,
      );
    }
    final found = matchOffers(
      c.offers,
      places: c.learned.places.values.toList(),
      paths: c.paths,
      now: now,
    );
    if (found.isEmpty) return const Answer(S.askNoOffersNear);
    if (q.budget case final max?) {
      final within = [
        for (final m in found)
          if (m.offer.price case final price? when price <= max) m,
      ];
      return within.isEmpty
          ? Answer(S.askNoOffersWithin(dollars(max)))
          : Answer(S.askOffersWithin(within.length, dollars(max)), offers: within.take(3).toList());
    }
    return Answer(S.askOffers(found.length), offers: found.take(3).toList());
  }

  Answer sent() => c.sentTotal == 0
      ? const Answer(S.askNothingSent)
      : Answer(S.askSent(c.sentToday, c.sentTotal));
}

/// A shop's name in both languages, else its kind.
Bi poiName(Poi p) {
  final en = p.name, ar = p.nameAr;
  if (en == null && ar == null) return S.category(p.category);
  return Bi(en ?? ar!, ar ?? en!);
}

/// The same for a ranked stop: an offer may know a name the map doesn't.
Bi stopName(StopChoice c) => c.poi.name == null && c.poi.nameAr == null && c.offer != null
    ? c.offer!.business
    : poiName(c.poi);

/// An offer in a line: "Student combo", with its price if the text leaves it out.
Bi offerLine(Offer o) {
  final price = o.price == null ? null : dollars(o.price!);
  String line(String text) =>
      price == null || RegExp(r'\d').hasMatch(text) ? text : '$text, $price';
  return Bi(line(o.headline.en), line(o.headline.ar));
}

/// What a suggestion calls its stop: the shop it names, for a kind of shop.
Bi suggestedStop(int stop, ShopStop? shop, Learned l) =>
    shop == null ? l.label(stop) : poiName(shop.poi);

/// "Pharmacy on your way", or for a kind of shop the need first: "Café on your
/// way: Stories".
Bi suggestionTitle(int stop, ShopStop? shop, Learned l) {
  final kind = kindOfShop(stop);
  return kind == null || shop == null
      ? S.suggestTitle(l.label(stop))
      : S.suggestKindTitle(S.category(kind), poiName(shop.poi));
}

/// "4:35 PM" / "4:35 م".
Bi clockOf(DateTime t) => clockBi(minuteOf(t));

Bi _join(Bi a, Bi b) => Bi('${a.en} ${b.en}', '${a.ar} ${b.ar}');

DateTime _floor5(DateTime t) => DateTime(t.year, t.month, t.day, t.hour, t.minute - t.minute % 5);
