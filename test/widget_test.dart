// Logger screen renders in English and Arabic (RTL) with no overflow.

import 'package:flutter_foreground_task/flutter_foreground_task.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sawai/drive/compare.dart';
import 'package:sawai/drive/route_time.dart';
import 'package:sawai/learn/learned.dart';
import 'package:sawai/learn/places.dart';
import 'package:sawai/learn/routines.dart';
import 'package:sawai/main.dart';
import 'package:sawai/suggest/engine.dart';
import 'package:sawai/suggest/record.dart';
import 'package:sawai/suggest/replay.dart';
import 'package:sawai/suggest/views.dart';
import 'package:sawai/trips/logger_repo.dart';
import 'package:sawai/trips/segmenter.dart';
import 'package:sawai/trips/store.dart';
import 'package:sawai/widgets/common.dart';

/// Friday: parked on campus at 3:10, the pharmacy (place 3) on the way home.
SuggestionRecord fridayPharmacy({SuggestionResponse? response, bool? useful}) => SuggestionRecord(
  id: 7,
  madeAt: DateTime(2026, 12, 18, 15, 10),
  at: 2,
  stop: 3,
  dest: 1,
  departAt: DateTime(2026, 12, 18, 15, 35),
  arriveAt: DateTime(2026, 12, 18, 17, 1),
  promised: DateTime(2026, 12, 18, 17, 10),
  dwell: const Duration(minutes: 8),
  weekdays: const {DateTime.friday},
  extra: const Duration(minutes: 16),
  response: response,
  useful: useful,
);

ReplayCase replayed(DateTime left, DateTime arrived) => ReplayCase(
  suggestion: Suggestion(
    at: 2,
    stop: 3,
    dest: 1,
    departAt: DateTime(left.year, left.month, left.day, 15, 35),
    arriveAt: DateTime(left.year, left.month, left.day, 17, 1),
    promised: DateTime(left.year, left.month, left.day, 17, 10),
    dwell: const Duration(minutes: 8),
    weekdays: const {DateTime.friday},
  ),
  madeAt: DateTime(left.year, left.month, left.day, 15, 5),
  stopped: true,
  leftAt: left,
  arrived: arrived,
);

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

  bool online = false;
  int fetches = 0;

  SuggestionCards cards = SuggestionCards.none;
  final answered = <(int, SuggestionResponse)>[];
  final rated = <(int, bool)>[];
  int? goal;

  @override
  Future<SuggestionCards> suggestionCards() async => cards;

  @override
  Future<void> respondSuggestion(int id, SuggestionResponse response) async {
    answered.add((id, response));
    cards = SuggestionCards.none;
  }

  @override
  Future<void> rateSuggestion(int id, {required bool useful}) async {
    rated.add((id, useful));
    cards = SuggestionCards.none;
  }

  @override
  Future<void> allowSuggestions(int placeId) async =>
      places.firstWhere((p) => p.id == placeId).noSuggest = false;

  @override
  Future<int?> homeBy() async => goal;

  @override
  Future<void> setHomeBy(int? minutes) async => goal = minutes;

  /// Two Fridays replayed: +2 and +4 minutes on the trip with the stop.
  @override
  Future<SuggestionsView> suggestionsView() async => SuggestionsView(
    learned: await learned(),
    homeBy: goal,
    recent: [fridayPharmacy(response: SuggestionResponse.add, useful: true)],
    replay: ReplayReport(
      days: 35,
      cases: [
        replayed(DateTime(2026, 12, 25, 15, 40), DateTime(2026, 12, 25, 17, 8)),
        replayed(DateTime(2027, 1, 1, 15, 30), DateTime(2027, 1, 1, 17, 0)),
      ],
      quiet: const {QuietReason.unsure: 3, QuietReason.wouldBeLate: 1},
    ),
  );

  /// Three morning drives home → campus; OSRM answers once online is on.
  @override
  Future<DriveTimes> driveTimes() async {
    TripRecord drive(DateTime start, int minutes) => TripRecord(
      fromPlace: 1,
      toPlace: 2,
      start: start,
      end: start.add(Duration(minutes: minutes)),
    );
    final trips = [
      drive(DateTime(2026, 12, 14, 7, 50), 72),
      drive(DateTime(2026, 12, 15, 7, 52), 68),
      drive(DateTime(2026, 12, 16, 7, 48), 80),
    ];
    final estimates = [
      if (online)
        Estimate(
          source: DriveSource.osrm,
          fromPlace: 1,
          toPlace: 2,
          askedAt: DateTime(2026, 12, 16, 9),
          duration: const Duration(minutes: 40),
        ),
    ];
    return DriveTimes(
      comparison: DriveComparison.from(trips, estimates),
      learned: await learned(),
      online: online,
      googleReady: false,
    );
  }

  @override
  Future<bool> onlineEstimates() async => online;

  @override
  Future<void> setOnlineEstimates(bool on) async => online = on;

  @override
  Future<int> fetchEstimates() async {
    fetches++;
    return online ? 1 : 0;
  }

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

  Future<void> openDriveTimes(WidgetTester tester, String label) async {
    final link = find.text(label);
    await tester.scrollUntilVisible(link, 200);
    // Bring it clear of the screen edge before tapping.
    await tester.drag(find.byType(Scrollable).first, const Offset(0, -200));
    await tester.pumpAndSettle();
    await tester.tap(link);
    await tester.pumpAndSettle();
  }

  testWidgets('Drive times: accuracy per source, and online comparison off until turned on', (
    tester,
  ) async {
    final repo = FakeRepo(items: day);
    await pump(tester, 'en', repo);
    await openDriveTimes(tester, 'Drive times');

    // Past drives: +4 min on Tuesday, −10 min on Wednesday.
    expect(
      find.text('Typically off by 7\u00A0min · usually 3\u00A0min too short\nCompared on 2 drives'),
      findsOneWidget,
    );
    expect(find.text('Off. Turn on the comparison below.'), findsOneWidget);
    expect(find.text('Not set up: this build has no Google API key.'), findsNWidgets(2));
    expect(repo.fetches, 0, reason: 'nothing is sent while it is off');

    final toggle = find.byType(AppSwitch);
    await tester.scrollUntilVisible(toggle, 200);
    await tester.tap(toggle);
    await tester.pumpAndSettle();
    expect(repo.online, isTrue);
    expect(repo.fetches, 1);
    await tester.scrollUntilVisible(find.text('OpenStreetMap'), -200);
    expect(
      find.text(
        'Typically off by 32\u00A0min · usually 32\u00A0min too short\nCompared on 3 drives',
      ),
      findsOneWidget,
    );

    // Newest first. The first drive has no earlier one to learn from.
    final first = find.text(
      'Mon 14/12 · 7:50 AM · took 1\u00A0h\u00A012\u00A0min\nOSM 40\u00A0min',
    );
    await tester.scrollUntilVisible(first, 200);
    expect(first, findsOneWidget);
    expect(
      find.text(
        'Wed 16/12 · 7:48 AM · took 1\u00A0h\u00A020\u00A0min\n'
        'Past drives 1\u00A0h\u00A010\u00A0min · OSM 40\u00A0min',
      ),
      findsOneWidget,
    );
    expect(find.text('Home → Campus'), findsNWidgets(3));
    expect(tester.takeException(), isNull);
  });

  testWidgets('Drive times in Arabic', (tester) async {
    await pump(tester, 'ar', FakeRepo(items: day));
    await openDriveTimes(tester, 'مدة القيادة');
    expect(find.text('رحلاتك السابقة'), findsOneWidget);
    expect(
      find.text('الفرق المعتاد 7\u00A0د · أقصر عادةً بـ3\u00A0د\nقورن على رحلتين'),
      findsOneWidget,
    );
    await tester.scrollUntilVisible(find.text('آخر الرحلات'), 200);
    expect(find.text('البيت ← الجامعة'), findsWidgets);
    expect(tester.takeException(), isNull);
  });

  testWidgets('A suggestion while parked: stop and still be home by 5:10', (tester) async {
    final repo = FakeRepo(items: day)..cards = SuggestionCards(active: fridayPharmacy());
    await pump(tester, 'en', repo);
    expect(find.text('Place 3 on your way'), findsOneWidget);
    expect(find.text('You can stop at Place 3 and still be home by 5:10 PM.'), findsOneWidget);
    expect(
      find.text('A usual stop: Fridays. Adds about 16\u00A0min if you leave around 3:35 PM.'),
      findsOneWidget,
    );
    await tester.tap(find.text('Add stop'));
    await tester.pumpAndSettle();
    expect(repo.answered, [(7, SuggestionResponse.add)]);
    expect(find.text('Stop added. Arriving by 5:10 PM.'), findsOneWidget);
    expect(find.text('Place 3 on your way'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Afterwards, one question: was it useful?', (tester) async {
    final repo = FakeRepo(items: day)
      ..cards = SuggestionCards(ask: fridayPharmacy(response: SuggestionResponse.add));
    await pump(tester, 'en', repo);
    expect(find.text('Was the suggestion to stop at Place 3 useful?'), findsOneWidget);
    await tester.tap(find.text('Yes'));
    await tester.pumpAndSettle();
    expect(repo.rated, [(7, true)]);
    expect(find.text('Was the suggestion to stop at Place 3 useful?'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('The suggestion in Arabic', (tester) async {
    final repo = FakeRepo(items: day)..cards = SuggestionCards(active: fridayPharmacy());
    await pump(tester, 'ar', repo);
    expect(find.text('مكان 3 على طريقك'), findsOneWidget);
    expect(find.text('يمكنك التوقف عند مكان 3 والوصول إلى البيت قبل 5:10 م.'), findsOneWidget);
    expect(find.text('إلى البيت مباشرةً'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Suggestions: goal, rules, replay, recent, and places turned off', (tester) async {
    final repo = FakeRepo(items: day);
    repo.places.last.noSuggest = true;
    await pump(tester, 'en', repo);
    await openDriveTimes(tester, 'Suggestions');

    expect(find.text('No goal'), findsOneWidget);
    expect(find.text('Otherwise it says nothing.'), findsOneWidget);
    expect(find.text('Replayed on 35 days: 2 suggestions.'), findsOneWidget);
    expect(
      find.text('You made the stop 2 times and arrived by the promised time 2 times.'),
      findsOneWidget,
    );
    expect(find.text('Trip time with the stop was typically off by 3\u00A0min.'), findsOneWidget);
    expect(find.text('Stayed quiet, unsure of a drive time: 3'), findsOneWidget);

    final recent = find.text('Promised by 5:10 PM · Added · Useful');
    await tester.scrollUntilVisible(recent, 200);
    expect(find.text('Place 3 · Fri 18/12 · 3:10 PM'), findsOneWidget);

    final allow = find.text('Tap to allow suggestions again');
    await tester.scrollUntilVisible(allow, 200);
    await tester.drag(find.byType(Scrollable).first, const Offset(0, -300));
    await tester.pumpAndSettle();
    await tester.tap(allow);
    await tester.pumpAndSettle();
    expect(repo.places.last.noSuggest, isFalse);
    expect(find.text('Tap to allow suggestions again'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Suggestions in Arabic', (tester) async {
    await pump(tester, 'ar', FakeRepo(items: day));
    await openDriveTimes(tester, 'الاقتراحات');
    expect(find.text('أُعيد على 35 يومًا: اقتراحان.'), findsOneWidget);
    expect(find.text('توقفت مرتين، ووصلت قبل الوقت الموعود مرتين.'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
