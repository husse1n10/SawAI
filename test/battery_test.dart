// Battery use while recording: which stretches count, and as what.

import 'package:flutter_test/flutter_test.dart';
import 'package:sawai/study/battery.dart';
import 'package:sawai/study/records.dart';

DateTime at(int h, [int m = 0]) => DateTime(2026, 12, 1, h, m);

BatterySample s(DateTime t, int percent, {bool plugged = false, bool still = true}) =>
    BatterySample(at: t, percent: percent, plugged: plugged, still: still);

void main() {
  final session = [Session(start: at(8))];

  test('drain is split into parked and moving, by how each stretch began', () {
    final u = batteryUse([
      s(at(8), 90),
      s(at(8, 30), 89),
      s(at(9), 89, still: false), // drives off at 9:00
      s(at(9, 30), 86, still: false),
      s(at(10), 84), // parked at 10:00
      s(at(10, 30), 84),
    ], session)!;
    expect(u.stillHours, closeTo(1.5, 0.001));
    expect(u.stillPercent, 1);
    expect(u.movingHours, closeTo(1, 0.001));
    expect(u.movingPercent, 5);
    expect(u.pluggedHours, 0);
  });

  test('plugged in at either end: not drain', () {
    final u = batteryUse([
      s(at(8), 50, plugged: true),
      s(at(8, 20), 60, plugged: true),
      s(at(8, 40), 59), // unplugged somewhere in between
      s(at(9), 58),
    ], session)!;
    expect(u.pluggedHours, closeTo(40 / 60, 0.001));
    expect(u.stillHours, closeTo(20 / 60, 0.001));
    expect(u.stillPercent, 1);
  });

  test('a rise means it was charged in between, so the stretch is left out', () {
    final u = batteryUse([s(at(8), 50), s(at(8, 20), 55), s(at(8, 40), 54)], session)!;
    expect(u.stillPercent, 1);
    expect(u.stillHours, closeTo(20 / 60, 0.001));
  });

  test('time with recording off is not counted, however short', () {
    final u = batteryUse(
      [s(at(8), 80), s(at(8, 10), 79), s(at(8, 20), 70), s(at(8, 30), 69)],
      // Stopped at 8:10, started again at 8:20.
      [Session(start: at(8), stop: at(8, 10)), Session(start: at(8, 20))],
    )!;
    expect(u.stillPercent, 2);
    expect(u.stillHours, closeTo(20 / 60, 0.001));
  });

  test('a long silence says nothing about what happened in it', () {
    final u = batteryUse([s(at(8), 80), s(at(11), 60), s(at(11, 10), 59)], session)!;
    expect(u.stillPercent, 1);
  });

  test('no samples: nothing measured, which is not the same as no drain', () {
    expect(batteryUse([], session), isNull);
    expect(batteryUse([s(at(8), 80)], session), isNull);
  });
}
