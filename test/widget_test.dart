// Logger screen renders in English and Arabic (RTL) with no overflow.

import 'package:flutter_foreground_task/flutter_foreground_task.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sawai/learn/learned.dart';
import 'package:sawai/learn/places.dart';
import 'package:sawai/learn/routines.dart';
import 'package:sawai/main.dart';
import 'package:sawai/trips/logger_repo.dart';
import 'package:sawai/trips/segmenter.dart';
import 'package:sawai/trips/store.dart';

class FakeRepo extends LoggerRepo {
  FakeRepo({this.items = const []});

  final List<TimelineItem> items;
  bool running = false;
  (int, String?)? renamed;

  final places = [
    Place(id: 1, lat: 33.8463, lng: 35.9020, visits: 20),
    Place(id: 2, lat: 33.8366, lng: 35.5408, visits: 15),
    Place(id: 3, lat: 33.8195, lng: 35.8520, visits: 3),
  ];

  @override
  Future<Learned> learned() async => Learned(
    places: places,
    kinds: const {1: PlaceKind.home, 2: PlaceKind.campus},
    daysRecorded: 21,
    routines: [
      Routine(
        type: RoutineType.trip,
        fromPlace: 1,
        place: 2,
        weekdays: const {1, 2, 3, 4, 5},
        minuteOfDay: 7 * 60 + 50,
        typical: const Duration(minutes: 70),
        count: 15,
        lastSeen: DateTime(2026, 12, 18),
      ),
      Routine(
        type: RoutineType.stop,
        place: 3,
        nextPlace: 1,
        weekdays: const {DateTime.friday},
        minuteOfDay: 16 * 60 + 38,
        typical: const Duration(minutes: 8),
        count: 3,
        lastSeen: DateTime(2026, 12, 18),
      ),
    ],
  );

  @override
  Future<void> renamePlace(int id, String? name) async {
    renamed = (id, name);
    places.firstWhere((p) => p.id == id).name = name;
  }

  @override
  Future<bool> isRunning() async => running;

  @override
  Future<DaySummary> summary() async =>
      DaySummary(fixes: 412, stops: 3, drives: 2, lastFix: DateTime(2026, 12, 18, 17, 55));

  @override
  Future<List<TimelineItem>> timeline() async => items;

  @override
  Future<StartResult> start({required bool arabic}) async {
    running = true;
    return StartResult.ok;
  }

  @override
  Future<void> stop() async => running = false;

  @override
  void listen(DataCallback onData) {}

  @override
  void unlisten(DataCallback onData) {}
}

final day = [
  StopItem(
    start: DateTime(2026, 12, 18, 17, 55),
    end: null,
    lat: 33.8463,
    lng: 35.9020,
    placeId: 1,
  ),
  MoveItem(
    start: DateTime(2026, 12, 18, 16, 47),
    end: DateTime(2026, 12, 18, 17, 55),
    distanceM: 21400,
    mode: TripMode.drive,
  ),
  StopItem(
    start: DateTime(2026, 12, 18, 16, 39),
    end: DateTime(2026, 12, 18, 16, 47),
    lat: 33.8195,
    lng: 35.8520,
    placeId: 3,
  ),
];

void main() {
  setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);

  Future<void> pump(WidgetTester tester, String lang, FakeRepo repo) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(SawApp(repo: repo, initialLocale: Locale(lang)));
    await tester.pumpAndSettle();
  }

  testWidgets('English: off, then recording, with today\'s stops and drives', (tester) async {
    final repo = FakeRepo(items: day);
    await pump(tester, 'en', repo);
    expect(find.text('Trip logger'), findsOneWidget);
    expect(find.text('Off'), findsOneWidget);
    expect(find.text('Drive · 21.4 km'), findsOneWidget);
    expect(find.textContaining('still here'), findsOneWidget);
    expect(find.text('Home'), findsOneWidget, reason: 'stops are named by place');
    expect(find.text('Place 3'), findsOneWidget);

    await tester.tap(find.text('Start recording'));
    await tester.pumpAndSettle();
    expect(find.text('Recording'), findsOneWidget);
    expect(find.text('Stop'), findsWidgets);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Arabic: right-to-left and translated', (tester) async {
    await pump(tester, 'ar', FakeRepo(items: day));
    expect(find.text('مسجّل الرحلات'), findsOneWidget);
    expect(find.text('بدء التسجيل'), findsOneWidget);
    final dir = Directionality.of(tester.element(find.text('مسجّل الرحلات')));
    expect(dir, TextDirection.rtl);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Empty day shows a plain hint', (tester) async {
    await pump(tester, 'en', FakeRepo());
    expect(find.textContaining('Nothing yet'), findsOneWidget);
  });

  testWidgets('Learned: routines in plain words, and a place can be named', (tester) async {
    final repo = FakeRepo(items: day);
    await pump(tester, 'en', repo);
    final link = find.text('Routines and places');
    await tester.scrollUntilVisible(link, 200);
    expect(find.text('3 places · 2 routines'), findsOneWidget);
    await tester.tap(link);
    await tester.pumpAndSettle();

    expect(find.text('Home → Campus'), findsOneWidget);
    expect(
      find.text(
        'Weekdays · leaves around 7:50 AM · usually 1\u00A0h\u00A010\u00A0min\nSeen on 15 days',
      ),
      findsOneWidget,
    );
    expect(
      find.text('Fridays · around 4:38 PM · about 8\u00A0min · on the way home\nSeen on 3 days'),
      findsOneWidget,
    );

    final place3 = find.text('Place 3').last; // in Places, below the routine
    await tester.scrollUntilVisible(place3, 200);
    await tester.tap(place3);
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'Nour Pharmacy');
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect(repo.renamed, (3, 'Nour Pharmacy'));
    expect(find.text('Nour Pharmacy'), findsNWidgets(2));
    expect(tester.takeException(), isNull);
  });

  testWidgets('Learned in Arabic reads right to left', (tester) async {
    await pump(tester, 'ar', FakeRepo(items: day));
    final link = find.text('العادات والأماكن');
    await tester.scrollUntilVisible(link, 200);
    expect(find.text('3 أماكن · عادتان'), findsOneWidget);
    await tester.tap(link);
    await tester.pumpAndSettle();
    expect(find.text('البيت ← الجامعة'), findsOneWidget);
    expect(
      find.text(
        'أيام الجمعة · نحو 4:38 م · حوالى 8\u00A0د · في الطريق إلى البيت\nتكرّرت في 3 أيام',
      ),
      findsOneWidget,
    );
    expect(tester.takeException(), isNull);
  });
}
