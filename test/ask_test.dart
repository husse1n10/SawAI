// Ask SawAI: redaction, the parser on the phone, and the answers, on Maya's
// simulated month. Plus shops and offers on the way.

import 'package:flutter_test/flutter_test.dart';
import 'package:sawai/ask/answer.dart';
import 'package:sawai/ask/local_parser.dart';
import 'package:sawai/ask/question.dart';
import 'package:sawai/ask/redact.dart';
import 'package:sawai/drive/route_time.dart';
import 'package:sawai/home/now.dart';
import 'package:sawai/l10n/strings.dart';
import 'package:sawai/learn/learned.dart';
import 'package:sawai/learn/places.dart';
import 'package:sawai/learn/schedule.dart';
import 'package:sawai/stops/corridor.dart';
import 'package:sawai/stops/offers.dart';
import 'package:sawai/stops/poi.dart';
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
  int sentToday = 0,
  int sentTotal = 0,
  Schedule schedule = Schedule.none,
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
    ),
    learned: learned,
    data: d,
    homeBy: homeBy,
    pois: pois,
    paths: {(campusId, homeId): road},
    offers: offers,
    downloads: downloads,
    sentToday: sentToday,
    sentTotal: sentTotal,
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
