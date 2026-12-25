// SIMULATED drivers for objective O3: does the ranking put the shop they
// would choose first? The design, and what was expected before the first run,
// is in docs/ranking.md.
//
//   flutter test tool/ranking_test.dart
//
// Takes a few seconds. Prints the tables of docs/ranking.md and writes
// evaluation/ranking/results.json.

import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:sawai/drive/route_time.dart';
import 'package:sawai/l10n/bi.dart';
import 'package:sawai/learn/places.dart';
import 'package:sawai/stops/corridor.dart';
import 'package:sawai/stops/offers.dart';
import 'package:sawai/stops/poi.dart';
import 'package:sawai/stops/prefs.dart';
import 'package:sawai/stops/rank.dart';
import 'package:sawai/trips/geo.dart';

const drivers = 400, firstDriver = 1;

/// How many earlier stops SawAI has seen.
const seen = [0, 1, 3, 10];
final now = DateTime(2027, 2, 1, 16);

/// The kinds of shop there were when this was run. Places to eat came later:
/// with them, every driver here would be another one, and docs/ranking.md would
/// no longer describe this run.
final simulatedKinds = [
  for (final c in Category.values)
    if (c != Category.food) c,
];

final lists = {
  for (final c in simulatedKinds)
    c: [
      for (final p
          in (jsonDecode(File('server/data/pois/${c.name}.json').readAsStringSync())
                  as Map<String, Object?>)['pois']!
              as List<Object?>)
        Poi.fromJson(c, p! as Map<String, Object?>),
    ],
};

class Driver {
  Driver(int seed) : _r = math.Random(seed) {
    final fuel = lists[Category.fuel]!;
    do {
      kind = simulatedKinds[_r.nextInt(simulatedKinds.length)];
      final a = fuel[_r.nextInt(fuel.length)], b = fuel[_r.nextInt(fuel.length)];
      path = [LatLng(a.lat, a.lng), LatLng(b.lat, b.lng)];
      final m = distanceM(a.lat, a.lng, b.lat, b.lng);
      onRoad = m < 4000 || m > 20000 ? const [] : onTheWay(path, lists[kind]!);
    } while (onRoad.length < 4);

    student = _r.nextBool();
    final worth = _r.nextDouble() * 6;
    for (final w in onRoad) {
      final detour = (w.added - usualStop(kind)).inSeconds / 60;
      final own = detour * (1 + _r.nextDouble()) - _normal() * 2;
      var gain = 0.0;
      if (_r.nextDouble() < 0.1) {
        final forStudents = _r.nextBool(), verified = _r.nextDouble() < 0.7;
        final real = verified || _r.nextBool();
        offers.add(
          Offer(
            id: '${w.poi.id}',
            business: Bi.same(w.poi.name ?? 'x'),
            headline: const Bi.same('offer'),
            lat: w.poi.lat,
            lng: w.poi.lng,
            category: kind,
            eligibility: forStudents ? Eligibility.students : Eligibility.everyone,
            verified: verified,
          ),
        );
        if (real && (student || !forStudents)) gain = worth;
      }
      _withoutOffers[w.poi] = own;
      cost[w.poi] = own - gain;
    }
    best = _least(cost);
    for (var i = 0; i < seen.last; i++) {
      final shop = _least({for (final e in _withoutOffers.entries) e.key: e.value + _normal()});
      // Where they park, about 20 m from the shop as the phone sees it.
      final place = places.putIfAbsent(
        shop,
        () => Place(
          id: places.length + 1,
          lat: shop.lat + _normal() * 0.0002,
          lng: shop.lng + _normal() * 0.0002,
        ),
      );
      final t = now.subtract(Duration(days: 7 * (i + 1)));
      visits.add(Visit(placeId: place.id, arrive: t, leave: t.add(usualStop(kind)), byCar: true));
    }
  }

  final math.Random _r;
  late Category kind;
  late List<LatLng> path;
  late List<OnTheWay> onRoad;
  late final bool student;
  final offers = <Offer>[];

  /// What each shop costs this driver, in minutes. The lowest is [best].
  final cost = <Poi, double>{};
  final _withoutOffers = <Poi, double>{};
  late final Poi best;
  final places = <Poi, Place>{};

  /// Weekly stops, the latest first.
  final visits = <Visit>[];

  double _normal() =>
      math.sqrt(-2 * math.log(1 - _r.nextDouble())) * math.cos(2 * math.pi * _r.nextDouble());

  List<Poi> sawai(int stops, {RankWeights weights = const RankWeights()}) => [
    for (final c in rankStops(
      kind,
      path: path,
      pois: lists[kind]!,
      offers: offers,
      places: places.values.toList(),
      kinds: const {},
      visits: visits.take(stops).toList(),
      now: now,
      prefs: StopPrefs(student: student),
      weights: weights,
    ))
      c.poi,
  ];
}

Poi _least(Map<Poi, double> cost) => cost.entries.reduce((a, b) => b.value < a.value ? b : a).key;

typedef Row = ({double first, double three, double lost});

Row score(List<Driver> all, List<Poi> Function(Driver) order) {
  var first = 0, three = 0;
  var lost = 0.0;
  for (final d in all) {
    final o = order(d);
    if (o.first == d.best) first++;
    if (o.take(3).contains(d.best)) three++;
    lost += d.cost[o.first]! - d.cost[d.best]!;
  }
  return (first: first / all.length, three: three / all.length, lost: lost / all.length);
}

void main() {
  test('ranking on simulated drivers', () {
    final all = [for (var i = 0; i < drivers; i++) Driver(firstDriver + i)];
    final shops = [for (final d in all) d.onRoad.length]..sort();
    // ignore: avoid_print
    void say(String s) => print(s);
    say(
      '$drivers drivers, ${shops.first} to ${shops.last} shops each, half have ${shops[drivers ~/ 2]} or more',
    );
    say(
      'by chance: ${(100 * [for (final n in shops) 1 / n].reduce((a, b) => a + b) / drivers).round()}% first',
    );

    List<Poi> closest(Driver d) => [
      for (final w in [...d.onRoad]..sort((a, b) => a.offM.compareTo(b.offM))) w.poi,
    ];
    final rows = <String, Map<int, Row>>{
      'Road order': {
        0: score(all, (d) => [for (final w in d.onRoad) w.poi]),
      },
      'Closest to the road': {0: score(all, closest)},
      for (final (name, w) in const [
        ('SawAI', RankWeights()),
        ('without the habit', RankWeights(habit: 0)),
        ('without offers', RankWeights(offer: 0)),
        ('weights halved', RankWeights(habit: 2.5, offer: 1.5)),
        ('weights doubled', RankWeights(habit: 10, offer: 6)),
      ])
        name: {for (final n in seen) n: score(all, (d) => d.sawai(n, weights: w))},
    };
    String pct(double x) => '${(100 * x).round()}%';
    say(
      '| Version | Earlier stops | Best shop first | Best shop in the three shown | Minutes lost |',
    );
    say('|---|---|---|---|---|');
    rows.forEach((name, byStops) {
      byStops.forEach((n, r) {
        final stops = byStops.length == 1 ? 'any' : '$n';
        say(
          '| $name | $stops | ${pct(r.first)} | ${pct(r.three)} | ${r.lost.toStringAsFixed(1)} |',
        );
      });
    });
    File('evaluation/ranking/results.json')
      ..createSync(recursive: true)
      ..writeAsStringSync(
        '${const JsonEncoder.withIndent(' ').convert({
          'simulated': true,
          'drivers': drivers,
          'firstDriver': firstDriver,
          'rows': [
            for (final MapEntry(key: name, value: byStops) in rows.entries)
              for (final MapEntry(key: n, value: r) in byStops.entries) {'version': name, 'earlierStops': byStops.length == 1 ? null : n, 'first': double.parse(r.first.toStringAsFixed(4)), 'inThree': double.parse(r.three.toStringAsFixed(4)), 'minutesLost': double.parse(r.lost.toStringAsFixed(3))},
          ],
        })}\n',
      );
  });
}
