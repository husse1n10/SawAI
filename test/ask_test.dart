// Ask SawAI: redaction, the parser on the phone, and the answers, on Maya's
// simulated month. Plus shops and offers on the way.

import 'package:flutter_test/flutter_test.dart';
import 'package:sawai/ask/answer.dart';
import 'package:sawai/ask/local_parser.dart';
import 'package:sawai/ask/question.dart';
import 'package:sawai/ask/redact.dart';
import 'package:sawai/drive/route_time.dart';
import 'package:sawai/home/now.dart';
import 'package:sawai/home/other_stop.dart';
import 'package:sawai/l10n/strings.dart';
import 'package:sawai/learn/learned.dart';
import 'package:sawai/learn/places.dart';
import 'package:sawai/learn/schedule.dart';
import 'package:sawai/learn/shop_habits.dart';
import 'package:sawai/stops/corridor.dart';
import 'package:sawai/stops/offers.dart';
import 'package:sawai/stops/poi.dart';
import 'package:sawai/stops/prefs.dart';
import 'package:sawai/suggest/record.dart';
import 'package:sawai/trips/geo.dart';
import 'package:sawai/trips/store.dart';

import 'support/maya.dart';

final month = maya(days: 35);

const campus = LatLng(33.8347, 35.5381), pharmacy = LatLng(33.8140, 35.8520);
const homeAt = LatLng(33.8463, 35.9020), mid = LatLng(33.8000, 35.7000);

List<Place> places({String? pharmacyName}) => [
  Place(id: homeId, lat: homeAt.lat, lng: homeAt.lng, visits: 30),
  Place(id: campusId, lat: campus.lat, lng: campus.lng, visits: 25),
  Place(id: pharmacyId, lat: pharmacy.lat, lng: pharmacy.lng, visits: 5, name: pharmacyName),
  Place(id: familyId, lat: 33.90, lng: 35.95, visits: 5),
  Place(id: coffeeId, lat: 33.85, lng: 35.91, visits: 1),
];

/// What the phone would have stored by [t].
LearnData asOf(DateTime t, {String? pharmacyName, Schedule schedule = Schedule.none}) => LearnData(
  schedule: schedule,
  places: places(pharmacyName: pharmacyName),
  visits: [
    for (final v in month.visits)
      if (v.arrive.isBefore(t))
        Visit(
          placeId: v.placeId,
          arrive: v.arrive,
          leave: v.leave != null && v.leave!.isBefore(t) ? v.leave : null,
          byCar: v.byCar,
        ),
  ],
  trips: [
    for (final x in month.trips)
      if (!x.end.isAfter(t)) x,
  ],
  daysRecorded: 35,
);

/// Campus to home, the way Maya drives it: over the mountain, past Chtaura.
final road = [campus, mid, pharmacy, homeAt];

AskContext ctx(
  DateTime t, {
  int? homeBy,
  bool running = true,
  Map<Category, List<Poi>> pois = const {},
  List<Offer> offers = const [],
  bool downloads = false,
  bool privateMode = false,
  int sentToday = 0,
  int sentTotal = 0,
  Schedule schedule = Schedule.none,
  LatLng? position,
  bool unsure = false,
  bool moved = true,
}) {
  final d = asOf(t, schedule: schedule);
  final learned = Learned.from(d, t);
  return AskContext(
    now: t,
    home: homeNow(
      now: t,
      running: running,
      data: d,
      learned: learned,
      estimates: const [],
      homeBy: homeBy,
      past: const [],
      departure: moved ? lastDeparture(d) : null,
      unsure: unsure,
    ),
    learned: learned,
    data: d,
    homeBy: homeBy,
    pois: pois,
    paths: {(campusId, homeId): road},
    offers: offers,
    downloads: downloads,
    privateMode: privateMode,
    sentToday: sentToday,
    sentTotal: sentTotal,
    position: position,
  );
}

/// Asks in English or Arabic, through redaction and the phone's parser.
Answer ask(String text, AskContext c) {
  final r = redact(text, c.learned, c.now);
  return answer(resolve(parseLocally(r, now: c.now), r, c.learned), c);
}

Question parse(String text, DateTime now, {String? pharmacyName}) {
  final learned = Learned.from(asOf(now, pharmacyName: pharmacyName), now);
  final r = redact(text, learned, now);
  return resolve(parseLocally(r, now: now), r, learned);
}

final thursday = DateTime(2026, 12, 31, 15); // on campus, before the usual 4 PM drive
final friday = DateTime(2027, 1, 1, 15, 10); // on campus, the pharmacy day

void main() {
  group('redact', () {
    test('place names and times become tokens; home and campus stay', () {
      final learned = Learned.from(asOf(friday), friday);
      final r = redact('Can I stop at Place 3 and still be home by 6?', learned, friday);
      expect(r.text, 'Can I stop at P1 and still be home by T1?');
      expect(r.places, {'P1': pharmacyId});
      expect(r.times, {'T1': 18 * 60});
    });

    test('a name the driver gave, with an Arabic prefix and Arabic digits', () {
      final learned = Learned.from(asOf(friday, pharmacyName: 'صيدلية نور'), friday);
      final r = redact('فيني وقف بصيدلية نور قبل ٦:٣٠؟', learned, friday);
      expect(r.text, 'فيني وقف بP1 قبل T1؟');
      expect(r.places, {'P1': pharmacyId});
      expect(r.times, {'T1': 18 * 60 + 30});
    });

    test('a name as people type it: without marks, in one word, possessive', () {
      Redacted r(String name, String q) =>
          redact(q, Learned.from(asOf(friday, pharmacyName: name), friday), friday);
      expect(r('صيدليّة الأمل', 'كم من الوقت لصيدلية الامل').text, 'كم من الوقت لP1');
      expect(r('Nour Pharmacy', 'How long to Nour?').text, 'How long to P1?');
      expect(r('Rima’s house', "How long to rima's?").text, "How long to P1's?");
      expect(r('صيدلية زفيرون', 'كم من الوقت لزفيرون').text, 'كم من الوقت لP1');
      expect(r('Tamer', 'How long to tamer’s house').text, 'How long to P1’s house');
    });

    test('a word that a question needs stays, whatever a place is called', () {
      for (final (name, q) in [
        ('Quiet Corner', 'Why are you quiet?'),
        ('Discount House', 'Any discount near me?'),
        ('Usual Spot', 'When do I usually leave?'),
        ('مطعم متى', 'متى لازم اطلع؟'),
      ]) {
        final learned = Learned.from(asOf(friday, pharmacyName: name), friday);
        expect(redact(q, learned, friday).text, q, reason: name);
      }
    });

    test('a kind of shop, a day or an ordinary word in a name stays a word', () {
      final learned = Learned.from(asOf(friday, pharmacyName: 'The Friday Way Pharmacy'), friday);
      for (final q in [
        'Is there a pharmacy on the way?',
        'When do I leave on Friday?',
        'How long is the drive home?',
      ]) {
        expect(redact(q, learned, friday).text, q);
      }
    });

    test('times: AM and PM, 24 h, the next one round; lengths and numbers', () {
      final learned = Learned.from(asOf(friday), friday);
      final morning = DateTime(2027, 1, 1, 7);
      expect(redact('by 9', learned, morning).times, {'T1': 9 * 60});
      expect(redact('by 9', learned, friday).times, {'T1': 21 * 60});
      expect(redact('at 7:15 am', learned, friday).times, {'T1': 7 * 60 + 15});
      expect(redact('before 18:00', learned, friday).times, {'T1': 18 * 60});
      expect(redact('قبل 5 م', learned, morning).times, {'T1': 17 * 60});
      final r = redact('20 min drive, call 70123456', learned, friday);
      expect(r.text, '20 min drive, call #');
      expect(r.times, isEmpty);
    });
  });

  group('parser on the phone', () {
    void expectAsk(String text, Ask ask, {int? place, int? to, int? by, Category? cat, int? day}) {
      final q = parse(text, friday, pharmacyName: 'Nour Pharmacy');
      expect(q.ask, ask, reason: text);
      expect(q.place, place, reason: '$text: place');
      expect(q.to, to, reason: '$text: to');
      expect(q.by, by, reason: '$text: by');
      expect(q.category, cat, reason: '$text: category');
      if (day != null) expect(q.weekday, day, reason: '$text: weekday');
    }

    test('English', () {
      expectAsk('Will I be home by 6?', Ask.onTime, to: homeId, by: 18 * 60);
      expectAsk('Will I be home on time?', Ask.onTime, to: homeId);
      expectAsk('When should I leave to be home by 6:30?', Ask.whenLeave, to: homeId, by: 1110);
      expectAsk('How long from campus to home?', Ask.driveTime, place: campusId, to: homeId);
      expectAsk('How long to Nour Pharmacy?', Ask.driveTime, to: pharmacyId);
      expectAsk(
        'Can I stop at Nour Pharmacy and still be home by 6?',
        Ask.canStop,
        place: pharmacyId,
        to: homeId,
        by: 18 * 60,
      );
      expectAsk('Can I grab coffee on the way home?', Ask.canStop, to: homeId, cat: Category.cafe);
      expectAsk('Fuel on the way?', Ask.findStop, cat: Category.fuel);
      expectAsk(
        'When do I usually leave campus on Fridays?',
        Ask.usual,
        place: campusId,
        day: DateTime.friday,
      );
      expectAsk('Where did I go today?', Ask.today);
      expectAsk('Why are you quiet?', Ask.whyQuiet);
      expectAsk('Any offers on my way?', Ask.offers);
      expectAsk('What did you send?', Ask.sent);
      expectAsk('hello', Ask.help);
      expectAsk('Where can I eat?', Ask.findStop, cat: Category.food);
      expectAsk(
        'Can I grab a burger on the way home?',
        Ask.canStop,
        to: homeId,
        cat: Category.food,
      );
      final q = parse(r'Burgers under $10 on the way?', friday);
      expect((q.ask, q.food, q.budget, q.by), (Ask.findStop, Food.burgers, 10.0, null));
      expect(parse('A bakery under 3?', friday).food, isNull);
    });

    test('Arabic', () {
      expectAsk('هل سأصل إلى البيت قبل ٦؟', Ask.onTime, to: homeId, by: 18 * 60);
      expectAsk('متى لازم اطلع لأكون بالبيت الساعة 6؟', Ask.whenLeave, to: homeId, by: 18 * 60);
      expectAsk('قديش بدها لعند الجامعة؟', Ask.driveTime, to: campusId);
      expectAsk('في صيدلية عالطريق؟', Ask.findStop, cat: Category.pharmacy);
      expectAsk(
        'فيني وقف بالصيدلية وأوصل عالبيت قبل ٦؟',
        Ask.canStop,
        to: homeId,
        by: 18 * 60,
        cat: Category.pharmacy,
      );
      expectAsk('متى أغادر عادةً أيام الجمعة؟', Ask.usual, day: DateTime.friday);
      expectAsk('ليش ما اقترحت شي؟', Ask.whyQuiet);
      expectAsk('في عروض؟', Ask.offers);
      for (final b in [...S.askQuick, ...S.askExamples]) {
        expect(parse(b.ar, friday).ask, isNot(Ask.help), reason: b.ar);
        expect(parse(b.en, friday).ask, isNot(Ask.help), reason: b.en);
      }
    });

    test('Lebanese Arabizi, the common cases', () {
      expectAsk('jou3an, fi mat3am 3al tari2?', Ask.findStop, cat: Category.food);
      expectAsk('fi benzine 3al tari2?', Ask.findStop, cat: Category.fuel);
      expectAsk('emta lezem fell 3al beit?', Ask.whenLeave, to: homeId);
      expectAsk('adesh bad 3al jem3a?', Ask.driveTime, to: campusId);
    });

    test('a parser can only name places and times the driver asked about', () {
      final learned = Learned.from(asOf(friday), friday);
      final r = redact('Can I stop at Place 3?', learned, friday);
      final q = resolve(
        {
          'ask': 'canStop',
          'place': 'P7', // not in the question
          'to': '33.84,35.90', // not a token
          'by': '18:00', // not a token
          'category': 'casino',
          'weekday': 9,
        },
        r,
        learned,
      );
      expect(q.ask, Ask.canStop);
      expect([q.place, q.to, q.by, q.category, q.weekday], everyElement(isNull));
      expect(resolve({'ask': 'deleteEverything'}, r, learned).ask, Ask.help);
    });
  });

  group('answers', () {
    test('on time, against the goal or a time asked about', () {
      final c = ctx(thursday, homeBy: 18 * 60);
      final next = c.home.next!;
      final arrive = next.leaveAt.add(next.leg!.duration);
      expect(
        ask('Will I be home on time?', c).text.en,
        'Yes. Leaving at ${clockOf(next.leaveAt).en}, you’d reach Home around ${clockOf(arrive).en}, '
        '${S.duration(DateTime(2026, 12, 31, 18).difference(arrive)).en} before 6:00 PM.',
      );
      expect(ask('Will I be home by 5?', c).text.en, startsWith('Probably not.'));
      expect(ask('هل سأصل إلى البيت قبل ٥؟', c).text.ar, startsWith('على الأرجح لا.'));
      expect(ask('Will I be home on time?', c).detail!.en, contains('your own past drives'));
    });

    test('when to leave, and when it is already too late', () {
      final c = ctx(thursday, homeBy: 18 * 60);
      final leg = c.home.next!.leg!;
      final latest = DateTime(2026, 12, 31, 18).subtract(leg.duration + leg.margin);
      final floored = latest.subtract(Duration(minutes: latest.minute % 5));
      expect(
        ask('When should I leave?', c).text.en,
        startsWith('Leave by ${clockOf(floored).en} to reach Home by 6:00 PM.'),
      );
      expect(ask('When should I leave to be home by 4?', c).text.en, startsWith('You’d have'));
      expect(ask('When should I leave?', ctx(thursday)).text, S.askByWhen);
    });

    test('class: the schedule gives the time to beat', () {
      final monday = DateTime(2026, 12, 28, 7);
      Schedule at(int start) => Schedule([
        ClassTime(
          weekday: DateTime.monday,
          start: start,
          end: start + 180,
          since: DateTime(2026, 11, 29),
        ),
      ]);
      final c = ctx(monday, schedule: at(9 * 60 + 30));
      expect(
        ask('When should I leave for class?', c).text.en,
        startsWith('Leave by 8:15 AM to reach Campus by 9:30 AM.'),
      );
      expect(ask('Will I make it to class on time?', c).text.en, startsWith('Yes.'));
      expect(
        ask('Will I make it to class on time?', ctx(monday, schedule: at(8 * 60))).text.en,
        startsWith('Probably not.'),
      );
      expect(ask('هل أصل إلى المحاضرة على الوقت؟', c).text.ar, startsWith('نعم.'));
      expect(ask('When should I leave for class?', ctx(monday)).text, S.askByWhen);
    });

    test('drive time, and a drive SawAI hasn’t seen enough of', () {
      final c = ctx(thursday);
      expect(ask('How long to home?', c).text.en, startsWith('Campus to Home usually takes 1'));
      expect(ask('How long to Place 4?', c).text.en, startsWith('I don’t know the drive'));
    });

    test('a stop at one of the driver’s places, with the usual length of stay', () {
      final c = ctx(friday, homeBy: 18 * 60);
      final a = ask('Can I stop at Place 3 and still be home by 6?', c);
      expect(
        a.text.en,
        matches(
          RegExp(
            r'^Yes\. Leaving at 3:\d\d PM, you can stop at Place 3 and still reach Home by 5:\d[05] PM\.$',
          ),
        ),
      );
      expect(a.detail!.en, startsWith('This counts '));
      final late = ask('Can I stop at Place 3 and still be home by 4:30?', c);
      expect(late.text.en, startsWith('Not by 4:30 PM.'));
    });

    test('shops on the road the driver drove, timed from the usual departure', () {
      final fuel = [
        // Next to campus: not on the way.
        Poi(id: 1, category: Category.fuel, lat: campus.lat + 0.0005, lng: campus.lng),
        // On the mountain road, about 100 m off it.
        Poi(id: 2, category: Category.fuel, lat: mid.lat + 0.0009, lng: mid.lng, name: 'Total'),
        // A kilometre away.
        Poi(id: 3, category: Category.fuel, lat: mid.lat + 0.01, lng: mid.lng),
      ];
      final c = ctx(thursday, homeBy: 18 * 60, pois: {Category.fuel: fuel});
      final a = ask('Fuel on the way?', c);
      expect(
        a.text.en,
        'One fuel station on your usual road to Home. A stop there adds about 5\u00A0min.',
      );
      expect(a.ways.single.way.poi.name, 'Total');
      expect(a.ways.single.arriveBy, isNotNull);
      expect(ask('Can I get fuel and still be home by 6?', c).text.en, startsWith('Yes. Total'));
      expect(
        ask('Can I get fuel and still be home by 4?', c).text.en,
        startsWith('Not by 4:00 PM.'),
      );
      expect(ask('Pharmacy on the way?', c).text.en, S.askTurnOnLists(Category.pharmacy).en);
      expect(
        ask('Pharmacy on the way?', ctx(thursday, downloads: true)).text.en,
        S.askNoList(Category.pharmacy).en,
      );
    });

    test('in private mode, a missing list isn’t promised', () {
      final c = ctx(thursday, downloads: true, privateMode: true);
      expect(
        ask('Pharmacy on the way?', c).text.en,
        'I don’t have the list of pharmacies, and private mode is on, so I can’t download it.',
      );
      expect(ask('Any offers?', c).text, S.askNoOffersPrivate);
    });

    group('a price or a kind of food', () {
      Poi place(int id, String name, {double off = 0, Set<Food> foods = const {}}) => Poi(
        id: id,
        category: Category.food,
        lat: mid.lat + off,
        lng: mid.lng,
        name: name,
        foods: foods,
      );
      final grill = place(1, 'Grill'), pizza = place(2, 'Pizza', off: 0.002, foods: {Food.pizza});
      Offer meal(Poi at, double price) => Offer(
        id: 'm${at.id}',
        business: Bi.same(at.name!),
        headline: const Bi.same('Student meal'),
        lat: at.lat,
        lng: at.lng,
        category: Category.food,
        price: price,
        verified: true,
      );
      AskContext c({List<Offer> offers = const [], int? homeBy}) => ctx(
        thursday,
        pois: {
          Category.food: [grill, pizza],
        },
        offers: offers,
        homeBy: homeBy,
      );

      test('with a time in the question, the answer is yes or no', () {
        for (final (q, yes) in [
          ('Can I eat and be home by 6?', 'Yes'),
          ('Can I eat and be home by 4:30?', 'No'),
          ('Food on the way and home by 6?', 'Yes'),
          ('فيني آكل وكون بالبيت قبل ٦؟', 'Yes'),
          ('Food on the way?', '2 places'),
        ]) {
          expect(ask(q, c()).text.en, startsWith(yes), reason: q);
        }
      });
      List<String?> names(Answer a) => [for (final w in a.ways) w.poi.name];

      test('somewhere to eat', () {
        for (final q in ['Somewhere to eat on the way?', 'I’m hungry', 'في مطعم عالطريق؟']) {
          final a = ask(q, c());
          expect(names(a), ['Grill', 'Pizza'], reason: q);
          expect(a.priceAsked, isFalse);
        }
        expect(
          ask('Somewhere to eat on the way?', c()).text.en,
          startsWith('2 places to eat on your usual road to Home.'),
        );
      });

      test('under a price: what is known to fit comes first', () {
        final a = ask(r'Lunch under $5 on the way?', c(offers: [meal(pizza, 4), meal(grill, 7)]));
        expect(names(a), ['Pizza', 'Grill']);
        expect(a.priceAsked, isTrue);
        expect(
          a.text.en,
          startsWith(r'One place to eat with something for $5 or less on your usual road to Home.'),
        );
        expect([for (final w in a.ways) (w.price, w.overBudget)], [(4.0, false), (null, true)]);
      });

      test('no known price: says so, and shows what there is', () {
        final a = ask(r'Lunch under $5 on the way?', c());
        expect(names(a), ['Grill', 'Pizza']);
        expect(a.text.en, startsWith('2 places to eat on your usual road to Home.'));
        expect(a.text.en, endsWith(r'I don’t know of one with something for $5 or less.'));
        expect(ask('في اكل تحت 5 دولار؟', c()).text.ar, contains('لا أعرف إن كان أيٌّ منها'));
      });

      test('a kind of food, with a price too', () {
        final a = ask('Pizza on the way?', c());
        expect(names(a).first, 'Pizza');
        expect(a.text.en, startsWith('One place to eat with pizza on your usual road to Home.'));
        expect(
          ask(r'Pizza under $8?', c(offers: [meal(pizza, 6)])).text.en,
          startsWith(r'One place to eat with pizza for $8 or less on your usual road'),
        );
        expect(
          ask('Sushi on the way?', c()).text.en,
          endsWith('I don’t know of one with Asian food.'),
        );
      });

      test('and still home in time', () {
        final a = ask(r'Can I grab pizza under $8 and still be home by 7?', c());
        expect(a.text.en, startsWith('Yes. Pizza is on your way, and'));
        expect(a.text.en, endsWith(r'I don’t know of one with pizza for $8 or less.'));
        final late = ask(r'Can I grab pizza and still be home by 5?', c());
        expect(late.text.en, startsWith('Not by 5:00 PM.'));
        expect(late.text.en, isNot(contains('I don’t know')));
      });

      test('offers under a price', () {
        final two = [meal(pizza, 4), meal(grill, 7)];
        final a = ask(r'Any offers under $5?', c(offers: two));
        expect(a.offers.single.offer.price, 4);
        expect(a.text.en, r'One offer for $5 or less near your usual places and drives.');
        expect(ask(r'Any offers under $3?', c(offers: two)).offers, isEmpty);
        expect(ask('Any offers?', c(offers: two)).offers, hasLength(2));
      });
    });

    test('every shop on the way is checked against the goal, not just the first three', () {
      // The road drops towards [mid]; [off] is degrees north of it.
      Poi fuel(int id, double lng, double off) => Poi(
        id: id,
        category: Category.fuel,
        lat: mid.lat + (campus.lat - mid.lat) * (mid.lng - lng) / (mid.lng - campus.lng) + off,
        lng: lng,
        name: 'F$id',
      );
      // Three on side roads, 260 m off, before the one right on the road.
      final list = [
        for (final (i, lng) in [35.690, 35.693, 35.696].indexed) fuel(i + 1, lng, 0.0024),
        fuel(4, 35.7, 0),
      ];
      // Arrivals are rounded up to 5 min. On a day she is still there at
      // 4:07, the longer detour takes 5:25 to 5:30.
      final c = [
        for (var day = 14; day <= 31; day++)
          ctx(DateTime(2026, 12, day, 16, 7), pois: {Category.fuel: list}),
      ].firstWhere((c) => c.home.place == campusId && c.home.activity == Activity.parked);
      final all = ask('Fuel on the way?', c);
      expect(all.ways, hasLength(3));
      expect(all.ways.first.poi.id, 4);
      expect(all.detail!.en, contains('Ordered by extra time'));
      // Only the fourth one makes it.
      final a = ask('Can I get fuel and still be home by 5:25?', c);
      expect(a.text.en, startsWith('Yes. F4 is on your way'));
      expect([for (final w in a.ways) w.late], [false, true, true]);
    });

    test('while driving: only what is ahead, and nothing off the usual road', () {
      final fuel = [
        Poi(id: 1, category: Category.fuel, lat: mid.lat, lng: mid.lng, name: 'Behind'),
        Poi(id: 2, category: Category.fuel, lat: 33.8138, lng: 35.8500, name: 'Ahead'),
      ];
      // 40 minutes into the drive home, past the first one.
      final driving = DateTime(2026, 12, 31, 16, 50);
      AskContext at(LatLng? p) => ctx(driving, pois: {Category.fuel: fuel}, position: p);
      expect(at(null).home.activity, Activity.moving);
      List<String?> names(Answer a) => [for (final w in a.ways) w.poi.name];
      expect(names(ask('Fuel on the way?', at(const LatLng(33.8046, 35.75)))), ['Ahead']);
      expect(names(ask('Fuel on the way?', at(null))), ['Behind', 'Ahead']);
      expect(
        ask('Fuel on the way?', at(const LatLng(33.835, 35.885))).text.en,
        S.askNoneAhead(Category.fuel, S.home).en,
      );
      expect(
        ask('Fuel on the way?', at(const LatLng(33.9, 35.75))).text.en,
        S.askOffRoad(S.home).en,
      );
    });

    test('usual drives on a weekday', () {
      final c = ctx(thursday);
      expect(
        ask('When do I usually leave campus on Fridays?', c).text.en,
        matches(
          RegExp(
            r'^On Fridays you usually leave Campus around 3:\d\d PM for Place 3\. The drive takes about 1\u00A0h\.$',
          ),
        ),
      );
      expect(
        ask('When do I usually leave home on Mondays?', c).text.en,
        matches(RegExp(r'^On Mondays you usually leave Home around 7:\d\d AM for Campus\.')),
      );
      expect(
        ask('When do I usually leave Place 4 on Tuesdays?', c).text.en,
        startsWith('I haven’t seen'),
      );
    });

    test('why SawAI is quiet, recording off, and what left the phone', () {
      expect(ask('Why are you quiet?', ctx(thursday)).text, Hush.noPlan.why);
      expect(ask('Why are you quiet?', ctx(thursday, running: false)).text, S.askRecordingOff);
      // The location can't be right: no answer that depends on where they are.
      final lost = ctx(thursday, homeBy: 18 * 60, unsure: true);
      expect(ask('Why are you quiet?', lost).text, S.askUnsure);
      expect(ask('Will I be home by 6?', lost).text, S.askUnsure);
      // Recording was turned off and on again at a stop: that isn't a drive.
      final restarted = ctx(DateTime(2026, 12, 31, 16, 50), homeBy: 18 * 60, moved: false);
      expect(ask('Why are you quiet?', restarted).text, S.askWaiting);
      expect(ask('Will I be home by 6?', restarted).text, S.askWhereAreYou);
      expect(ask('What did you send?', ctx(thursday)).text, S.askNothingSent);
      expect(
        ask('What did you send?', ctx(thursday, sentToday: 2, sentTotal: 14)).text.en,
        startsWith('Requests that left your phone: 2 today, 14 in all.'),
      );
      expect(ask('hello', ctx(thursday)).examples, isNotEmpty);
    });

    test('offers near the driver’s places and drives, on the way first', () {
      Offer offer(String id, double lat, double lng, {DateTime? until}) => Offer(
        id: id,
        business: Bi(id, id),
        headline: const Bi('10% off', 'خصم 10%'),
        lat: lat,
        lng: lng,
        until: until,
        sample: true,
      );
      final offers = [
        offer('far', 34.4, 35.8), // Tripoli
        offer('home', homeAt.lat + 0.001, homeAt.lng), // 110 m from home, end of the road
        offer('road', mid.lat - 0.0009, mid.lng),
        offer('old', mid.lat, mid.lng, until: DateTime(2026, 12, 1)),
      ];
      expect(ask('Any offers?', ctx(thursday)).text, S.askTurnOnOffers);
      final a = ask('Any offers?', ctx(thursday, offers: offers));
      expect(a.text.en, '2 offers near your usual places and drives.');
      expect([for (final m in a.offers) m.offer.id], ['road', 'home']);
      expect(a.offers.first.toPlace, homeId);
      expect(a.offers.last.atPlace, homeId);
    });
  });

  group('another shop, on Home', () {
    // Fridays: the usual pharmacy, a detour, makes home later than a shop on
    // the road itself.
    final usual = Poi(id: 1, category: Category.pharmacy, lat: pharmacy.lat, lng: pharmacy.lng);
    final onRoad = Poi(
      id: 2,
      category: Category.pharmacy,
      lat: mid.lat,
      lng: mid.lng,
      name: 'Mid Pharmacy',
    );
    final cafe = Poi(id: 3, category: Category.cafe, lat: mid.lat, lng: mid.lng, name: 'Café');
    final all = {
      Category.pharmacy: [usual, onRoad],
      Category.cafe: [cafe],
    };
    Offer deal(Poi at, {bool students = false}) => Offer(
      id: 'o${at.id}',
      business: const Bi.same('Mid Pharmacy'),
      headline: const Bi.same('10% off'),
      lat: at.lat,
      lng: at.lng,
      category: at.category,
      eligibility: students ? Eligibility.students : Eligibility.everyone,
      verified: true,
    );
    OtherStop? other(
      AskContext c, {
      SuggestionRecord? active,
      List<Offer> offers = const [],
      Map<Category, List<Poi>>? pois,
      StopPrefs prefs = StopPrefs.none,
    }) => otherStop(
      active: active,
      home: c.home,
      data: c.data,
      learned: c.learned,
      estimates: const [],
      pois: pois ?? all,
      paths: c.paths,
      offers: offers,
      now: c.now,
      prefs: prefs,
    );
    SuggestionRecord suggested(AskContext c) => SuggestionRecord(
      id: 1,
      madeAt: c.now,
      at: campusId,
      stop: pharmacyId,
      dest: homeId,
      departAt: friday.add(const Duration(minutes: 25)),
      arriveAt: friday.add(const Duration(minutes: 110)),
      promised: friday.add(const Duration(minutes: 120)),
      dwell: const Duration(minutes: 8),
      weekdays: const {DateTime.friday},
    );

    test('no time for the usual pharmacy: one that still fits', () {
      final relaxed = ctx(friday, homeBy: 20 * 60);
      expect(relaxed.home.late, isNull);
      expect(other(relaxed), isNull);

      final tight = ctx(friday, homeBy: 17 * 60 + 5);
      expect(tight.home.hush, Hush.wouldBeLate);
      expect(tight.home.late?.stop, pharmacyId);
      final o = other(tight)!;
      expect(o.choice.poi, same(onRoad));
      expect(o.choice.arriveBy!.isAfter(DateTime(2027, 1, 1, 17, 5)), isFalse);
      expect(o.dest, homeId);

      expect(other(ctx(friday, homeBy: 16 * 60)), isNull, reason: 'nothing makes it');
      expect(
        other(
          tight,
          pois: {
            Category.cafe: [cafe],
          },
        ),
        isNull,
        reason: 'what the usual stop is isn’t known',
      );
    });

    test('a suggestion for a kind of shop: the one it named is the usual one', () {
      final c = ctx(friday);
      final base = suggested(c);
      SuggestionRecord named(Poi shop) => SuggestionRecord(
        id: 1,
        madeAt: base.madeAt,
        at: base.at,
        stop: anyShop(Category.pharmacy),
        dest: base.dest,
        departAt: base.departAt,
        arriveAt: base.arriveAt,
        promised: base.promised,
        dwell: base.dwell,
        weekdays: base.weekdays,
        // Read back from the database: equal, not the same object.
        shop: ShopStop(
          Poi(id: shop.id, category: shop.category, lat: shop.lat, lng: shop.lng, name: 'X'),
          alongM: 9000,
        ),
      );
      expect(other(c, active: named(onRoad)), isNull);
      expect(other(c, active: named(onRoad), offers: [deal(onRoad)])!.same, isTrue);
    });

    test('with a suggestion: only a shop with an offer they can use', () {
      final c = ctx(friday);
      final active = suggested(c);
      expect(other(c, active: active), isNull);
      final o = other(c, active: active, offers: [deal(onRoad)])!;
      expect((o.choice.poi, o.same), (onRoad, false));
      expect(other(c, active: active, offers: [deal(onRoad, students: true)]), isNull);
      expect(
        other(
          c,
          active: active,
          offers: [deal(onRoad, students: true)],
          prefs: const StopPrefs(student: true),
        ),
        isNotNull,
      );
      final here = other(c, active: active, offers: [deal(onRoad), deal(usual)])!;
      expect((here.choice.poi, here.same), (usual, true));
      expect(
        other(c, active: active, offers: [deal(cafe)]),
        isNull,
        reason: 'another kind',
      );
    });
  });

  group('the road', () {
    test('a drive is thinned to a point every 50 m or so, keeping the end', () {
      final start = DateTime(2026, 12, 1, 8);
      final fixes = [
        for (var i = 0; i <= 100; i++)
          Fix(
            time: start.add(Duration(seconds: i)),
            lat: 33.8 + i * 0.0001,
            lng: 35.5,
            accuracy: 5,
          ),
      ];
      final path = thinPath(fixes);
      expect(path.length, inInclusiveRange(20, 25));
      expect(path.last.lat, closeTo(33.81, 1e-9));
    });

    test('shops in the order the driver passes them, none at either end', () {
      Poi at(int id, double lat, double lng) =>
          Poi(id: id, category: Category.bakery, lat: lat, lng: lng);
      final found = onTheWay(road, [
        at(1, pharmacy.lat + 0.001, pharmacy.lng), // near Chtaura
        at(2, mid.lat, mid.lng + 0.002), // on the mountain
        at(3, homeAt.lat, homeAt.lng + 0.0005), // at home: excluded
      ]);
      expect([for (final w in found) w.poi.id], [2, 1]);
      expect(found.first.offM, lessThan(maxOffM));
      expect(found.first.added, greaterThanOrEqualTo(usualStop(Category.bakery)));
    });
  });
}
