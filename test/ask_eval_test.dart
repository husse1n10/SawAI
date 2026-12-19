// RQ5: the phone's parser on the frozen question set (evaluation/ask).
// No score is asserted: the set must not become something to tune against.
// With --dart-define=WRITE_EVAL=true it writes the results, and the redacted
// questions for scoring the language model (server/scripts/eval-parse.mjs).

import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:sawai/ask/local_parser.dart';
import 'package:sawai/ask/question.dart';
import 'package:sawai/ask/redact.dart';
import 'package:sawai/learn/learned.dart';
import 'package:sawai/learn/places.dart';
import 'package:sawai/stops/poi.dart';

const write = bool.fromEnvironment('WRITE_EVAL');
const dir = 'evaluation/ask';

/// The labels' place names, as the phone's place ids.
const ids = {'home': 1, 'campus': 2, 'pharmacy': 3, 'teta': 4, 'gym': 5};

Learned driver(Map<String, Object?> names) => Learned(
  places: [
    Place(id: 1, lat: 33.8463, lng: 35.9020, visits: 30),
    Place(id: 2, lat: 33.8347, lng: 35.5381, visits: 25),
    for (final key in ['pharmacy', 'teta', 'gym'])
      Place(id: ids[key]!, lat: 33.8, lng: 35.7, visits: 5, name: names[key]! as String),
  ],
  kinds: const {1: PlaceKind.home, 2: PlaceKind.campus},
  routines: const [],
  daysRecorded: 35,
);

int minutes(String hhmm) {
  final [h, m] = hhmm.split(':').map(int.parse).toList();
  return h * 60 + m;
}

/// Each labelled slot, and whether [q] got it.
Map<String, bool> slots(Map<String, Object?> gold, Question q) => {
  for (final MapEntry(:key, :value) in gold.entries)
    if (key != 'ask')
      key: switch (key) {
        'place' => q.place == ids[value],
        'to' => q.to == ids[value],
        'by' => q.by == minutes(value! as String),
        'category' => q.category?.name == value,
        'weekday' => q.weekday == value,
        _ => throw StateError('unknown slot $key'),
      },
};

void main() {
  final set = jsonDecode(File('$dir/test.json').readAsStringSync()) as Map<String, Object?>;
  final items = (set['items']! as List<Object?>).cast<Map<String, Object?>>();
  final now = DateTime.parse(set['now']! as String);
  final names = set['names']! as Map<String, Object?>;

  test('the set is well formed', () {
    expect(items, hasLength(120));
    expect({for (final i in items) i['id']}, hasLength(120));
    for (final i in items) {
      final gold = i['gold']! as Map<String, Object?>;
      expect(Ask.values.asNameMap(), contains(gold['ask']), reason: '${i['id']}');
      expect(['en', 'ar', 'leb', 'arabizi'], contains(i['lang']));
      for (final k in ['place', 'to']) {
        if (gold[k] case final String v) expect(ids, contains(v), reason: '${i['id']}');
      }
      if (gold['category'] case final String c) {
        expect(Category.values.asNameMap(), contains(c));
      }
    }
  });

  test('the phone\'s parser on the test set', () {
    final rows = <Map<String, Object?>>[];
    final redacted = <Map<String, Object?>>[];
    for (final i in items) {
      final lang = i['lang']! as String;
      final learned = driver(
        names[lang == 'en' || lang == 'arabizi' ? 'en' : 'ar']! as Map<String, Object?>,
      );
      final gold = i['gold']! as Map<String, Object?>;
      final r = redact(i['q']! as String, learned, now);
      final q = resolve(parseLocally(r, now: now), r, learned);
      final s = slots(gold, q);
      final typeOk = q.ask.name == gold['ask'];
      rows.add({
        'id': i['id'],
        'lang': lang,
        'gold': gold['ask'],
        'got': q.ask.name,
        'type': typeOk,
        'full': typeOk && s.values.every((v) => v),
        'slots': s,
      });
      // The label in the tokens the server sees; null where redaction
      // missed the place or time, so no parser can get it.
      String? token(Map<String, int> map, int? value) =>
          map.entries.where((e) => e.value == value).firstOrNull?.key;
      redacted.add({
        'id': i['id'],
        'lang': lang,
        'q': r.text,
        'gold': {
          for (final MapEntry(:key, :value) in gold.entries)
            key: switch (key) {
              'place' || 'to' when value == 'home' || value == 'campus' => value,
              'place' || 'to' => token(r.places, ids[value]),
              'by' => token(r.times, minutes(value! as String)),
              _ => value,
            },
        },
      });
    }

    String pct(Iterable<Map<String, Object?>> rs, String key) {
      final l = rs.toList();
      final n = l.where((r) => r[key] == true).length;
      return '$n/${l.length} (${(100 * n / l.length).round()}%)';
    }

    final out = StringBuffer('\nPhone parser on the test set\nlang      type             full\n');
    for (final lang in ['en', 'ar', 'leb', 'arabizi', 'all']) {
      final rs = rows.where((r) => lang == 'all' || r['lang'] == lang);
      out.writeln('${lang.padRight(9)} ${pct(rs, 'type').padRight(16)} ${pct(rs, 'full')}');
    }
    final wrong = rows.where((r) => r['type'] != true).toList();
    final toHelp = wrong.where((r) => r['got'] == 'help').length;
    out.writeln(
      'Of ${wrong.length} wrong, $toHelp fell back to help (says what it can answer); '
      '${wrong.length - toHelp} gave a different question\'s answer.',
    );
    out.writeln('Wrong type:');
    for (final r in rows.where((r) => r['type'] != true)) {
      out.writeln('  ${r['id']}: ${r['gold']} → ${r['got']}');
    }
    // ignore: avoid_print
    print(out);

    if (write) {
      const enc = JsonEncoder.withIndent('  ');
      File(
        '$dir/results-offline.json',
      ).writeAsStringSync('${enc.convert({'parser': 'phone', 'now': set['now'], 'rows': rows})}\n');
      File('$dir/redacted.json')
          .writeAsStringSync('${enc.convert({'now': set['now'], 'items': redacted})}\n');
    }
  });
}
