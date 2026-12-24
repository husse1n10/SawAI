// Home's "what's happening now", on Maya's simulated month.

import 'package:flutter_test/flutter_test.dart';
import 'package:sawai/drive/route_time.dart';
import 'package:sawai/home/now.dart';
import 'package:sawai/learn/learned.dart';
import 'package:sawai/learn/places.dart';
import 'package:sawai/suggest/record.dart';
import 'package:sawai/trips/store.dart';

import 'support/maya.dart';

final month = maya(days: 35);

/// What the phone would have stored by [t].
LearnData asOf(DateTime t) => LearnData(
  places: const [],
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

HomeNow at(
  DateTime t, {
  List<SuggestionRecord> past = const [],
  int? homeBy,
  bool suggestionsOn = true,
}) {
  final d = asOf(t);
  return homeWith(d, t, lastDeparture(d), past: past, homeBy: homeBy, suggestionsOn: suggestionsOn);
}

HomeNow homeWith(
  LearnData d,
  DateTime t,
  Departure? departure, {
  List<SuggestionRecord> past = const [],
  int? homeBy,
  bool suggestionsOn = true,
}) {
  return homeNow(
    now: t,
    running: true,
    data: d,
    learned: Learned.from(d, t),
    estimates: const [],
    homeBy: homeBy,
    past: past,
    departure: departure,
    suggestionsOn: suggestionsOn,
  );
}

SuggestionRecord pharmacyToday(DateTime made) => SuggestionRecord(
  id: 1,
  madeAt: made,
  at: campusId,
  stop: pharmacyId,
  dest: homeId,
  departAt: made,
  arriveAt: made,
  promised: made,
  dwell: const Duration(minutes: 8),
  weekdays: const {DateTime.friday},
);

void main() {
  test('recording off: nothing to work out', () {
    final d = asOf(DateTime(2026, 12, 31, 15));
    final h = homeNow(
      now: DateTime(2026, 12, 31, 15),
      running: false,
      data: d,
      learned: Learned.from(d, DateTime(2026, 12, 31, 15)),
      estimates: const [],
      homeBy: null,
      past: const [],
      departure: null,
    );
    expect(h.activity, Activity.off);
    expect(h.hush, isNull);
  });

  test('the location can’t be right: SawAI doesn’t say where you are, or suggest', () {
    final t = DateTime(2027, 1, 1, 15, 10);
    final d = asOf(t);
    final h = homeNow(
      now: t,
      running: true,
      data: d,
      learned: Learned.from(d, t),
      estimates: const [],
      homeBy: 18 * 60,
      past: const [],
      departure: null,
      unsure: true,
    );
    expect(h.activity, Activity.unsure);
    expect((h.place, h.since, h.next, h.drive, h.hush), (null, null, null, null, null));
    expect(h.homeBy, 18 * 60, reason: 'the goal stays');
  });

  test('nothing recorded yet: waiting', () {
    expect(at(DateTime(2026, 11, 29, 12)).activity, Activity.waiting);
  });

  test('the first days: parked, but still learning', () {
    final h = at(DateTime(2026, 12, 1, 12));
    expect(h.activity, Activity.parked);
    expect(h.next, isNull);
    expect(h.hush, Hush.learning);
  });

  test('a Thursday on campus: the drive home, and why SawAI is quiet', () {
    final h = at(DateTime(2026, 12, 31, 15));
    expect(h.activity, Activity.parked);
    expect(h.place, campusId);
    final next = h.next!;
    expect(next.to, homeId);
    expect(next.usual.hour * 60 + next.usual.minute, inInclusiveRange(15 * 60 + 55, 16 * 60 + 15));
    expect(next.leaveAt, next.usual, reason: 'not missed yet');
    expect(next.leg!.source, DriveSource.history);
    expect(next.leg!.duration, const Duration(minutes: 70));
    expect(next.arriveAt, next.usual.add(const Duration(minutes: 70)));
    expect(h.spare(homeId, next.arriveAt!), isNull, reason: 'no goal set');
    expect(h.hush, Hush.noPlan, reason: 'more than 30 min before leaving');

    expect(at(DateTime(2026, 12, 31, 15, 50)).hush, Hush.noErrand);
  });

  test('a Friday on campus: SawAI would speak, unless told not to', () {
    final t = DateTime(2027, 1, 1, 15, 10);
    final h = at(t);
    expect(h.next!.to, pharmacyId);
    expect(h.hush, isNull, reason: 'the suggestion is due');
    expect(at(t, past: [pharmacyToday(t)]).hush, Hush.alreadySuggested);
    expect(at(t, past: [pharmacyToday(DateTime(2026, 12, 25, 15, 10))]).hush, isNull);
    expect(at(t, suggestionsOn: false).hush, Hush.suggestionsOff);
    expect(at(t, homeBy: 16 * 60 + 30).hush, Hush.wouldBeLate);
  });

  test('driving on a Friday: probably to the pharmacy, with an arrival time', () {
    final h = at(DateTime(2027, 1, 1, 16));
    expect(h.activity, Activity.moving);
    expect(h.hush, Hush.moving);
    final d = h.drive!;
    expect(d.from, campusId);
    expect(d.to, pharmacyId, reason: 'Friday\'s routine, not the usual drive home');
    expect(d.leg!.duration, const Duration(minutes: 60));
    expect(d.arriveAt, d.since.add(const Duration(minutes: 60)));
  });

  group('the last stop has an end, on a Friday at 4 PM', () {
    final t = DateTime(2027, 1, 1, 16);
    final d = asOf(t);
    setUp(() => expect(d.visits.last.leave, isNotNull));

    test('but nothing moved since, so recording was off: waiting, not a drive', () {
      final h = homeWith(d, t, null, homeBy: 18 * 60);
      expect(h.activity, Activity.waiting);
      expect((h.place, h.since, h.drive, h.hush), (null, null, null, null));
      expect(h.homeBy, 18 * 60, reason: 'the goal stays');
    });

    test('left later than that: the drive starts when it left', () {
      final left = t.subtract(const Duration(minutes: 5));
      final h = homeWith(d, t, Departure(left, from: campusId));
      expect(h.activity, Activity.moving);
      expect((h.place, h.since), (campusId, left));
      expect((h.drive!.since, h.drive!.from, h.drive!.to), (left, campusId, pharmacyId));
      expect(h.drive!.arriveAt, left.add(const Duration(minutes: 60)));
    });

    test('left from somewhere else: moving, without guessing where to', () {
      final left = t.subtract(const Duration(minutes: 5));
      final h = homeWith(d, t, Departure(left));
      expect((h.activity, h.place, h.since), (Activity.moving, null, left));
      expect((h.drive!.from, h.drive!.to, h.drive!.arriveAt), (null, null, null));
      expect(h.hush, Hush.moving);
    });

    test('left this morning, after a night with recording off: moving', () {
      final morning = DateTime(2027, 1, 2, 9);
      final h = homeWith(d, morning, Departure(morning, from: campusId));
      expect((h.activity, h.since), (Activity.moving, morning));
    });
  });

  test('just home on a Thursday: the arrival, against the goal', () {
    final h = at(DateTime(2026, 12, 31, 17, 30), homeBy: 18 * 60);
    expect(h.activity, Activity.parked);
    expect(h.place, homeId);
    final a = h.arrival!;
    expect(a.from, campusId);
    expect(a.took, const Duration(minutes: 70));
    expect(h.spare(homeId, a.at)!.inMinutes, inInclusiveRange(35, 55));
    expect(h.spare(campusId, a.at), isNull, reason: 'the goal is about home');
    expect(at(DateTime(2026, 12, 31, 18, 30)).arrival, isNull, reason: 'over half an hour ago');
  });
}
