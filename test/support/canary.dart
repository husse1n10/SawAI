// Made-up personal records that are easy to find again: "canaries". The
// privacy checks put them in the app and search everything that comes out.

import 'package:sawai/trips/geo.dart';
import 'package:sawai/trips/segmenter.dart';
import 'package:sawai/trips/store.dart';

import 'sim.dart';

/// Two places nobody else has, by name and by position.
const canaryPlace = 'Zephyrine Clinic', canaryAt = (33.812345, 35.543215);
const canaryPlaceAr = 'دكّان زفيرون', canaryArAt = (33.876543, 35.765432);

/// What must never come out. The numbers are the positions at four decimals
/// and more, about 10 m; three, about 100 m, is what drive-time requests carry.
const canaries = [
  canaryPlace,
  'Zephyrine',
  canaryPlaceAr,
  'زفيرون',
  '33.8123',
  '35.5432',
  '33.8765',
  '35.7654',
];

List<String> canariesIn(String text) => [
  for (final c in canaries)
    if (text.toLowerCase().contains(c.toLowerCase())) c,
];

/// Several ways of putting one of them in a question.
const canaryQuestions = [
  'Can I stop at Zephyrine Clinic and still be home by 6?',
  'how long to zephyrine clinic',
  'هل أستطيع التوقف في دكّان زفيرون؟',
  'كم من الوقت لدكّان زفيرون',
  // As people really type them: without the marks, and only the one word.
  'كم من الوقت لدكان زفيرون',
  'How long to Zephyrine?',
  'Zephyrine’s place on the way home?',
  'Fuel near 33.812345, 35.543215?',
];

/// Three days of driving from home to both places and back, up to an hour
/// before [now].
Future<void> addCanaries(TripStore store, DateTime now) async {
  final seg = Segmenter();
  Future<void> play(List<Fix> fixes) async {
    for (final f in fixes) {
      await store.record(seg, f);
    }
  }

  final today = DateTime(now.year, now.month, now.day);
  var since = today.subtract(const Duration(days: 3));
  for (var ago = 3; ago >= 1; ago--) {
    final day = today.subtract(Duration(days: ago));
    var here = home;
    for (final (at, hour) in [(canaryAt, 9), (canaryArAt, 14), (home, 17)]) {
      final leave = day.add(Duration(hours: hour));
      await play(stillUntil(here, since, leave, every: 600));
      final way = drive(here, at, leave);
      await play(way);
      (here, since) = (at, after(way));
    }
  }
  await play(stillUntil(home, since, now.subtract(const Duration(hours: 1)), every: 900));
  // The exact positions as well, not only ones a few metres off.
  for (final (i, at) in [canaryAt, canaryArAt].indexed) {
    await store.addFix(
      Fix(
        time: now.subtract(Duration(minutes: 50 - i)),
        lat: at.$1,
        lng: at.$2,
        accuracy: 9,
      ),
      suspect: true,
    );
  }
  for (final p in (await store.learnData()).places) {
    for (final (at, name) in [(canaryAt, canaryPlace), (canaryArAt, canaryPlaceAr)]) {
      if (distanceM(p.lat, p.lng, at.$1, at.$2) < 200) await store.renamePlace(p.id, name);
    }
  }
}
