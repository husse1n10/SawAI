// The study report: recording statistics, and what the report holds (and
// doesn't) for Maya's five simulated weeks. (In three, a weekly stop is
// never suggested: it takes three sightings to become a routine.)

import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:sawai/drive/compare.dart';
import 'package:sawai/drive/route_time.dart';
import 'package:sawai/learn/learned.dart';
import 'package:sawai/learn/places.dart';
import 'package:sawai/learn/shop_habits.dart';
import 'package:sawai/stops/poi.dart';
import 'package:sawai/privacy/sent.dart';
import 'package:sawai/study/battery.dart';
import 'package:sawai/study/recording.dart';
import 'package:sawai/study/records.dart';
import 'package:sawai/study/report.dart';
import 'package:sawai/suggest/record.dart';
import 'package:sawai/suggest/replay.dart';
import 'package:sawai/trips/store.dart';

import 'support/maya.dart';

DateTime at(int h, [int m = 0]) => DateTime(2026, 12, 1, h, m);

List<DateTime> every30s(DateTime from, DateTime to) => [
  for (var t = from; t.isBefore(to); t = t.add(const Duration(seconds: 30))) t,
];

void main() {
  group('recording statistics', () {
    test('gaps inside a session, a kill, and a restart by Android', () {
      final sessions = [
        Session(start: at(8), stop: at(12)), // stopped by the user
        Session(start: at(13)), // killed: last fix at 15:00
        Session(start: at(16), bySystem: true), // still running
      ];
      final fixes = [
        ...every30s(at(8), at(10)),
        ...every30s(at(10, 20), at(12)), // 20 minutes lost
        ...every30s(at(13), at(15)),
        ...every30s(at(16), at(17)),
      ];
      final s = recordingStats(sessions, fixes, running: true, now: at(17));
      expect(s.sessions, 3);
      expect(s.hours, closeTo(4 + 2 + 1, 0.02));
      expect(s.gaps, 1);
      expect(s.gapTime.inMinutes, 20);
      expect(s.endedUnexpectedly, 1);
      expect(s.lostAfterKill.inMinutes, 60);
      expect(s.restartedBySystem, 1);
    });

    test('not running: the last open session was killed too', () {
      final s = recordingStats(
        [Session(start: at(8))],
        every30s(at(8), at(9)),
        running: false,
        now: at(11),
      );
      expect(s.endedUnexpectedly, 1);
      expect(s.hours, closeTo(1, 0.02));
      expect(s.lostAfterKill.inMinutes, 120);
    });

    test('nothing recorded', () {
      expect(recordingStats([], [], running: false, now: at(8)).sessions, 0);
    });
  });

  group('the report', () {
    final month = maya(days: 35);
    final data = LearnData(
      places: [
        Place(id: homeId, lat: 33.8463, lng: 35.9020, visits: 20, name: 'Beit Teta'),
        Place(id: campusId, lat: 33.8347, lng: 35.5381, visits: 15),
        Place(id: pharmacyId, lat: 33.8140, lng: 35.8520, visits: 3, name: 'Nour pharmacy'),
        Place(id: familyId, lat: 33.90, lng: 35.95, visits: 3),
        Place(id: coffeeId, lat: 33.85, lng: 35.91, visits: 1),
      ],
      visits: month.visits,
      trips: month.trips,
      daysRecorded: 35,
    );
    final now = month.visits.last.arrive.add(const Duration(hours: 1));
    final learned = Learned.from(data, now);
    // OSRM, a little optimistic, for every pair driven.
    final estimates = [
      for (final t in data.trips)
        if (t.fromPlace != null)
          Estimate(
            source: DriveSource.osrm,
            fromPlace: t.fromPlace!,
            toPlace: t.toPlace,
            askedAt: data.trips.first.start,
            duration: t.end.difference(t.start) * 0.8,
          ),
    ];
    // A suggestion on the last Friday, before the drive to the pharmacy.
    final toPharmacy = data.trips.lastWhere(
      (t) => t.fromPlace == campusId && t.toPlace == pharmacyId,
    );
    final home = data.trips.firstWhere(
      (t) => t.fromPlace == pharmacyId && t.start.isAfter(toPharmacy.end),
    );
    final suggestion = SuggestionRecord(
      id: 1,
      madeAt: toPharmacy.start.subtract(const Duration(minutes: 20)),
      at: campusId,
      stop: pharmacyId,
      dest: homeId,
      departAt: toPharmacy.start,
      arriveAt: home.end,
      promised: home.end.add(const Duration(minutes: 5)),
      dwell: const Duration(minutes: 8),
      weekdays: {5},
      response: SuggestionResponse.add,
      useful: true,
    );
    // The Friday before: deferred, and nobody opened the app.
    final deferred = SuggestionRecord(
      id: 2,
      madeAt: suggestion.madeAt.subtract(const Duration(days: 7)),
      at: campusId,
      stop: pharmacyId,
      dest: homeId,
      departAt: suggestion.departAt.subtract(const Duration(days: 7)),
      arriveAt: suggestion.arriveAt.subtract(const Duration(days: 7)),
      promised: suggestion.promised.subtract(const Duration(days: 7)),
      dwell: const Duration(minutes: 8),
      weekdays: {5},
      held: true,
      need: 0.5,
    );
    final draft = StudyDraft(
      participant: 'P03',
      platform: 'android',
      battery: const BatteryUse(
        stillHours: 312.04,
        stillPercent: 250,
        movingHours: 20,
        movingPercent: 61,
        pluggedHours: 68,
      ),
      made: now,
      recording: const RecordingStats(
        hours: 400,
        sessions: 3,
        endedUnexpectedly: 1,
        restartedBySystem: 1,
        gaps: 4,
        gapTime: Duration(minutes: 52),
        lostAfterKill: Duration(minutes: 90),
      ),
      data: data,
      learned: learned,
      comparison: DriveComparison.from(data.trips, estimates),
      suggestions: [suggestion, deferred],
      replay: replay(data, estimates),
      asks: [
        AskRecord(
          at: now,
          redacted: 'Can I stop at P1 and still be home by T1?',
          ask: 'canStop',
          source: AskSource.local,
          helped: true,
          took: const Duration(milliseconds: 90),
        ),
        AskRecord(
          at: now,
          redacted: 'shu l akhbar',
          ask: 'help',
          source: AskSource.online,
          took: const Duration(milliseconds: 1310),
        ),
        // From before response times were kept.
        AskRecord(at: now, redacted: 'hi', ask: 'help', source: AskSource.online),
      ],
      sent: [
        for (final ms in [900, 310])
          SentRecord(
            at: now,
            service: 'osrm',
            payload: '33.835,35.538 → 33.846,35.902',
            ok: true,
            took: Duration(milliseconds: ms),
          ),
        SentRecord(
          at: now,
          service: 'list',
          payload: 'offers',
          ok: false,
          took: const Duration(seconds: 30),
        ),
      ],
      settings: const {'onlineEstimates': true, 'askOnline': false},
    );

    test('counts what happened', () {
      final j = draft.toJson(checks: {0: true, 1: false});
      expect(j['schema'], studySchema);
      expect(j['participant'], 'P03');
      expect(j['recording'], containsPair('gapMinutes', 52.0));
      final learning = j['learning']! as Map<String, Object?>;
      expect(learning['home'], isTrue);
      expect(learning['campus'], isTrue);
      expect(learning['routines'], learned.routines.length);
      expect(learning['routinesRight'], 1);
      expect(learning['routinesWrong'], 1);
      expect(learning['routinesNotChecked'], learned.routines.length - 2);

      final times = j['driveTimes']! as Map<String, Object?>;
      final osrm = times['osrm']! as Map<String, Object?>;
      final errors = osrm['errorsMin']! as List<double>;
      expect(errors, orderedEquals([...errors]..sort()), reason: 'no order of drives');
      expect(osrm['biasMin']! as double, lessThan(0), reason: 'OSRM is optimistic here');
      expect(times, contains('history'));

      final s = j['suggestions']! as Map<String, Object?>;
      expect(s['shown'], 1);
      expect(s['stopped'], 1);
      expect(s['keptPromise'], 1);
      expect(s['answers'], containsPair('add', 1));
      expect(s['useful'], containsPair('yes', 1));
      expect(s['useful'], containsPair('notAnswered', 0), reason: 'deferred ones are apart');
      final d = s['deferred']! as Map<String, Object?>;
      expect(d['count'], 1);
      expect(d['answers'], containsPair('none', 1));
      expect(d['stopped'], 1);

      final r = j['replay']! as Map<String, Object?>;
      expect(r['days'], greaterThan(0));
      expect(r['suggestions'], greaterThan(0), reason: 'Friday pharmacy stops');

      final ask = j['ask']! as Map<String, Object?>;
      expect(ask['questions'], 3);
      expect(ask['notUnderstood'], 2);
      expect(ask['source'], {'local': 1, 'online': 2, 'fallback': 0});
      expect(ask, isNot(contains('log')), reason: 'not included unless chosen');
      expect(j['privacy'], containsPair('requests', {'osrm': 2, 'list': 1}));
      expect(j['privacy'], containsPair('failed', 1));
    });

    test('a kind of shop: any shop of it counts as the stop', () {
      final cafes = StudyDraft(
        participant: draft.participant,
        platform: draft.platform,
        battery: draft.battery,
        made: draft.made,
        recording: draft.recording,
        data: LearnData(
          places: data.places,
          visits: data.visits,
          trips: data.trips,
          daysRecorded: data.daysRecorded,
          nearShops: const {
            pharmacyId: [Category.pharmacy],
          },
        ),
        learned: learned,
        comparison: draft.comparison,
        suggestions: [suggestion.about(anyShop(Category.pharmacy)), deferred],
        replay: draft.replay,
        asks: const [],
        sent: const [],
        settings: const {},
      );
      final s = cafes.toJson()['suggestions']! as Map<String, Object?>;
      expect((s['shown'], s['stopped'], s['keptPromise']), (1, 1, 1));
      expect(s['byKind'], {'shown': 1, 'stopped': 1});
      expect((draft.toJson()['suggestions']! as Map)['byKind'], {'shown': 0, 'stopped': 0});
      expect((draft.toJson()['learning']! as Map)['shopHabits'], 0);
    });

    test('battery use and response times', () {
      final j = draft.toJson();
      expect(j['platform'], 'android');
      expect(j['battery'], {
        'parkedHours': 312.0,
        'parkedPercent': 250,
        'movingHours': 20.0,
        'movingPercent': 61,
        'pluggedInHours': 68.0,
      });
      expect(j['responseMs'], {
        'ask': {
          'local': [90],
          'online': [1310],
        },
        // Sorted, and only the ones that worked: a timeout is a failure.
        'requests': {
          'osrm': [310, 900],
        },
      });
    });

    test('questions only when the participant includes them, redacted', () {
      final ask = draft.toJson(includeQuestions: true)['ask']! as Map<String, Object?>;
      final log = ask['log']! as List<Object?>;
      expect(log.first, containsPair('text', 'Can I stop at P1 and still be home by T1?'));
    });

    test('no coordinates, place names or times of day', () {
      final file = draft.encode(checks: {0: true}, includeQuestions: true);
      expect(jsonDecode(file), isA<Map<String, Object?>>());
      expect(file, isNot(contains('Nour')));
      expect(file, isNot(contains('Teta')));
      expect(file, isNot(contains('33.8')));
      expect(file, isNot(contains('35.')));
      expect(RegExp(r'\d{1,2}:\d{2}').hasMatch(file), isFalse);
      expect(RegExp(r'\d+\.\d{3,}').hasMatch(file), isFalse);
    });
  });
}
