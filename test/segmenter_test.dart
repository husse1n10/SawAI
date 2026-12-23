// Stay and trip detection on simulated days.

import 'package:flutter_test/flutter_test.dart';
import 'package:sawai/trips/geo.dart';
import 'package:sawai/trips/segmenter.dart';
import 'package:sawai/trips/trust.dart';

import 'support/sim.dart';

final t0 = DateTime(2026, 12, 18, 15, 0);

// Where a parameter hides the name.
const _drive = drive;

List<SegmentEvent> run(Segmenter seg, List<Fix> fixes) => [for (final f in fixes) ...seg.add(f)];

void main() {
  test('campus, pharmacy stop, home: three stays and two drives', () {
    final seg = Segmenter();
    final day = <Fix>[];
    day.addAll(still(campus, t0, const Duration(minutes: 20)));
    day.addAll(drive(campus, pharmacy, after(day)));
    day.addAll(still(pharmacy, after(day), const Duration(minutes: 8)));
    day.addAll(drive(pharmacy, home, after(day)));
    day.addAll(still(home, after(day), const Duration(minutes: 30)));

    final events = run(seg, day);
    final stays = events.whereType<StayStarted>().map((e) => e.stay).toList();
    final trips = events.whereType<TripEnded>().map((e) => e.trip).toList();

    expect(stays, hasLength(3));
    expect(distanceM(stays[1].lat, stays[1].lng, pharmacy.$1, pharmacy.$2), lessThan(40));
    expect(trips, hasLength(2));
    expect(trips.every((t) => t.mode == TripMode.drive), isTrue);
    expect(trips[0].from, same(stays[0]));
    expect(trips[0].to, same(stays[1]));
    // Campus to Chtaura is about 29 km in a straight line.
    expect(trips[0].distanceM / 1000, closeTo(29, 2));
    expect(events.whereType<StayEnded>(), hasLength(2));
    expect(seg.isStill, isTrue);
  });

  test('a two-minute traffic jam is not a stop', () {
    final seg = Segmenter();
    final mid = (33.83, 35.70);
    final day = <Fix>[];
    day.addAll(still(campus, t0, const Duration(minutes: 10)));
    day.addAll(drive(campus, mid, after(day)));
    day.addAll(still(mid, after(day), const Duration(minutes: 2), every: 10));
    day.addAll(drive(mid, home, after(day)));
    day.addAll(still(home, after(day), const Duration(minutes: 10)));

    final events = run(seg, day);
    expect(events.whereType<StayStarted>(), hasLength(2));
    final trips = events.whereType<TripEnded>().toList();
    expect(trips, hasLength(1));
    expect(trips.single.trip.to.arrive.isAfter(trips.single.trip.start), isTrue);
  });

  test('inaccurate fixes are ignored', () {
    final seg = Segmenter();
    final noisy = still(campus, t0, const Duration(minutes: 10), acc: 400);
    expect(run(seg, noisy), isEmpty);
    expect(seg.isStill, isFalse);
  });

  test('a stay is confirmed by time when fixes stop arriving indoors', () {
    final seg = Segmenter();
    run(seg, still(home, t0, const Duration(minutes: 1)));
    expect(seg.isStill, isFalse);
    final events = seg.tick(t0.add(const Duration(minutes: 5)));
    expect(events.single, isA<StayStarted>());
    expect(seg.isStill, isTrue);
  });

  test('a short walk between nearby places is not a trip', () {
    final seg = Segmenter();
    final nextDoor = (campus.$1 + 0.0018, campus.$2); // about 200 m north
    final day = <Fix>[];
    day.addAll(still(campus, t0, const Duration(minutes: 10)));
    day.addAll(drive(campus, nextDoor, after(day), speed: 1.4));
    day.addAll(still(nextDoor, after(day), const Duration(minutes: 10)));

    final events = run(seg, day);
    expect(events.whereType<StayStarted>(), hasLength(2));
    expect(events.whereType<TripEnded>(), isEmpty);
  });

  group('wrong locations', () {
    const min = Duration(minutes: 1);
    List<Stay> stays(List<SegmentEvent> e) => [for (final s in e.whereType<StayStarted>()) s.stay];
    List<Trip> trips(List<SegmentEvent> e) => [for (final t in e.whereType<TripEnded>()) t.trip];
    double off(Stay s, (double, double) p) => distanceM(s.lat, s.lng, p.$1, p.$2);

    /// Parked on campus, the drive home, parked at home.
    ({List<Fix> all, DateTime leave, DateTime arrive}) commute() {
      final day = still(campus, t0, min * 30);
      final leave = day.last.time;
      day.addAll(drive(campus, home, leave));
      final arrive = after(day);
      day.addAll(still(home, arrive, min * 60));
      return (all: day, leave: leave, arrive: arrive);
    }

    for (final (name, length) in [
      ('one wrong point', Duration.zero),
      ('ten minutes', min * 10),
      ('two hours', min * 120),
    ]) {
      test('parked, $name at the airport: the stop goes on', () {
        final seg = Segmenter();
        final real = still(campus, t0, min * 240);
        final lie = wrong(t0.add(min * 60 + const Duration(seconds: 15)), length);
        final events = run(seg, replaced(real, lie));
        expect(events.whereType<StayEnded>(), isEmpty);
        expect(trips(events), isEmpty);
        expect(off(stays(events).single, campus), lessThan(40));
        expect(seg.isStill, isTrue);
      });
    }

    for (final (name, length) in [('one wrong point', Duration.zero), ('ten minutes', min * 10)]) {
      test('driving, $name at the airport: still the same drive', () {
        final day = commute();
        final lie = wrong(day.leave.add(min * 12 + const Duration(seconds: 5)), length, every: 10);
        final whole = trips(run(Segmenter(), day.all)).single;
        final events = run(Segmenter(), replaced(day.all, lie));
        expect(stays(events), hasLength(2));
        final trip = trips(events).single;
        expect((trip.start, trip.end), (whole.start, whole.end));
        expect(trip.distanceM, closeTo(whole.distanceM, whole.distanceM * 0.01));
      });
    }

    test('drove home during an hour of it: no drive made up, both stops right', () {
      final day = commute();
      final from = day.leave.subtract(min * 20);
      final events = run(Segmenter(), replaced(day.all, wrong(from, min * 55)));
      final s = stays(events);
      expect(s, hasLength(2));
      expect(off(s.first, campus), lessThan(40));
      expect(off(s.last, home), lessThan(40));
      // When they left and arrived isn't known, so neither is the drive.
      expect(s.first.leave!.isAfter(from), isFalse);
      expect(s.last.arrive.isBefore(from.add(min * 55)), isFalse);
      expect(trips(events), isEmpty);
    });

    test('left in the last minutes of it: the drive counts', () {
      final day = commute();
      final lie = wrong(day.leave.subtract(min * 5), min * 8);
      final events = run(Segmenter(), replaced(day.all, lie));
      final trip = trips(events).single;
      expect(off(trip.from!, campus), lessThan(40));
      expect(off(trip.to, home), lessThan(40));
      expect(trip.end.difference(day.arrive).abs(), lessThan(min));
      expect(trip.start.difference(day.leave).abs(), lessThanOrEqualTo(min * 6));
    });

    test('a first location from another continent is forgotten', () {
      const california = (37.4220, -122.0841);
      final day = commute();
      final events = run(Segmenter(), [
        ...wrong(t0.subtract(const Duration(seconds: 5)), Duration.zero, at: california),
        ...day.all,
      ]);
      expect(stays(events), hasLength(2));
      expect(off(stays(events).first, campus), lessThan(40));
      expect(trips(events).single.distanceM / 1000, closeTo(33, 2));
    });

    test('recording started during it: the real place is kept once the car moves', () {
      final day = commute();
      final lie = wrong(t0, min * 10);
      final events = run(Segmenter(), replaced(day.all, lie));
      final s = stays(events);
      // The airport can't be told from a real place, but nobody drove there.
      expect([for (final x in s.skip(1)) off(x, campus) < 40], [true, false]);
      expect(s[1].arrive.difference(lie.last.time), lessThanOrEqualTo(min));
      expect(s[1].leave!.difference(day.leave).abs(), lessThanOrEqualTo(min));
      final trip = trips(events).single;
      expect(trip.from, same(s[1]));
      expect(trip.to, same(s[2]));
      expect(trip.distanceM / 1000, closeTo(33, 2));
    });

    test('five hours without a location, then home: two stops, not a five-hour drive', () {
      final day = still(campus, t0, min * 30);
      final back = day.last.time.add(min * 300);
      day.addAll(still(home, back, min * 30));
      final events = run(Segmenter(), day);
      final s = stays(events);
      expect(s, hasLength(2));
      expect(s.first.leave, t0.add(min * 30));
      expect(s.last.arrive, back);
      expect(trips(events), isEmpty);
    });

    test('a flight: both ends are kept, and no drive between them', () {
      const istanbul = (41.2753, 28.7519), hotel = (41.0370, 28.9850);
      final day = still(airport, t0, min * 60);
      final landed = day.last.time.add(min * 90); // 990 km, 660 km/h
      day.addAll(still(istanbul, landed, min * 40));
      day.addAll(drive(istanbul, hotel, after(day)));
      day.addAll(still(hotel, after(day), min * 60));
      final events = run(Segmenter(), day);
      final s = stays(events);
      expect(s, hasLength(3));
      expect(off(s[1], istanbul), lessThan(40));
      expect(s[1].arrive, landed, reason: 'kept from the first location there');
      expect(off(s[2], hotel), lessThan(40));
      final trip = trips(events).single;
      expect(trip.from, same(s[1]));
      expect(trip.to, same(s[2]));
    });

    test('a night without a location, then leaving: the drive starts in the morning', () {
      final evening = still(home, t0, min * 60);
      final morning = evening.last.time.add(min * 600);
      final day = [...evening, ...drive(home, campus, morning)];
      day.addAll(still(campus, after(day), min * 30));
      final events = run(Segmenter(), day);
      final trip = trips(events).single;
      expect(off(trip.from!, home), lessThan(40));
      expect(trip.start.difference(morning).abs(), lessThan(min));
      expect(stays(events).first.leave, trip.start);
    });

    test('a tunnel, and the jump at its end: one drive', () {
      final day = commute();
      final enter = day.leave.add(min * 10), exit = enter.add(const Duration(seconds: 90));
      final at = day.all.lastWhere((f) => !f.time.isAfter(enter));
      // The phone keeps reporting the entrance until it is out.
      final stuck = wrong(enter, exit.difference(enter), at: (at.lat, at.lng), every: 10);
      final events = run(Segmenter(), replaced(day.all, stuck));
      expect(stays(events), hasLength(2));
      final trip = trips(events).single;
      expect(trip.start.difference(day.leave).abs(), lessThan(min));
      expect(trip.distanceM / 1000, closeTo(33, 2));
    });

    test('no location for five minutes on the road is not a stop', () {
      final seg = Segmenter();
      final day = commute();
      final from = day.leave.add(min * 10);
      final events = <SegmentEvent>[];
      for (final f in day.all.where((f) => f.time.isBefore(from))) {
        events.addAll(seg.add(f));
      }
      for (var i = 1; i <= 5; i++) {
        events.addAll(seg.tick(from.add(min * i)));
      }
      expect(stays(events), hasLength(1), reason: 'only campus');
      for (final f in day.all.where((f) => f.time.isAfter(from.add(min * 5)))) {
        events.addAll(seg.add(f));
      }
      expect(stays(events), hasLength(2));
      expect(trips(events), hasLength(1));
    });

    test('driven into an underground car park: the stop is found all the same', () {
      final seg = Segmenter();
      final day = [...still(campus, t0, min * 30)];
      day.addAll(drive(campus, home, after(day)));
      final events = run(seg, day);
      for (var i = 1; i <= 14; i++) {
        events.addAll(seg.tick(day.last.time.add(min * i)));
      }
      expect(stays(events), hasLength(2));
      expect(trips(events), hasLength(1));
    });

    test('at the airport again, after a silence long enough to drive there', () {
      final real = still(campus, t0, min * 240);
      final first = wrong(t0.add(min * 60), min * 10);
      final silence = first.last.time.add(min * 10);
      final again = wrong(silence.add(min * 4), min * 30);
      final seen = [
        for (final f in replaced(replaced(real, first), again))
          if (!(f.time.isAfter(silence) && f.time.isBefore(again.first.time))) f,
      ];
      final events = run(Segmenter(), seen);
      expect(stays(events), hasLength(1));
      expect(trips(events), isEmpty);
    });

    /// Home, the drive to campus, then parked there with the airport for
    /// [length] after five minutes of nothing: long enough to drive there.
    ({List<Fix> all, List<Fix> lie}) silenceThenAirport(Duration length, {bool drive = true}) {
      final day = drive ? still(home, t0, min * 10) : <Fix>[];
      if (drive) day.addAll(_drive(home, campus, after(day)));
      day.addAll(still(campus, drive ? after(day) : t0, min * 60));
      final lie = wrong(day.last.time.add(min * 5), length);
      return (all: [...day, ...lie, ...still(campus, after(lie), min * 60)], lie: lie);
    }

    test('believed at first, then the phone jumps back: it never left', () {
      final day = silenceThenAirport(min * 30);
      final seg = Segmenter();
      final events = run(seg, day.all);
      final undone = events.whereType<NeverLeft>().single;
      expect((undone.from, undone.to), (day.lie.first.time, day.lie.last.time));
      expect(undone.stay, same(stays(events)[1]), reason: 'campus');
      expect(undone.stay!.leave, isNull);
      expect(seg.currentStay, same(undone.stay));
      expect(seg.unsureSince, isNull);
      // Home, campus and the airport. Nothing new after the jump back.
      expect(stays(events), hasLength(3));
      expect(trips(events).where((t) => t.end.isAfter(undone.to)), isEmpty);
    });

    test('never seen driving, so either place may be the wrong one: nothing is undone', () {
      final seg = Segmenter();
      final events = run(seg, silenceThenAirport(min * 30, drive: false).all);
      expect(events.whereType<NeverLeft>(), isEmpty);
      expect(seg.unsureSince, isNotNull);
    });

    test('a real trip that wasn’t seen is not undone by a wrong point later', () {
      final day = silenceThenAirport(min * 30).all.where((f) => f.time.isBefore(t0.add(min * 90)));
      final seg = Segmenter();
      final events = run(seg, day.toList());
      final seen = run(seg, [
        ...drive(airport, pharmacy, after(day.toList())),
        ...wrong(t0.add(min * 180), Duration.zero, at: campus),
      ]);
      expect([...events, ...seen].whereType<NeverLeft>(), isEmpty);
    });

    test('a wrong point close by doesn’t make the real place doubtful', () {
      final seg = Segmenter();
      final near = (campus.$1 + 0.006, campus.$2); // 670 m
      final day = still(campus, t0, min * 30);
      day.addAll(wrong(day.last.time.add(min ~/ 2), Duration.zero, at: near));
      day.addAll(still(campus, after(day), min * 30));
      run(seg, day);
      expect(seg.unsureSince, isNull);
      expect(seg.isStill, isTrue);
    });

    test('silence that begins at a traffic light is not a stop either', () {
      final seg = Segmenter();
      final day = [...still(campus, t0, min * 30)];
      day.addAll(drive(campus, home, after(day)).take(60));
      final light = (day.last.lat, day.last.lng);
      day.addAll(still(light, after(day), const Duration(seconds: 40), every: 10));
      run(seg, day);
      final events = [for (var i = 1; i <= 8; i++) ...seg.tick(day.last.time.add(min * i))];
      expect(events, isEmpty);
    });

    test('parked, then two minutes of nothing: too short to be at the airport', () {
      final seg = Segmenter();
      final day = still(campus, t0, min * 30);
      final lie = wrong(day.last.time.add(min * 2), min * 10); // 150 km/h
      expect(run(seg, [...day, ...lie]).whereType<StayEnded>(), isEmpty);
      expect(seg.unsureSince, lie.first.time);
    });

    test('a stray point in the middle of it doesn’t make it real', () {
      const stray = (33.8209, 35.4560); // 3 km from the airport
      final real = still(campus, t0, min * 240);
      final lie = wrong(t0.add(min * 60), min * 60);
      lie.addAll(wrong(after(lie), Duration.zero, at: stray));
      lie.addAll(wrong(after(lie), min * 60));
      final events = run(Segmenter(), replaced(real, lie));
      expect(stays(events), hasLength(1));
      expect(trips(events), isEmpty);
    });

    test('it says since when it is unsure, and that it is over', () {
      final seg = Segmenter();
      run(seg, still(campus, t0, min * 20));
      expect(seg.unsureSince, isNull);
      final lie = wrong(t0.add(min * 21), min * 10);
      run(seg, lie);
      expect(seg.unsureSince, lie.first.time);
      expect(distanceM(seg.lastSeen!.lat, seg.lastSeen!.lng, campus.$1, campus.$2), lessThan(40));
      run(seg, still(campus, after(lie), min));
      expect(seg.unsureSince, isNull);
    });

    test('no stop on the road from silence while it is unsure', () {
      final seg = Segmenter();
      final day = [...still(campus, t0, min * 30)];
      day.addAll(drive(campus, home, after(day)).take(60));
      run(seg, day);
      final events = <SegmentEvent>[];
      for (final f in wrong(after(day), min * 14)) {
        events
          ..addAll(seg.add(f))
          ..addAll(seg.tick(f.time));
      }
      expect(events, isEmpty);
    });

    test('locations made up by an app are never believed, even on the move', () {
      final seg = Segmenter();
      run(seg, still(campus, t0, min * 20));
      final trip = drive(campus, home, t0.add(min * 21));
      final events = run(seg, [
        for (final f in trip)
          Fix(time: f.time, lat: f.lat, lng: f.lng, accuracy: 5, speed: 18, mocked: true),
      ]);
      expect(events, isEmpty);
      expect(seg.unsureSince, trip.first.time);
      run(seg, still(campus, after(trip), min));
      expect(seg.unsureSince, isNull);
    });

    test('which locations turned out wrong, or right', () {
      final day = commute();
      // Started with an old location: that one was wrong.
      final old = wrong(t0.subtract(const Duration(seconds: 5)), Duration.zero).single;
      final started = run(Segmenter(), [old, ...day.all.take(5)]).whereType<TrustChanged>().single;
      expect((started.from, started.to, started.believed), (old.time, old.time, false));

      // Started during it: once the car moves, everything since was right.
      final lie = wrong(t0, min * 10);
      final seen = replaced(day.all, lie);
      final later = run(Segmenter(), seen).whereType<TrustChanged>().single;
      expect(later.believed, isTrue);
      expect(later.from, seen[lie.length].time);
      expect(later.to.isAfter(day.leave), isTrue);
    });

    test('started again by Android: it remembers where the phone was', () {
      final before = still(campus, t0, min * 20);
      final lie = wrong(after(before), min * 10);
      final forgot = Segmenter();
      run(forgot, lie);
      expect(forgot.isStill, isTrue, reason: 'nothing to compare with');
      final seg = Segmenter(lastSeen: before.last);
      expect(run(seg, lie), isEmpty);
      expect(seg.unsureSince, lie.first.time);
      expect(stays(run(seg, still(campus, after(lie), min * 10))), hasLength(1));
    });
  });

  group('the time of a location', () {
    final now = DateTime(2026, 12, 18, 15);
    Fix at(DateTime t) => Fix(time: t, lat: 33.8, lng: 35.5, accuracy: 10);
    const min = Duration(minutes: 1);

    test('the first one after starting may be an old one: left out', () {
      expect(settleTime(at(now.subtract(min * 60)), now: now, first: true), isNull);
      expect(settleTime(at(now.subtract(min)), now: now, first: true)!.time, now.subtract(min));
      // A phone whose clock is wrong still records.
      expect(settleTime(at(now.subtract(min * 60)), now: now, first: false), isNotNull);
    });

    test('one from tomorrow doesn’t stop the ones from today', () {
      final f = settleTime(at(now.add(min * 60 * 24)), now: now, first: false)!;
      expect(f.time, now);
      expect((f.lat, f.lng, f.accuracy), (33.8, 35.5, 10));
    });
  });
}
