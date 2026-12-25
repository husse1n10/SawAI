// SIMULATED drivers for objective O2: does learning a kind of stop, not only
// one place, help? The design, and what was expected before the first run, is
// in docs/kind-needs.md.
//
//   flutter test tool/kind_needs_test.dart
//
// Takes about two minutes. Prints the table of docs/kind-needs.md and writes
// evaluation/kind-needs/results.json.

import 'dart:convert';
import 'dart:io';
import 'dart:isolate';
import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:sawai/drive/route_time.dart';
import 'package:sawai/learn/places.dart';
import 'package:sawai/learn/routines.dart';
import 'package:sawai/learn/shop_habits.dart';
import 'package:sawai/stops/corridor.dart';
import 'package:sawai/stops/poi.dart';
import 'package:sawai/stops/rank.dart';
import 'package:sawai/suggest/record.dart';
import 'package:sawai/suggest/replay.dart';
import 'package:sawai/trips/geo.dart';
import 'package:sawai/trips/store.dart';

const weeks = 10, driversPerType = 25;

/// The first run used drivers 1 to 25 of each type, and led to a change in how
/// a stop is matched to a shop. The results come from 25 new ones.
const firstDriver = 51;

/// A Monday; ten weeks from here stay clear of the clock change.
const year = 2027, month = 1, monday = 4;

enum Type { different, favourite, oneShop, unmapped, errands, visits, meals }

/// The kinds of shop there were when this was run. Places to eat came later:
/// with them, every driver here would be another one, and docs/kind-needs.md would
/// no longer describe this run.
final simulatedKinds = [
  for (final c in Category.values)
    if (c != Category.food) c,
];

Map<Category, List<Poi>> readLists() => {
  for (final c in simulatedKinds)
    c: [
      for (final p
          in (jsonDecode(File('server/data/pois/${c.name}.json').readAsStringSync())
                  as Map<String, Object?>)['pois']!
              as List<Object?>)
        Poi.fromJson(c, p! as Map<String, Object?>),
    ],
};

/// Until now, the first run's rule for which shop a stop is at, and SawAI.
const versions = ['places', 'nearest', 'kinds'];

/// One driver's ten weeks.
class Driver {
  /// [only]: the kind of shop, for the drivers of tool/food_needs_test.dart.
  Driver(this.type, int n, Map<Category, List<Poi>> lists, {Category? only})
    : _r = math.Random(type.index * 1000 + n) {
    final all = [for (final l in lists.values) ...l];
    final fuel = lists[Category.fuel]!;
    late List<LatLng> path;
    late List<Poi> kindOnRoad, onRoad;
    do {
      kind = only ?? simulatedKinds[_r.nextInt(simulatedKinds.length)];
      final a = fuel[_r.nextInt(fuel.length)], b = fuel[_r.nextInt(fuel.length)];
      path = [LatLng(a.lat, a.lng), LatLng(b.lat, b.lng)];
      metres = distanceM(a.lat, a.lng, b.lat, b.lng);
      if (metres < 4000 || metres > 20000) {
        kindOnRoad = const [];
        continue;
      }
      onRoad = [for (final w in onTheWay(path, all)) w.poi];
      kindOnRoad = [
        for (final p in onRoad)
          if (p.category == kind) p,
      ];
    } while (kindOnRoad.length < 4);

    // What SawAI's map has.
    map = type == Type.unmapped
        ? [
            for (final p in all)
              if (_r.nextDouble() >= 0.4) p,
          ]
        : all;
    final favourite = kindOnRoad[_r.nextInt(kindOnRoad.length)];
    final friends = [for (var i = 0; i < 5; i++) _near(onRoad[_r.nextInt(onRoad.length)], 300)];

    LatLng parkAt(List<Poi> shops) => _phone(_near(shops[_r.nextInt(shops.length)], 60));
    final (chance, where, stay) = switch (type) {
      Type.different || Type.unmapped => (0.8, () => parkAt(kindOnRoad), (4, 8)),
      Type.favourite => (
        0.8,
        () => parkAt(_r.nextDouble() < 0.7 ? [favourite] : kindOnRoad),
        (4, 8),
      ),
      Type.oneShop => (0.8, () => parkAt([favourite]), (4, 8)),
      Type.errands => (0.4, () => parkAt(onRoad), (4, 8)),
      Type.visits => (0.4, () => _phone(friends[_r.nextInt(friends.length)]), (10, 31)),
      Type.meals => (0.8, () => parkAt(kindOnRoad), (15, 56)),
    };

    final drive = metres * 1.4 / (30 / 3.6) / 60; // 30 km/h, and roads bend.
    final leave = 7 * 60 + 15 + _r.nextInt(76), noise = 8 + _r.nextInt(8);
    final back = 15 * 60 + 30 + _r.nextInt(121);
    int jitter() => _r.nextInt(2 * noise + 1) - noise;
    final home = _placeAt(path.first), work = _placeAt(path.last);
    _place = home;
    for (var d = 0; d < weeks * 7; d++) {
      if (d % 7 > 4) continue;
      final out = DateTime(year, month, monday + d, 0, leave + jitter());
      final stop = _r.nextDouble() < chance ? where() : null;
      final at = stop == null ? null : _placeAt(stop);
      if (at == null || at == home || at == work) {
        _go(work, out, _drive(drive));
      } else {
        stops++;
        final part = distanceM(path.first.lat, path.first.lng, stop!.lat, stop.lng) / metres;
        _go(at, out, _drive(drive * part.clamp(0.05, 0.95) + 1));
        final dwell = Duration(minutes: stay.$1 + _r.nextInt(stay.$2));
        _go(work, _arrived.add(dwell), _drive(drive * (1 - part).clamp(0.05, 0.95) + 1));
      }
      _go(home, DateTime(year, month, monday + d, 0, back + jitter()), _drive(drive));
    }
    visits.add(Visit(placeId: _place, arrive: _arrived, byCar: true));
  }

  final Type type;
  final math.Random _r;
  late Category kind;
  late double metres;
  late final List<Poi> map;
  final places = <Place>[];
  final visits = <Visit>[];
  final trips = <TripRecord>[];
  int stops = 0;

  late int _place;
  var _arrived = DateTime(year, month, monday - 1, 18);
  var _byCar = false;

  double _normal() =>
      math.sqrt(-2 * math.log(1 - _r.nextDouble())) * math.cos(2 * math.pi * _r.nextDouble());

  LatLng _move(double lat, double lng, double north, double east) =>
      LatLng(lat + north / 111320, lng + east / (111320 * math.cos(lat * math.pi / 180)));

  /// Somewhere up to [within] metres from [p].
  LatLng _near(Poi p, double within) {
    final a = 2 * math.pi * _r.nextDouble(), m = within * _r.nextDouble();
    return _move(p.lat, p.lng, m * math.cos(a), m * math.sin(a));
  }

  /// Where the phone says [p] is.
  LatLng _phone(LatLng p) => _move(p.lat, p.lng, _normal() * 15, _normal() * 15);

  /// As the store does it.
  int _placeAt(LatLng p) {
    final known = nearestPlace(places, p.lat, p.lng);
    if (known != null) {
      absorbVisit(known, p.lat, p.lng);
      return known.id;
    }
    places.add(Place(id: places.length + 1, lat: p.lat, lng: p.lng));
    return places.length;
  }

  /// ±8% around [minutes].
  Duration _drive(double minutes) =>
      Duration(seconds: (minutes * 60 * (0.92 + 0.16 * _r.nextDouble())).round());

  void _go(int to, DateTime at, Duration length) {
    visits.add(Visit(placeId: _place, arrive: _arrived, leave: at, byCar: _byCar));
    trips.add(TripRecord(fromPlace: _place, toPlace: to, start: at, end: at.add(length)));
    _place = to;
    _arrived = at.add(length);
    _byCar = true;
  }

  /// [also]: more shops on SawAI's map.
  Map<String, int> replayed(String version, {List<Poi> also = const []}) {
    final map = [...this.map, ...also];
    final near = switch (version) {
      'nearest' => {
        for (final p in places)
          if (shopAt(p, map) case final s?) p.id: [s.category],
      },
      'kinds' => kindsNear(places, map),
      _ => const <int, List<Category>>{},
    };
    final r = replay(
      LearnData(
        places: places,
        visits: visits,
        trips: trips,
        daysRecorded: weeks * 7,
        nearShops: near,
      ),
      const [],
      // The same answer on the same day, whichever version suggested it.
      respond: (c, {required held}) => (
        response: !c.stopped && !held && math.Random(c.madeAt.day * 100 + c.madeAt.month).nextBool()
            ? SuggestionResponse.straight
            : null,
        useful: null,
      ),
    );
    return {
      'notified': r.cases.length,
      'wanted': r.stopped,
      'kept': r.kept,
      'cards': r.held.length,
      'cardsWanted': r.held.where((c) => c.stopped).length,
      'aboutAKind': r.cases.where((c) => kindOfShop(c.suggestion.stop) != null).length,
      'wrongKind': switch (type) {
        // They go to every kind.
        Type.errands => 0,
        Type.visits => r.cases.where((c) => kindOfShop(c.suggestion.stop) != null).length,
        _ => r.cases.where((c) {
          final k = kindOfShop(c.suggestion.stop);
          return k != null && k != kind;
        }).length,
      },
    };
  }
}

/// Every [of]th of [jobs], from [first].
List<Map<String, Object?>> runDrivers(List<(Type, int)> jobs, int first, int of) {
  final lists = readLists();
  return [
    for (var i = first; i < jobs.length; i += of)
      () {
        final (t, n) = jobs[i];
        final d = Driver(t, n, lists);
        return {
          'type': t.name,
          'driver': n,
          'shop': d.kind.name,
          'stops': d.stops,
          for (final v in versions) v: d.replayed(v),
        };
      }(),
  ];
}

void main() {
  test('kinds of stop on simulated drivers', () async {
    final cores = math.max(1, math.min(6, Platform.numberOfProcessors - 2));
    final jobs = [
      for (final t in Type.values)
        if (t != Type.meals)
          for (var n = firstDriver; n < firstDriver + driversPerType; n++) (t, n),
    ];
    final parts = await Future.wait([
      for (var c = 0; c < cores; c++) Isolate.run(() => runDrivers(jobs, c, cores)),
    ]);
    final rows = [for (var i = 0; i < jobs.length; i++) parts[i % cores][i ~/ cores]];

    // ignore: avoid_print
    void say(String s) => print(s);
    say('| Driver | Version | Coverage | Relevance | Unwanted | Kept promise | Wrong kind |');
    say('|---|---|--:|--:|--:|--:|--:|');
    for (final t in Type.values.where((t) => t != Type.meals)) {
      final mine = [
        for (final r in rows)
          if (r['type'] == t.name) r,
      ];
      for (final v in versions) {
        int sum(String key) => mine.fold(0, (a, r) => a + (r[v]! as Map<String, int>)[key]!);
        final stops = mine.fold(0, (a, r) => a + (r['stops']! as int));
        String pct(int a, int b) => b == 0 ? '–' : '${(100 * a / b).round()}%';
        final wrong = mine.where((r) => (r[v]! as Map<String, int>)['wrongKind']! > 0).length;
        final notified = sum('notified'), wanted = sum('wanted');
        say(
          '| ${t.name} | $v | ${pct(wanted, stops)} | ${pct(wanted, notified)} | '
          '${((notified - wanted) / mine.length).toStringAsFixed(1)} | ${pct(sum('kept'), wanted)} | '
          '${v == 'places' ? '–' : '$wrong of ${mine.length}'} |',
        );
      }
    }
    File('evaluation/kind-needs/results.json')
      ..createSync(recursive: true)
      ..writeAsStringSync(
        '${const JsonEncoder.withIndent(' ').convert({'simulated': true, 'weeks': weeks, 'firstDriver': firstDriver, 'drivers': rows})}\n',
      );
    for (final r in rows) {
      for (final v in versions) {
        expect((r[v]! as Map<String, int>)['wanted'], lessThanOrEqualTo(r['stops']! as int));
      }
    }
  }, timeout: const Timeout(Duration(minutes: 5)));
}
