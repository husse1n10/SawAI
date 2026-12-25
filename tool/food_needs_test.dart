// SIMULATED drivers for objective O2: do 1,947 places to eat on the map confuse
// what SawAI learns about other stops, and does it learn meals? The design, and
// what was expected before the first run, is in docs/kind-needs.md.
//
//   flutter test tool/food_needs_test.dart
//
// Takes about a minute. Prints the table and writes
// evaluation/kind-needs/food.json.

import 'dart:convert';
import 'dart:io';
import 'dart:isolate';
import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:sawai/stops/poi.dart';

import 'kind_needs_test.dart' show Driver, Type, driversPerType, firstDriver, readLists;

/// The first run, on drivers 51 to 75, led to a change in the promised time of a
/// stop that isn't always as long. These drivers are new to it.
const firstNewDriver = 76;

/// Without the restaurants on SawAI's map, and with them.
const versions = ['without', 'with'];

List<Map<String, Object?>> runDrivers(List<(Type, int)> jobs, int first, int of) {
  final lists = readLists();
  final food = [
    for (final p
        in (jsonDecode(File('server/data/pois/food.json').readAsStringSync())
                as Map<String, Object?>)['pois']!
            as List<Object?>)
      Poi.fromJson(Category.food, p! as Map<String, Object?>),
  ];
  return [
    for (var i = first; i < jobs.length; i += of)
      () {
        final (t, n) = jobs[i];
        final d = t == Type.meals
            ? Driver(t, n, {...lists, Category.food: food}, only: Category.food)
            : Driver(t, n, lists);
        // As for the other shops, 4 in 10 aren't on the map of "unmapped".
        final r = math.Random(n);
        final also = [
          for (final p in food)
            if (t != Type.unmapped || r.nextDouble() >= 0.4) p,
        ];
        return {
          'type': t.name,
          'driver': n,
          'shop': d.kind.name,
          'stops': d.stops,
          if (t != Type.meals) 'without': d.replayed('kinds'),
          'with': d.replayed('kinds', also: t == Type.meals ? const [] : also),
        };
      }(),
  ];
}

void main() {
  test('places to eat on simulated drivers', () async {
    final cores = math.max(1, math.min(6, Platform.numberOfProcessors - 2));
    final jobs = [
      for (final t in Type.values)
        for (var n = firstDriver; n < firstDriver + driversPerType; n++) (t, n),
      for (var n = firstNewDriver; n < firstNewDriver + driversPerType; n++) (Type.meals, n),
    ];
    final parts = await Future.wait([
      for (var c = 0; c < cores; c++) Isolate.run(() => runDrivers(jobs, c, cores)),
    ]);
    final rows = [for (var i = 0; i < jobs.length; i++) parts[i % cores][i ~/ cores]];

    // ignore: avoid_print
    void say(String s) => print(s);
    say(
      '| Driver | Restaurants on the map | Coverage | Relevance | Unwanted | Kept promise | '
      'Wrong kind |',
    );
    say('|---|---|--:|--:|--:|--:|--:|');
    for (final (t, isNew) in [for (final t in Type.values) (t, false), (Type.meals, true)]) {
      final mine = [
        for (final r in rows)
          if (r['type'] == t.name && ((r['driver']! as int) >= firstNewDriver) == isNew) r,
      ];
      for (final v in versions) {
        if (mine.first[v] == null) continue;
        int sum(String key) => mine.fold(0, (a, r) => a + (r[v]! as Map<String, int>)[key]!);
        final stops = mine.fold(0, (a, r) => a + (r['stops']! as int));
        String pct(int a, int b) => b == 0 ? '–' : '${(100 * a / b).round()}%';
        final wrong = mine.where((r) => (r[v]! as Map<String, int>)['wrongKind']! > 0).length;
        final notified = sum('notified'), wanted = sum('wanted');
        say(
          '| ${t.name}${isNew ? ', new drivers' : ''} | $v | ${pct(wanted, stops)} | ${pct(wanted, notified)} | '
          '${((notified - wanted) / mine.length).toStringAsFixed(1)} | '
          '${pct(sum('kept'), wanted)} | $wrong of ${mine.length} |',
        );
      }
    }
    File('evaluation/kind-needs/food.json')
      ..createSync(recursive: true)
      ..writeAsStringSync(
        '${const JsonEncoder.withIndent(' ').convert({'simulated': true, 'firstDriver': firstDriver, 'drivers': rows})}\n',
      );
  }, timeout: const Timeout(Duration(minutes: 5)));
}
