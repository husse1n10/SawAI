// The lists the server sends, read with the app's own parsers.

import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:sawai/stops/offers.dart';
import 'package:sawai/stops/poi.dart';

bool inLebanon(double lat, double lng) => lat > 33.0 && lat < 34.75 && lng > 35.05 && lng < 36.7;

void main() {
  test('every shop list parses, and every shop is in Lebanon', () {
    for (final c in Category.values) {
      final file = File('server/data/pois/${c.name}.json');
      expect(file.existsSync(), isTrue, reason: 'run `npm run pois` in server/');
      final j = jsonDecode(file.readAsStringSync()) as Map<String, Object?>;
      expect(j['license'], contains('OpenStreetMap'));
      final pois = [
        for (final p in j['pois']! as List<Object?>) Poi.fromJson(c, p! as Map<String, Object?>),
      ];
      expect(pois, isNotEmpty, reason: c.name);
      expect(pois.where((p) => !inLebanon(p.lat, p.lng)), isEmpty, reason: c.name);
    }
  });

  test('the offer list parses, and is marked as samples', () {
    final j =
        jsonDecode(File('server/data/offers.json').readAsStringSync()) as Map<String, Object?>;
    final offers = [
      for (final o in j['offers']! as List<Object?>) Offer.fromJson(o! as Map<String, Object?>),
    ];
    expect(offers, hasLength(5));
    expect(offers.every((o) => o.sample), isTrue);
    expect(offers.every((o) => inLebanon(o.lat, o.lng)), isTrue);
  });
}
