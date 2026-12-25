// The app's screens in English and Arabic (RTL), on a fake repo: first run,
// the three tabs, Settings, and the screens they open.

import 'dart:convert';

import 'package:flutter_foreground_task/flutter_foreground_task.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sawai/ask/answer.dart';
import 'package:sawai/ask/server.dart';
import 'package:sawai/drive/compare.dart';
import 'package:sawai/drive/route_time.dart';
import 'package:sawai/home/now.dart';
import 'package:sawai/home/other_stop.dart';
import 'package:sawai/home/views.dart';
import 'package:sawai/l10n/strings.dart';
import 'package:sawai/learn/learned.dart';
import 'package:sawai/learn/places.dart';
import 'package:sawai/learn/routines.dart';
import 'package:sawai/learn/shop_habits.dart';
import 'package:sawai/learn/schedule.dart';
import 'package:sawai/main.dart';
import 'package:sawai/privacy/sent.dart';
import 'package:sawai/screens/ask_screen.dart';
import 'package:sawai/screens/driving_screen.dart';
import 'package:sawai/screens/splash_screen.dart';
import 'package:sawai/screens/suggestion_cards.dart';
import 'package:sawai/screens/suggestions_screen.dart';
import 'package:sawai/stops/corridor.dart';
import 'package:sawai/stops/offers.dart';
import 'package:sawai/stops/poi.dart';
import 'package:sawai/stops/prefs.dart';
import 'package:sawai/stops/rank.dart';
import 'package:sawai/study/recording.dart';
import 'package:sawai/study/records.dart';
import 'package:sawai/study/report.dart';
import 'package:sawai/suggest/added.dart';
import 'package:sawai/suggest/engine.dart';
import 'package:sawai/suggest/record.dart';
import 'package:sawai/suggest/replay.dart';
import 'package:sawai/suggest/views.dart';
import 'package:sawai/theme/app_theme.dart';
import 'package:sawai/trips/logger_repo.dart';
import 'package:sawai/trips/phone_use.dart';
import 'package:sawai/trips/segmenter.dart';
import 'package:sawai/trips/store.dart';
import 'package:sawai/widgets/common.dart';

/// Friday: parked on campus at 3:10, the pharmacy (place 3) on the way home.
SuggestionRecord fridayPharmacy({SuggestionResponse? response, bool? useful, bool held = false}) =>
    SuggestionRecord(
      id: held ? 8 : 7,
      madeAt: DateTime(2026, 12, 18, 15, held ? 20 : 10),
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
      held: held,
    );

/// The same Friday: a café on the way home, whichever one, and Café Younes
/// is the one named.
SuggestionRecord anyCafe({int id = 9}) => SuggestionRecord(
  id: id,
  madeAt: DateTime(2026, 12, 18, 15, 10),
  at: 2,
  stop: anyShop(Category.cafe),
  dest: 1,
  departAt: DateTime(2026, 12, 18, 15, 35),
  arriveAt: DateTime(2026, 12, 18, 17, 1),
  promised: DateTime(2026, 12, 18, 17, 10),
  dwell: const Duration(minutes: 8),
  weekdays: const {DateTime.friday},
  extra: const Duration(minutes: 16),
  shop: const ShopStop(
    Poi(id: 5, category: Category.cafe, lat: 0, lng: 0, name: 'Café Younes', nameAr: 'مقهى يونس'),
    alongM: 4210,
  ),
);

const studentOffer = Offer(
  id: 'b',
  business: Bi('Bean Corner', 'بين كورنر'),
  headline: Bi('15% off any coffee', 'خصم 15% على كل أنواع القهوة'),
  lat: 0,
  lng: 0,
  category: Category.cafe,
  eligibility: Eligibility.students,
  verified: true,
);

/// A shop on the way, six extra minutes.
StopChoice onRoad(
  String? name, {
  DateTime? arriveBy,
  int times = 0,
  Offer? offer,
  bool late = false,
}) => StopChoice(
  OnTheWay(
    Poi(id: 9, category: Category.fuel, lat: 0, lng: 0, name: name),
    offM: 90,
    alongM: 20000,
    added: const Duration(minutes: 6),
  ),
  arriveBy: arriveBy,
  times: times,
  offer: offer,
  late: late,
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
  FakeRepo({this.items = const [], this.onboardedFlag = true});

  final List<TimelineItem> items;
  bool running = false;

  /// The app was opened from the "SawAI isn't recording" reminder.
  bool startAsked = false;

  /// Sends the shell what the recording service would.
  DataCallback send = (_) {};
  bool onboardedFlag;
  bool deletedAll = false;
  (int, String?)? renamed;

  /// What Home shows while recording.
  HomeNow homeState = const HomeNow(activity: Activity.waiting);
  List<SentRecord> sentLog = const [];
  bool suggestOn = true;

  /// The class schedule, and whether campus is known.
  final classes = <ClassTime>[];
  bool campusKnown = false;

  @override
  Future<ScheduleView> scheduleView() async =>
      ScheduleView(schedule: Schedule([...classes]), campusKnown: campusKnown);

  @override
  Future<void> saveClass(ClassTime c) async {
    classes
      ..removeWhere((x) => c.id != null && x.id == c.id)
      ..add(
        ClassTime(
          id: c.id ?? classes.length + 1,
          weekday: c.weekday,
          start: c.start,
          end: c.end,
          since: c.since,
        ),
      );
  }

  @override
  Future<void> removeClass(int id) async => classes.removeWhere((c) => c.id == id);

  @override
  Future<void> removeClasses() async => classes.clear();

  final granted = {Perm.location};

  @override
  Future<HomeView> homeView() async => HomeView(
    now: running ? homeState : HomeNow.off,
    learned: await learned(),
    cards: cards,
    timeline: items,
    other: other,
    added: added,
    readAloud: readAloudFlag,
  );

  /// Another shop on the way, on Home.
  OtherStop? other;
  bool studentFlag = false;
  double? budgetSet;
  Set<Food> foodsSet = {};

  @override
  Future<void> setBudget(double? dollars) async => budgetSet = dollars;

  @override
  Future<void> setFoods(Set<Food> foods) async => foodsSet = foods;

  @override
  Future<void> setStudent(bool on) async => studentFlag = on;

  bool phoneUseFlag = false;
  PhoneUseAccess access = PhoneUseAccess.denied;
  int usageSettings = 0, appSettings = 0;

  @override
  Future<PhoneUseAccess> phoneUseAccess() async => access;

  @override
  Future<void> setPhoneUse(bool on) async => phoneUseFlag = on;

  @override
  Future<void> openPhoneUseSettings() async => usageSettings++;

  @override
  Future<void> openAppSettings() async => appSettings++;

  bool privateFlag = false;

  @override
  Future<bool> privateMode() async => privateFlag;

  @override
  Future<void> setPrivateMode(bool on) async => privateFlag = on;

  @override
  Future<PrivacyView> privacyView() async => PrivacyView(
    today: DaySummary(fixes: 412, stops: 3, drives: 2, lastFix: DateTime(2026, 12, 18, 17, 55)),
    sent: sentLog,
    sentTotal: sentLog.length,
    online: online,
    learned: await learned(),
    askOnline: askOnlineFlag,
    downloads: downloads,
    hasServer: server,
    privateMode: privateFlag,
    phoneUse: phoneUseFlag,
    phoneUseAccess: access,
  );

  @override
  Future<SettingsView> settingsView() async => SettingsView(
    homeBy: goal,
    suggestionsOn: suggestOn,
    granted: {...granted},
    readAloud: readAloudFlag,
    studyCode: study,
    classes: classes.length,
    prefs: StopPrefs(student: studentFlag, budget: budgetSet, foods: foodsSet),
  );

  // Voice.
  bool readAloudFlag = false, voiceAvailable = true;
  final spoken = <(String, bool)>[];

  @override
  Future<bool> readAloud() async => readAloudFlag;

  @override
  Future<void> setReadAloud(bool on) async => readAloudFlag = on;

  @override
  Future<bool> speak(String text, {required bool arabic}) async {
    spoken.add((text, arabic));
    return voiceAvailable;
  }

  @override
  Future<void> askPermission(Perm p) async => granted.add(p);

  @override
  Future<bool> suggestionsOn() async => suggestOn;

  @override
  Future<void> setSuggestionsOn(bool on) async => suggestOn = on;

  @override
  Future<bool> onboarded() async => onboardedFlag;

  @override
  Future<void> setOnboarded() async => onboardedFlag = true;

  @override
  Future<void> deleteAll() async => deletedAll = true;

  // Ask and offers.
  final asked = <String>[];
  bool askOnlineFlag = false, downloads = false, server = true;
  int downloadsRun = 0;
  Answer Function(String) answerFor = (_) => const Answer(Bi('Yes.', 'نعم.'));
  List<OfferMatch> offerMatches = const [];

  @override
  Future<AskReply> ask(String text, {required bool arabic}) async {
    asked.add(text);
    return AskReply(
      answerFor(text),
      learned: await learned(),
      sent: askOnlineFlag ? 'redacted: $text' : null,
      askId: study == null ? null : asked.length,
    );
  }

  // Study.
  String? study;
  final askRatings = <(int, bool)>[];
  String? sharedReport;

  @override
  Future<String?> studyCode() async => study;

  @override
  Future<void> setStudyCode(String? code) async => study = code;

  @override
  Future<void> rateAnswer(int askId, {required bool helped}) async =>
      askRatings.add((askId, helped));

  @override
  Future<StudyDraft> studyDraft() async => StudyDraft(
    participant: study ?? '',
    platform: 'android',
    battery: null,
    made: DateTime(2027, 5, 20),
    recording: RecordingStats.empty,
    data: const LearnData(places: [], visits: [], trips: [], daysRecorded: 35),
    learned: await learned(),
    comparison: DriveComparison.empty,
    suggestions: const [],
    replay: const ReplayReport(days: 0, cases: [], quiet: {}),
    asks: [
      AskRecord(
        at: DateTime(2027, 5, 2, 15),
        redacted: 'Can I stop at P1 and still be home by T1?',
        ask: 'canStop',
        source: AskSource.local,
      ),
    ],
    sent: sentLog,
    settings: const {'suggestions': true},
  );

  @override
  Future<void> shareStudyReport(String json, String participant) async => sharedReport = json;

  @override
  Future<OffersView> offersView() async => OffersView(
    on: downloads,
    hasServer: server,
    learned: await learned(),
    loaded: downloads && downloadsRun > 0,
    matches: downloads && downloadsRun > 0 ? offerMatches : const [],
    elsewhere: downloads && downloadsRun > 0 ? 3 : 0,
    sample: true,
    privateMode: privateFlag,
    budget: budgetSet,
  );

  @override
  bool get hasServer => server;

  @override
  Future<bool> askOnline() async => askOnlineFlag;

  @override
  Future<void> setAskOnline(bool on) async => askOnlineFlag = on;

  @override
  Future<bool> downloadsOn() async => downloads;

  @override
  Future<void> setDownloadsOn(bool on) async => downloads = on;

  @override
  Future<int> downloadLists() async {
    if (!downloads) return 0;
    downloadsRun++;
    return downloadsRun == 1 ? 7 : 0;
  }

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
    shopRoutines: shopRoutines,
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

  List<Routine> shopRoutines = const [];
  List<Category> kindsOff = const [];
  SuggestionCards cards = SuggestionCards.none;
  final answered = <(int, SuggestionResponse)>[];
  final rated = <(int, bool)>[];
  int? goal;

  @override
  Future<void> respondSuggestion(int id, SuggestionResponse response) async {
    answered.add((id, response));
    cards = SuggestionCards.none;
    added = null;
  }

  @override
  Future<void> rateSuggestion(int id, {required bool useful}) async {
    rated.add((id, useful));
    cards = SuggestionCards.none;
  }

  @override
  Future<void> allowSuggestions(int stop) async => kindOfShop(stop) == null
      ? places.firstWhere((p) => p.id == stop).noSuggest = false
      : kindsOff = [
          for (final k in kindsOff)
            if (anyShop(k) != stop) k,
        ];

  @override
  Future<int?> homeBy() async => goal;

  @override
  Future<void> setHomeBy(int? minutes) async => goal = minutes;

  /// Two Fridays replayed: +2 and +4 minutes on the trip with the stop.
  @override
  Future<SuggestionsView> suggestionsView() async => SuggestionsView(
    learned: await learned(),
    homeBy: goal,
    kindsOff: kindsOff,
    recent: [
      if (kindsOff.isNotEmpty) anyCafe(),
      fridayPharmacy(response: SuggestionResponse.add, useful: true),
      fridayPharmacy(held: true),
    ],
    replay: ReplayReport(
      days: 35,
      cases: [
        replayed(DateTime(2026, 12, 25, 15, 40), DateTime(2026, 12, 25, 17, 8)),
        replayed(DateTime(2027, 1, 1, 15, 30), DateTime(2027, 1, 1, 17, 0)),
      ],
      held: [replayed(DateTime(2027, 1, 8, 15, 30), DateTime(2027, 1, 8, 17, 0))],
      quiet: const {QuietReason.unsure: 3, QuietReason.wouldBeLate: 1, QuietReason.lowNeed: 2},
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
      privateMode: privateFlag,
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
  Future<StartResult> start({required bool arabic}) async {
    running = true;
    return StartResult.ok;
  }

  @override
  Future<void> stop() async => running = false;

  @override
  Future<bool> takeStartRequest() async => startAsked;

  /// On the road: since when somebody drives, the stop they added, and what
  /// their map app was asked to show.
  DateTime? driving;
  AddedStop? added;
  bool directionsAsked = false, hasMapApp = true;
  final directions = <(double, double)>[];

  @override
  Future<DateTime?> drivingSince() async => driving;

  @override
  Future<bool> takeDirectionsRequest() async {
    final asked = directionsAsked;
    directionsAsked = false;
    return asked;
  }

  @override
  Future<bool> openDirections(LatLng at) async {
    if (hasMapApp) directions.add((at.lat, at.lng));
    return hasMapApp;
  }

  @override
  void listen(DataCallback onData) => send = onData;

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
  Future<void> pump(WidgetTester tester, String lang, FakeRepo repo) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(SawApp(repo: repo, initialLocale: Locale(lang)));
    await tester.pumpAndSettle();
  }

  Future<void> tab(WidgetTester tester, String label) async {
    await tester.tap(find.text(label));
    await tester.pumpAndSettle();
  }

  testWidgets('Opens on the logo animation, then Home', (tester) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      SawApp(
        repo: FakeRepo(items: day),
        initialLocale: const Locale('en'),
      ),
    );
    await tester.pump(const Duration(milliseconds: 1000));
    expect(find.byType(SplashScreen), findsOneWidget);
    expect(find.text('Recording is off'), findsNothing);

    await tester.pumpAndSettle();
    expect(find.byType(SplashScreen), findsNothing);
    expect(find.text('Recording is off'), findsOneWidget);
  });

  testWidgets('Home, off: today\'s stops and drives, and a way to start', (tester) async {
    final repo = FakeRepo(items: day);
    await pump(tester, 'en', repo);
    expect(find.text('Recording is off'), findsOneWidget);
    expect(find.textContaining('Not recording'), findsOneWidget);
    expect(find.text('Drive · 21.4 km'), findsOneWidget);
    expect(find.textContaining('still here'), findsOneWidget);
    expect(find.text('Home'), findsWidgets, reason: 'stops are named by place');
    expect(find.text('Place 3'), findsOneWidget);

    await tester.tap(find.text('Start recording'));
    await tester.pumpAndSettle();
    expect(repo.running, isTrue);
    expect(find.text('Recording is off'), findsNothing);
    expect(find.textContaining('waiting for the first stop'), findsOneWidget);

    await tab(tester, 'Privacy');
    expect(find.text('Recording'), findsWidgets);
    expect(find.text('Stop'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Opened from the "not recording" reminder, recording starts again', (tester) async {
    final repo = FakeRepo(items: day)..startAsked = true;
    await pump(tester, 'en', repo);
    expect(repo.running, isTrue);
    expect(find.text('Recording is off'), findsNothing);
  });

  testWidgets('The reminder never turns off a recording that is already on', (tester) async {
    final repo = FakeRepo(items: day)
      ..startAsked = true
      ..running = true;
    await pump(tester, 'en', repo);
    expect(repo.running, isTrue);
  });

  testWidgets('Location switched off while recording: the app says so until it is back', (
    tester,
  ) async {
    final repo = FakeRepo(items: day)
      ..running = true
      ..homeState = HomeNow(
        activity: Activity.moving,
        place: 1,
        since: DateTime(2026, 12, 18, 11, 29),
        homeBy: 18 * 60,
      );
    await pump(tester, 'en', repo);
    expect(find.textContaining('Location is turned off'), findsNothing);
    expect(find.textContaining('On the move'), findsWidgets);

    repo.send({'state': 'locationOff', 'lastFix': null});
    await tester.pumpAndSettle();
    expect(find.textContaining('Location is turned off'), findsOneWidget);
    expect(find.text('Open Settings'), findsOneWidget);
    // It can't know where the driver is, so it doesn't say.
    expect(find.textContaining('On the move'), findsNothing);
    expect(find.textContaining('Not recording'), findsOneWidget);
    expect(find.textContaining('6:00'), findsOneWidget, reason: 'the goal stays');
    await tab(tester, 'Privacy');
    expect(find.textContaining('location is off'), findsOneWidget);
    // Refreshing doesn't hide it.
    await tester.pump(const Duration(seconds: 31));
    await tester.pumpAndSettle();
    expect(find.textContaining('Location is turned off'), findsOneWidget);

    repo.send({'state': 'moving', 'lastFix': null});
    await tester.pumpAndSettle();
    expect(find.textContaining('Location is turned off'), findsNothing);
    expect(find.textContaining('location is off'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  for (final lang in ['en', 'ar']) {
    testWidgets('The location can’t be right: $lang says so, and suggests nothing', (tester) async {
      String t(Bi b) => lang == 'ar' ? b.ar : b.en;
      final repo = FakeRepo(items: day)
        ..running = true
        ..cards = SuggestionCards(active: fridayPharmacy())
        ..homeState = HomeNow(
          activity: Activity.parked,
          place: 1,
          since: DateTime(2026, 12, 18, 11, 29),
          homeBy: 18 * 60,
        );
      await pump(tester, lang, repo);
      expect(find.byType(SuggestionCard), findsOneWidget);

      repo.send({'state': 'locationUnsure', 'lastFix': null});
      await tester.pumpAndSettle();
      expect(find.text(t(S.locationUnsure)), findsOneWidget);
      expect(find.textContaining(t(S.whereUnsure)), findsOneWidget);
      expect(find.byType(SuggestionCard), findsNothing);
      expect(find.textContaining(t(S.stillHere)), findsNothing);
      expect(find.text(t(S.arrivedAt(clockBi(17 * 60 + 55)))), findsOneWidget);
      expect(find.text(t(S.openSettings)), findsNothing, reason: 'no setting fixes it');
      // Refreshing doesn't hide it.
      await tester.pump(const Duration(seconds: 31));
      await tester.pumpAndSettle();
      expect(find.text(t(S.locationUnsure)), findsOneWidget);
      await tab(tester, t(S.navPrivacy));
      expect(find.textContaining(t(S.locationIsUnsure)), findsOneWidget);

      await tab(tester, t(S.navHome));
      repo.send({'state': 'still', 'lastFix': null});
      await tester.pumpAndSettle();
      expect(find.text(t(S.locationUnsure)), findsNothing);
      expect(find.byType(SuggestionCard), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('Arabic: right-to-left and translated', (tester) async {
    await pump(tester, 'ar', FakeRepo(items: day));
    expect(find.text('التسجيل متوقف'), findsOneWidget);
    expect(find.text('بدء التسجيل'), findsOneWidget);
    expect(find.text('الخصوصية'), findsOneWidget);
    final dir = Directionality.of(tester.element(find.text('بدء التسجيل')));
    expect(dir, TextDirection.rtl);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Empty day shows a plain hint', (tester) async {
    await pump(tester, 'en', FakeRepo());
    expect(find.textContaining('Nothing yet'), findsOneWidget);
  });

  testWidgets('Home, parked: the next drive against the goal, and why SawAI is quiet', (
    tester,
  ) async {
    final now = DateTime.now();
    final usual = DateTime(now.year, now.month, now.day, 16, 5);
    final repo = FakeRepo(items: day)
      ..running = true
      ..homeState = HomeNow(
        activity: Activity.parked,
        place: 2,
        since: DateTime(now.year, now.month, now.day, 7, 50),
        next: NextDrive(
          to: 1,
          usual: usual,
          leaveAt: usual,
          leg: const Leg(Duration(minutes: 70), Duration(minutes: 5), DriveSource.history),
        ),
        hush: Hush.noErrand,
        homeBy: 18 * 60,
        kinds: const {1: PlaceKind.home, 2: PlaceKind.campus},
      );
    await pump(tester, 'en', repo);
    expect(find.text('Home by 6:00 PM'), findsOneWidget);
    expect(find.textContaining('At Campus since 7:50 AM'), findsOneWidget);
    expect(find.text('1\u00A0h\u00A010\u00A0min'), findsOneWidget);
    expect(find.text('To Home · you usually leave at 4:05 PM'), findsOneWidget);
    expect(find.text('Arrive around 5:15 PM'), findsOneWidget);
    expect(find.text('45\u00A0min before your goal'), findsOneWidget);
    expect(find.text('Nothing to say right now'), findsOneWidget);
    expect(find.text('You don’t usually stop on the way on this drive.'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Home: no time for the usual stop, but another shop still fits', (tester) async {
    final now = DateTime.now();
    final repo = FakeRepo(items: day)
      ..running = true
      ..other = OtherStop(onRoad('Nour Pharmacy', arriveBy: DateTime(2026, 12, 18, 17)), dest: 1)
      ..homeState = HomeNow(
        activity: Activity.parked,
        place: 2,
        since: DateTime(now.year, now.month, now.day, 7, 50),
        hush: Hush.wouldBeLate,
        late: (stop: 3, dest: 1, departAt: now),
      );
    await pump(tester, 'en', repo);
    // Only the usual stop: the next line names one that does fit.
    expect(find.text('Your usual stop would get you home after your goal.'), findsOneWidget);
    const fits = 'Nour Pharmacy is on your way too. With a stop there you’d reach Home by 5:00 PM.';
    expect(find.text(fits), findsOneWidget);
    expect(tester.takeException(), isNull);

    // The offer that moved the shop up is named.
    final choice = onRoad(
      'Nour Pharmacy',
      arriveBy: DateTime(2026, 12, 18, 17),
      offer: studentOffer,
    );
    await tester.pumpWidget(const SizedBox());
    await pump(tester, 'en', repo..other = OtherStop(choice, dest: 1));
    expect(find.text('$fits Offer there: ${studentOffer.headline.en}.'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('A habit at a kind of shop: names one, says why, and can be turned off', (
    tester,
  ) async {
    final repo = FakeRepo(items: day)..cards = SuggestionCards(active: anyCafe());
    await pump(tester, 'en', repo);
    expect(find.text('Café on your way: Café Younes'), findsOneWidget);
    expect(find.text('You can stop at Café Younes and still be home by 5:10 PM.'), findsOneWidget);
    String plain(Finder f) => tester.widget<Text>(f).data!.replaceAll('\u00A0', ' ');
    expect(
      plain(find.textContaining('You usually stop at a café')),
      'You usually stop at a café: Fridays. This one is about 4 km from here. '
      'Adds about 16 min if you leave around 3:35 PM.',
    );
    expect(find.text('Don’t suggest this place'), findsNothing);
    await tester.ensureVisible(find.text('Don’t suggest cafés'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Don’t suggest cafés'));
    await tester.pumpAndSettle();
    expect(repo.answered, [(9, SuggestionResponse.never)]);
    expect(find.text('SawAI won’t suggest cafés again.'), findsOneWidget);
    expect(tester.takeException(), isNull);

    await tester.pumpWidget(const SizedBox());
    await pump(tester, 'ar', FakeRepo(items: day)..cards = SuggestionCards(active: anyCafe()));
    expect(find.text('مقهى على طريقك: مقهى يونس'), findsOneWidget);
    expect(
      plain(find.textContaining('تتوقف عادةً عند مقهى')),
      contains('على بُعد نحو 4 كم من هنا.'),
    );
    expect(find.text('عدم اقتراح المقاهي'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Learned lists a kind of shop, and it can be allowed again', (tester) async {
    final repo = FakeRepo(items: day)
      ..kindsOff = [Category.cafe]
      ..shopRoutines = [
        Routine(
          type: RoutineType.stop,
          place: anyShop(Category.cafe),
          nextPlace: 2,
          weekdays: const {1, 2, 3, 4, 5},
          minuteOfDay: 7 * 60 + 45,
          typical: const Duration(minutes: 6),
          count: 14,
          lastSeen: DateTime(2026, 12, 18),
          shops: 4,
        ),
      ];
    await pump(tester, 'en', repo);
    await tab(tester, 'Learned');
    expect(find.text('Café'), findsOneWidget);
    expect(find.textContaining('Seen on 14 days, at 4 different ones'), findsOneWidget);
    expect(find.textContaining('on the way to Campus'), findsOneWidget);

    await tester.ensureVisible(find.text('Suggestions'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Suggestions'));
    await tester.pumpAndSettle();
    final list = find.descendant(
      of: find.byType(SuggestionsScreen),
      matching: find.byType(Scrollable),
    );
    await tester.scrollUntilVisible(
      find.textContaining('Café Younes · '),
      200,
      scrollable: list.first,
    );
    final allow = find.text('Tap to allow suggestions again');
    await tester.scrollUntilVisible(allow, 200, scrollable: list.first);
    await tester.ensureVisible(allow);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Tap to allow suggestions again'));
    await tester.pumpAndSettle();
    expect(repo.kindsOff, isEmpty);
    expect(find.text('Not suggested'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('A suggestion says when another shop on the way has an offer', (tester) async {
    final repo = FakeRepo(items: day)
      ..cards = SuggestionCards(active: fridayPharmacy())
      ..other = OtherStop(
        onRoad(null, arriveBy: DateTime(2026, 12, 18, 17), offer: studentOffer),
        dest: 1,
      );
    const also = 'Also on your way: Bean Corner, 15% off any coffee. Home by 5:00 PM.';
    await pump(tester, 'en', repo);
    expect(find.text(also), findsOneWidget);

    await tester.pumpWidget(const SizedBox());
    repo.other = OtherStop(
      onRoad('Usual', arriveBy: DateTime(2026, 12, 18, 17), offer: studentOffer),
      dest: 1,
      same: true,
    );
    await pump(tester, 'ar', repo);
    expect(find.text('عرض هناك: خصم 15% على كل أنواع القهوة.'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Home, driving: where to, and SawAI waits until you park', (tester) async {
    final left = DateTime.now().subtract(const Duration(minutes: 25));
    final repo = FakeRepo(items: day)
      ..running = true
      ..homeState = HomeNow(
        activity: Activity.moving,
        place: 2,
        since: left,
        drive: CurrentDrive(
          since: left,
          from: 2,
          to: 3,
          leg: const Leg(Duration(minutes: 60), Duration(minutes: 5), DriveSource.history),
        ),
        hush: Hush.moving,
        kinds: const {1: PlaceKind.home, 2: PlaceKind.campus},
      );
    await pump(tester, 'en', repo);
    expect(find.textContaining('On the move since'), findsOneWidget);
    expect(find.textContaining('min left'), findsOneWidget);
    expect(find.textContaining('Probably to Place 3 · arrive around'), findsOneWidget);
    expect(find.textContaining('From Campus · left at'), findsOneWidget);
    expect(find.text('You’re on the move. SawAI waits until you park.'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Home, driving from an unknown place: it doesn’t name one', (tester) async {
    final left = DateTime.now().subtract(const Duration(minutes: 5));
    final repo = FakeRepo(items: day)
      ..running = true
      ..homeState = HomeNow(
        activity: Activity.moving,
        since: left,
        drive: CurrentDrive(since: left),
        hush: Hush.moving,
      );
    await pump(tester, 'en', repo);
    expect(find.text('On the move'), findsOneWidget);
    expect(find.textContaining('left at'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Learned: routines in plain words, and a place can be named', (tester) async {
    final repo = FakeRepo(items: day);
    await pump(tester, 'en', repo);
    await tab(tester, 'Learned');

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
    await tab(tester, 'ما تعلّمه');
    expect(find.text('البيت ← الجامعة'), findsOneWidget);
    expect(
      find.text(
        'أيام الجمعة · نحو 4:38 م · حوالى 8\u00A0د · في الطريق إلى البيت\nتكرّرت في 3 أيام',
      ),
      findsOneWidget,
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('Privacy: every request that left the phone, and delete', (tester) async {
    final repo = FakeRepo(items: day)
      ..sentLog = [
        SentRecord(
          at: DateTime(2026, 12, 18, 15, 36),
          service: 'googleTraffic',
          payload: '33.837,35.541 → 33.846,35.902',
          ok: false,
          fromPlace: 2,
          toPlace: 1,
        ),
        SentRecord(
          at: DateTime(2026, 12, 18, 15, 35),
          service: 'osrm',
          payload: '33.837,35.541 → 33.846,35.902',
          ok: true,
          fromPlace: 2,
          toPlace: 1,
        ),
      ];
    await pump(tester, 'en', repo);
    await tab(tester, 'Privacy');
    expect(find.text('What left your phone'), findsOneWidget);
    final osm = find.text('OpenStreetMap · Campus → Home');
    await tester.scrollUntilVisible(osm, 200);
    expect(
      find.text('Fri 18/12 · 3:35 PM · sent \u206833.837,35.541 → 33.846,35.902\u2069'),
      findsOneWidget,
    );
    expect(
      find.text('Fri 18/12 · 3:36 PM · sent \u206833.837,35.541 → 33.846,35.902\u2069 · failed'),
      findsOneWidget,
    );
    expect(find.textContaining('2 requests in all.'), findsOneWidget);

    final delete = find.text('Delete all trip data');
    await tester.scrollUntilVisible(delete, 200);
    await tester.drag(find.byType(Scrollable).first, const Offset(0, -200));
    await tester.pumpAndSettle();
    await tester.tap(delete);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Delete'));
    await tester.pumpAndSettle();
    expect(repo.deletedAll, isTrue);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Privacy with nothing sent, in Arabic', (tester) async {
    await pump(tester, 'ar', FakeRepo(items: day));
    await tab(tester, 'الخصوصية');
    expect(find.text('ما خرج من هاتفك'), findsOneWidget);
    expect(find.text('لم يخرج شيء من هاتفك.'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Class schedule: added on two days, changed, removed', (tester) async {
    final repo = FakeRepo(items: day);
    await pump(tester, 'en', repo);
    await tester.tap(find.byTooltip('Settings'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Class schedule'));
    await tester.pumpAndSettle();
    expect(find.text('None'), findsOneWidget);
    await tester.tap(find.text('Class schedule'));
    await tester.pumpAndSettle();
    expect(find.text('Remove all classes'), findsNothing);

    await tester.tap(find.text('Add a class'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect(repo.classes, isEmpty, reason: 'no day chosen yet');
    for (final d in ['Mon', 'Wed', 'Thu', 'Thu']) {
      await tester.tap(find.text(d));
    }
    await tester.pumpAndSettle();
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect(
      [for (final c in repo.classes) (c.weekday, c.start, c.end)],
      [(DateTime.monday, 510, 600), (DateTime.wednesday, 510, 600)],
    );
    expect(find.text('Monday'), findsOneWidget);
    expect(find.text('8:30 – 10:00 AM'), findsNWidgets(2));
    expect(find.textContaining('recorded you at two classes'), findsOneWidget);

    // Changing a class moves it to one other day.
    await tester.tap(find.text('8:30 – 10:00 AM').first);
    await tester.pumpAndSettle();

    // The time picker in the app's own colours.
    await tester.tap(find.text('Starts'));
    await tester.pumpAndSettle();
    final picker = TimePickerTheme.of(tester.element(find.byType(TimePickerDialog)));
    const chosen = {WidgetState.selected};
    expect(WidgetStateProperty.resolveAs(picker.hourMinuteColor, chosen), AppColors.ink);
    expect(WidgetStateProperty.resolveAs(picker.dayPeriodColor, chosen), AppColors.ink);
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Tue'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect(find.text('Monday'), findsNothing);
    expect(find.text('Tuesday'), findsOneWidget);

    await tester.tap(find.text('8:30 – 10:00 AM').first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Remove class'));
    await tester.pumpAndSettle();
    expect(repo.classes, hasLength(1));

    repo.campusKnown = true;
    await tester.tap(find.text('Remove all classes'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(repo.classes, hasLength(1));
    await tester.tap(find.text('Remove all classes'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Remove'));
    await tester.pumpAndSettle();
    expect(repo.classes, isEmpty);
    expect(find.text('Remove all classes'), findsNothing);
  });

  testWidgets('Home: when to leave for class, in both languages', (tester) async {
    DateTime at(int h, int m) => DateTime(2027, 1, 4, h, m);
    final repo = FakeRepo(items: day)
      ..running = true
      ..homeState = HomeNow(
        activity: Activity.parked,
        place: 1,
        since: at(0, 0),
        next: NextDrive(
          to: 2,
          usual: at(7, 50),
          leaveAt: at(7, 50),
          due: at(9, 30),
          latest: at(8, 15),
          leg: const Leg(Duration(minutes: 70), Duration(minutes: 5), DriveSource.history),
        ),
        kinds: const {1: PlaceKind.home, 2: PlaceKind.campus},
        schedule: Schedule([
          ClassTime(weekday: DateTime.monday, start: 570, end: 720, since: at(0, 0)),
        ]),
      );
    await pump(tester, 'en', repo);
    expect(find.text('To Campus · class at 9:30 AM'), findsOneWidget);
    expect(find.text('Leave by 8:15 AM'), findsOneWidget);
    expect(find.text('You usually leave at 7:50 AM'), findsOneWidget);
    expect(find.text('${S.duration(const Duration(minutes: 30)).en} before class'), findsOneWidget);

    await tester.pumpWidget(const SizedBox.shrink());
    await pump(tester, 'ar', repo);
    expect(find.text('إلى الجامعة · المحاضرة عند 9:30 ص'), findsOneWidget);
    expect(find.text('انطلق قبل 8:15 ص'), findsOneWidget);
  });

  testWidgets('Settings: suggestions, the goal, permissions, and the language', (tester) async {
    final repo = FakeRepo(items: day);
    await pump(tester, 'en', repo);
    await tester.tap(find.byTooltip('Settings'));
    await tester.pumpAndSettle();
    expect(find.text('No goal'), findsOneWidget);

    await tester.tap(find.byType(AppSwitch).first);
    await tester.pumpAndSettle();
    expect(repo.suggestOn, isFalse);
    expect(find.text('Read suggestions aloud'), findsOneWidget);
    await tester.tap(find.byType(AppSwitch).at(1));
    await tester.pumpAndSettle();
    expect(repo.readAloudFlag, isTrue);
    final student = find.text('I’m a student');
    await tester.ensureVisible(student);
    await tester.pumpAndSettle();
    await tester.tap(find.byType(AppSwitch).at(2));
    await tester.pumpAndSettle();
    expect(repo.studentFlag, isTrue);

    final budget = find.text('Most to spend at a stop');
    await tester.ensureVisible(budget);
    await tester.pumpAndSettle();
    expect(find.text('No limit'), findsOneWidget);
    await tester.tap(budget);
    await tester.pumpAndSettle();
    expect(find.text('about 450,000 L.L.'), findsOneWidget);
    await tester.tap(find.text(r'$5'));
    await tester.pumpAndSettle();
    expect(repo.budgetSet, 5);
    expect(find.text(r'$5'), findsOneWidget);

    final foods = find.text('Food I like');
    await tester.ensureVisible(foods);
    await tester.pumpAndSettle();
    expect(find.text('Any'), findsOneWidget);
    await tester.tap(foods);
    await tester.pumpAndSettle();
    for (final f in ['Pizza', 'Burgers', 'Seafood', 'Seafood']) {
      await tester.tap(find.text(f));
      await tester.pumpAndSettle();
    }
    expect(repo.foodsSet, {Food.pizza, Food.burgers});
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(find.text('2 kinds'), findsOneWidget);

    final notifications = find.text('Notifications');
    await tester.ensureVisible(notifications);
    await tester.pumpAndSettle();
    expect(find.text('Allowed'), findsOneWidget, reason: 'location only');
    expect(find.text('Not allowed'), findsOneWidget);
    expect(find.text('Restricted'), findsOneWidget);
    await tester.tap(notifications);
    await tester.pumpAndSettle();
    expect(repo.granted, contains(Perm.notifications));
    expect(find.text('Allowed'), findsNWidgets(2));

    await tester.ensureVisible(find.text('Language'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Language'));
    await tester.pumpAndSettle();
    expect(find.text('اللغة'), findsOneWidget);
    expect(find.text('العربية'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('First run: what SawAI does, the data, then permissions and recording', (
    tester,
  ) async {
    final repo = FakeRepo(items: day, onboardedFlag: false);
    await pump(tester, 'en', repo);
    expect(find.text('Your road assistant for everyday trips in Lebanon.'), findsOneWidget);
    await tester.tap(find.text('Get started'));
    await tester.pumpAndSettle();
    expect(find.text('How SawAI helps'), findsOneWidget);
    expect(find.text('It speaks when you’re parked'), findsOneWidget);
    await tester.tap(find.text('Continue'));
    await tester.pumpAndSettle();
    expect(find.text('Leaves only if you allow it'), findsOneWidget);
    await tester.tap(find.text('Continue'));
    await tester.pumpAndSettle();
    expect(find.text('Three permissions'), findsOneWidget);
    expect(find.text('Location · Required'), findsOneWidget);

    await tester.tap(find.text('Start recording'));
    await tester.pumpAndSettle();
    expect(repo.running, isTrue);
    expect(repo.onboardedFlag, isTrue);
    expect(find.text('Privacy'), findsOneWidget, reason: 'the tabs are showing');
    expect(tester.takeException(), isNull);
  });

  testWidgets('First run in Arabic, and "Not now" leaves recording off', (tester) async {
    final repo = FakeRepo(items: day, onboardedFlag: false);
    await pump(tester, 'ar', repo);
    expect(find.text('مساعدك على الطريق في رحلاتك اليومية في لبنان.'), findsOneWidget);
    for (final label in ['لنبدأ', 'متابعة', 'متابعة']) {
      await tester.tap(find.text(label));
      await tester.pumpAndSettle();
    }
    expect(find.text('ثلاثة أذونات'), findsOneWidget);
    await tester.tap(find.text('ليس الآن'));
    await tester.pumpAndSettle();
    expect(repo.running, isFalse);
    expect(repo.onboardedFlag, isTrue);
    expect(find.text('التسجيل متوقف'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Ask: examples first, then answers with how SawAI knows and what was sent', (
    tester,
  ) async {
    final repo = FakeRepo(items: day)
      ..answerFor = (q) => q.startsWith('Fuel')
          ? Answer(
              const Bi(
                'One fuel station on your usual road to Home.',
                'على طريقك المعتاد إلى البيت، عدد محطات الوقود: 1.',
              ),
              detail: S.askCatDetail(const Duration(minutes: 5)),
              to: 1,
              ways: [
                onRoad('Total', arriveBy: DateTime(2026, 12, 18, 17, 25), times: 4),
                onRoad(null, offer: studentOffer),
                onRoad('Medco', arriveBy: DateTime(2026, 12, 18, 18, 5), late: true),
              ],
            )
          : Answer(Hush.noPlan.why, detail: S.askQuietRule);
    await pump(tester, 'en', repo);
    await tab(tester, 'Ask');
    expect(find.text('Ask SawAI'), findsOneWidget);
    expect(find.text('How long to campus?'), findsOneWidget);

    await tester.tap(find.text('Why are you quiet?').first);
    await tester.pumpAndSettle();
    expect(repo.asked, ['Why are you quiet?']);
    expect(find.text('You don’t usually leave here around now.'), findsOneWidget);
    expect(find.text('Understood on this phone'), findsOneWidget);

    repo.askOnlineFlag = true;
    await tester.enterText(find.byType(TextField), 'Fuel on the way?');
    await tester.testTextInput.receiveAction(TextInputAction.send);
    await tester.pumpAndSettle();
    expect(find.text('One fuel station on your usual road to Home.'), findsOneWidget);
    expect(find.text('Total'), findsOneWidget);
    expect(
      find.text('adds about 6\u00A0min · Home by 5:25 PM\nYou’ve stopped here 4 times'),
      findsOneWidget,
    );
    expect(find.text('Bean Corner'), findsOneWidget, reason: 'the map has no name for it');
    expect(find.text('adds about 6\u00A0min\n15% off any coffee (Students)'), findsOneWidget);
    expect(
      find.text('adds about 6\u00A0min · Home by 6:05 PM · too late for your plan'),
      findsOneWidget,
    );
    expect(find.text('Sent as: \u2068redacted: Fuel on the way?\u2069'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Ask in Arabic reads right to left', (tester) async {
    await pump(tester, 'ar', FakeRepo(items: day));
    await tab(tester, 'اسأل');
    expect(find.text('اسأل SawAI'), findsOneWidget);
    await tester.tap(find.text('لماذا أنت صامت؟').first);
    await tester.pumpAndSettle();
    expect(find.text('نعم.'), findsOneWidget);
    expect(find.text('فُهم على هذا الهاتف'), findsOneWidget);
    expect(Directionality.of(tester.element(find.text('نعم.'))), TextDirection.rtl);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Offers: off until allowed, then the ones near the driver', (tester) async {
    final repo = FakeRepo(items: day)
      ..offerMatches = [
        OfferMatch(
          const Offer(
            id: 'a',
            business: Bi('Furn Layla', 'فرن ليلى'),
            headline: Bi('Free tea with any manousheh', 'شاي مجاني مع كل منقوشة'),
            lat: 0,
            lng: 0,
            category: Category.bakery,
            sample: true,
          ),
          way: const OnTheWay(
            Poi(id: 1, category: Category.bakery, lat: 0, lng: 0),
            offM: 80,
            alongM: 30000,
            added: Duration(minutes: 6),
          ),
          toPlace: 1,
        ),
        OfferMatch(
          Offer(
            id: 'b',
            business: const Bi('Bean Corner', 'بين كورنر'),
            headline: const Bi('15% off any coffee', 'خصم 15% على كل أنواع القهوة'),
            lat: 0,
            lng: 0,
            category: Category.cafe,
            eligibility: Eligibility.students,
            until: DateTime(2027, 6, 30),
            verified: true,
            sample: true,
          ),
          atPlace: 2,
        ),
      ];
    await pump(tester, 'en', repo);
    await tab(tester, 'Offers');
    expect(find.text('Offers are off'), findsOneWidget);
    await tester.tap(find.text('Turn on'));
    await tester.pumpAndSettle();
    expect(repo.downloads, isTrue);
    expect(repo.downloadsRun, 1);
    expect(find.text('Sample offers for testing, not real deals.'), findsOneWidget);
    expect(find.text('Furn Layla'), findsOneWidget);
    expect(find.text('On your way to Home · adds about 6\u00A0min'), findsOneWidget);
    expect(find.text('Not verified yet'), findsOneWidget);
    expect(find.text('Near Campus'), findsOneWidget);
    expect(find.text('Students · until 30/6'), findsOneWidget);
    expect(find.text('3 more elsewhere in Lebanon.'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Prices: what fits, what is too much, and what isn’t known', (tester) async {
    Offer meal(double price, String headline) => Offer(
      id: headline,
      business: const Bi.same('Zahle Fresh'),
      headline: Bi.same(headline),
      lat: 0,
      lng: 0,
      category: Category.food,
      price: price,
      verified: true,
    );
    final repo = FakeRepo(items: day)
      ..downloads = true
      ..budgetSet = 5
      ..offerMatches = [
        OfferMatch(meal(3, 'Student combo'), atPlace: 2),
        OfferMatch(meal(8, r'Mixed grill for $8'), atPlace: 2),
      ]
      ..answerFor = (_) => Answer(
        const Bi.same('Two places.'),
        priceAsked: true,
        ways: [
          onRoad('Zahle Fresh', offer: meal(3, 'Student combo')),
          onRoad('Grill'),
        ],
      );
    await pump(tester, 'en', repo);
    await tab(tester, 'Offers');
    expect(find.text(r'Student combo, $3'), findsOneWidget);
    expect(find.text(r'Mixed grill for $8'), findsOneWidget, reason: 'the price once');
    expect(find.text(r'Everyone · over your $5 budget'), findsOneWidget);
    expect(find.text('Everyone'), findsOneWidget);

    await tab(tester, 'Ask');
    await tester.enterText(find.byType(TextField), r'Lunch under $5?');
    await tester.testTextInput.receiveAction(TextInputAction.send);
    await tester.pumpAndSettle();
    expect(find.text('adds about 6\u00A0min\nStudent combo, \$3'), findsOneWidget);
    expect(find.text('adds about 6\u00A0min · price not known'), findsOneWidget);
  });

  testWidgets('Budget and food in Arabic, with text at twice the size', (tester) async {
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    final repo = FakeRepo(items: day);
    await pump(tester, 'ar', repo);
    await tester.tap(find.byTooltip('الإعدادات'));
    await tester.pumpAndSettle();
    for (final (row, inside) in [
      ('أقصى ما تنفقه في توقف', 'بلا حد'),
      ('الطعام الذي أفضّله', 'طعام لبناني'),
    ]) {
      await tester.scrollUntilVisible(find.text(row), 200);
      await tester.ensureVisible(find.text(row));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull, reason: 'Settings, down to $row');
      await tester.tap(find.text(row));
      await tester.pumpAndSettle();
      expect(find.text(inside), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.tap(find.byTooltip('رجوع'));
      await tester.pumpAndSettle();
    }
    expect(repo.budgetSet, isNull);
  });

  testWidgets('Private mode overrides the other switches, which come back after', (tester) async {
    final repo = FakeRepo(items: day)
      ..online = true
      ..downloads = true;
    await pump(tester, 'en', repo);
    await tab(tester, 'Privacy');
    AppSwitch of(String label) =>
        tester.widget(find.byWidgetPredicate((w) => w is AppSwitch && w.semanticLabel == label));
    const note =
        'Private mode is on, so these stay off. Your choices come back when you turn it off.';
    expect(of('Compare with online maps').value, isTrue);
    expect(find.text(note), findsNothing);

    Future<void> toggle() async {
      final s = find.byWidgetPredicate((w) => w is AppSwitch && w.semanticLabel == 'Private mode');
      await tester.ensureVisible(s);
      await tester.pumpAndSettle();
      await tester.tap(s);
      await tester.pumpAndSettle();
    }

    await toggle();
    expect(repo.privateFlag, isTrue);
    expect(find.text(note), findsOneWidget);
    for (final label in [
      'Compare with online maps',
      'Understand questions online',
      'Download offers and places',
    ]) {
      expect(of(label).value, isFalse, reason: label);
      expect(of(label).onChanged, isNull, reason: label);
    }
    expect((repo.online, repo.downloads), (true, true), reason: 'the choices are kept');

    await toggle();
    expect(repo.privateFlag, isFalse);
    expect(of('Compare with online maps').value, isTrue);
    expect(of('Download offers and places').value, isTrue);
    expect(tester.takeException(), isNull);
  });

  group('Phone use, in Privacy', () {
    final toggle = find.byWidgetPredicate(
      (w) => w is AppSwitch && w.semanticLabel == 'Notice when I open a map',
    );
    const denied = 'Android hasn’t allowed it yet, so this isn’t working.';
    Future<void> tap(WidgetTester tester, Finder f) async {
      await tester.ensureVisible(f);
      await tester.pumpAndSettle();
      await tester.tap(f);
      await tester.pumpAndSettle();
    }

    /// Back from Android's settings.
    Future<void> comeBack(WidgetTester tester) async {
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pumpAndSettle();
    }

    testWidgets('off at first; says what Android will show, then opens it', (tester) async {
      final repo = FakeRepo(items: day);
      await pump(tester, 'en', repo);
      await tab(tester, 'Privacy');
      expect(tester.widget<AppSwitch>(toggle).value, isFalse);
      expect(find.text(denied), findsNothing);

      await tap(tester, toggle);
      expect(find.textContaining('all apps at once'), findsOneWidget);
      await tap(tester, find.text('Cancel'));
      expect((repo.phoneUseFlag, repo.usageSettings), (false, 0));

      await tap(tester, toggle);
      await tap(tester, find.text('Open Settings'));
      expect((repo.phoneUseFlag, repo.usageSettings), (true, 1));

      // Came back without allowing it.
      await comeBack(tester);
      expect(find.text(denied), findsOneWidget);
      await tap(tester, find.text('App info'));
      expect(repo.appSettings, 1);
      await tap(tester, find.text('Open Settings'));
      expect(repo.usageSettings, 2);

      // Allowed now.
      repo.access = PhoneUseAccess.allowed;
      await comeBack(tester);
      expect(find.text(denied), findsNothing);
      expect(tester.widget<AppSwitch>(toggle).value, isTrue);

      await tap(tester, toggle);
      expect(repo.phoneUseFlag, isFalse);
      expect(tester.takeException(), isNull);
    });

    testWidgets('allowed already: one tap', (tester) async {
      final repo = FakeRepo(items: day)..access = PhoneUseAccess.allowed;
      await pump(tester, 'ar', repo);
      await tab(tester, 'الخصوصية');
      final s = find.byWidgetPredicate(
        (w) => w is AppSwitch && w.semanticLabel == 'ملاحظة فتحي للخريطة',
      );
      await tap(tester, s);
      expect((repo.phoneUseFlag, repo.usageSettings), (true, 0));
      expect(tester.takeException(), isNull);
    });

    testWidgets('not on iPhones', (tester) async {
      await pump(tester, 'en', FakeRepo(items: day)..access = PhoneUseAccess.none);
      await tab(tester, 'Privacy');
      expect(find.text('Phone use'), findsNothing);
      expect(toggle, findsNothing);
    });
  });

  testWidgets('In private mode, Offers doesn’t offer to download', (tester) async {
    final repo = FakeRepo(items: day)..privateFlag = true;
    await pump(tester, 'en', repo);
    await tab(tester, 'Offers');
    expect(find.text('Offers are off'), findsOneWidget);
    expect(
      find.text('Off while private mode is on. You can change that in Privacy.'),
      findsOneWidget,
    );
    expect(find.text('Turn on'), findsNothing);

    // Turned on earlier, but never downloaded.
    repo.downloads = true;
    await tab(tester, 'Home');
    await tab(tester, 'Offers');
    await tester.drag(find.byType(ListView).last, const Offset(0, 400));
    await tester.pumpAndSettle();
    expect(repo.downloadsRun, 0);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Offers without a server say so, and Privacy shows server requests', (tester) async {
    final repo = FakeRepo(items: day)
      ..server = false
      ..sentLog = [
        SentRecord(
          at: DateTime(2026, 12, 18, 15, 40),
          service: SawaiServer.askService,
          payload: 'Can I stop at P1 and still be home by T1?',
          ok: true,
        ),
        SentRecord(
          at: DateTime(2026, 12, 18, 9),
          service: SawaiServer.listService,
          payload: 'pois/pharmacy',
          ok: true,
        ),
      ];
    await pump(tester, 'en', repo);
    await tab(tester, 'Offers');
    expect(find.text('This build has no SawAI server set, so these stay off.'), findsOneWidget);
    expect(find.text('Turn on'), findsNothing);

    await tab(tester, 'Privacy');
    expect(find.text('Understand questions online'), findsOneWidget);
    expect(find.text('Download offers and places'), findsOneWidget);
    final ask = find.text('SawAI server · question');
    await tester.scrollUntilVisible(ask, 200);
    expect(
      find.text('Fri 18/12 · 3:40 PM · sent \u2068Can I stop at P1 and still be home by T1?\u2069'),
      findsOneWidget,
    );
    expect(
      find.text('Fri 18/12 · 9:00 AM · sent nothing about you · downloaded pharmacies'),
      findsOneWidget,
    );
    expect(tester.takeException(), isNull);
  });

  /// Opens a row of the Learned tab, such as Drive times or Suggestions.
  Future<void> openDriveTimes(WidgetTester tester, String label) async {
    final arabic = RegExp('[\u0600-\u06FF]').hasMatch(label);
    await tab(tester, arabic ? 'ما تعلّمه' : 'Learned');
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

  testWidgets('Drive times in private mode: the comparison can’t be turned on here', (
    tester,
  ) async {
    final repo = FakeRepo(items: day)..privateFlag = true;
    await pump(tester, 'en', repo);
    await openDriveTimes(tester, 'Drive times');
    expect(find.text('Off. Turn on the comparison below.'), findsNothing);
    expect(find.text('Off while private mode is on.'), findsOneWidget);

    final toggle = find.byType(AppSwitch);
    await tester.scrollUntilVisible(toggle, 200);
    expect(tester.widget<AppSwitch>(toggle).value, isFalse);
    expect(
      find.text('Off while private mode is on. You can change that in Privacy.'),
      findsOneWidget,
    );
    await tester.tap(toggle);
    await tester.pumpAndSettle();
    expect((repo.online, repo.fetches), (false, 0), reason: 'the tap did nothing');
    expect(tester.takeException(), isNull);
  });

  testWidgets('Private mode keeps the comparisons made before it, and asks for no more', (
    tester,
  ) async {
    final repo = FakeRepo(items: day)
      ..online = true
      ..privateFlag = true;
    await pump(tester, 'en', repo);
    await openDriveTimes(tester, 'Drive times');
    expect(
      find.text(
        'Typically off by 32\u00A0min · usually 32\u00A0min too short\nCompared on 3 drives',
      ),
      findsOneWidget,
    );
    final toggle = find.byType(AppSwitch);
    await tester.scrollUntilVisible(toggle, 200);
    expect(tester.widget<AppSwitch>(toggle).value, isFalse);
    expect((repo.online, repo.fetches), (true, 0));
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

  final stories = AddedStop(anyCafe(), const LatLng(33.9, 35.57));

  /// What the recording service sends once the car moves, or has stopped.
  Future<void> moves(WidgetTester tester, FakeRepo repo, DateTime? since) async {
    repo
      ..driving = since
      ..send({'suggestion': 0});
    await tester.pumpAndSettle();
  }

  testWidgets('An added stop: the way there in their own map app', (tester) async {
    final repo = FakeRepo(items: day)
      ..running = true
      ..homeState = const HomeNow(activity: Activity.waiting, hush: Hush.noPlan)
      ..added = stories;
    await pump(tester, 'en', repo);
    expect(find.text('Your stop: Café Younes'), findsOneWidget);
    expect(find.text('Home by 5:10 PM with this stop.'), findsOneWidget);
    expect(find.text('Nothing to say right now'), findsNothing);
    await tester.tap(find.text('Directions'));
    await tester.pumpAndSettle();
    expect(repo.directions, [(33.9, 35.57)]);

    repo.hasMapApp = false;
    await tester.tap(find.text('Directions'));
    await tester.pumpAndSettle();
    expect(find.text('No app on this phone can show the way there.'), findsOneWidget);

    await tester.tap(find.text('I’m not stopping'));
    await tester.pumpAndSettle();
    expect(repo.answered, [(9, SuggestionResponse.straight)]);
    expect(find.text('Your stop: Café Younes'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('In private mode, directions ask first', (tester) async {
    final repo = FakeRepo(items: day)
      ..running = true
      ..privateFlag = true
      ..added = stories;
    await pump(tester, 'en', repo);
    await tester.tap(find.text('Directions'));
    await tester.pumpAndSettle();
    expect(find.textContaining('SawAI itself sends nothing.'), findsOneWidget);
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(repo.directions, isEmpty);
    await tester.tap(find.text('Directions'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Open the map'));
    await tester.pumpAndSettle();
    expect(repo.directions, hasLength(1));
  });

  testWidgets('Opened from “Directions” on the notification', (tester) async {
    final repo = FakeRepo(items: day)
      ..running = true
      ..directionsAsked = true
      ..added = stories;
    await pump(tester, 'en', repo);
    expect(repo.directions, hasLength(1));
    // Nothing to show once the stop is made.
    final late = FakeRepo(items: day)..directionsAsked = true;
    await pump(tester, 'en', late);
    expect(late.directions, isEmpty);
  });

  testWidgets('While somebody drives, the app waits', (tester) async {
    final repo = FakeRepo(items: day)
      ..running = true
      ..cards = SuggestionCards(ask: fridayPharmacy(response: SuggestionResponse.add))
      ..added = stories;
    await pump(tester, 'en', repo);
    // Even with something else open.
    await tester.tap(find.byTooltip('Settings'));
    await tester.pumpAndSettle();
    final left = DateTime(2026, 12, 18, 15, 36);
    await moves(tester, repo, left);
    expect(find.byType(DrivingScreen), findsOneWidget);
    expect(find.text('Your stop: Café Younes'), findsOneWidget);
    expect(find.text('Home by 5:10 PM with this stop.'), findsOneWidget);
    for (final gone in ['Ask', 'Settings', 'Directions', 'Yes']) {
      expect(find.text(gone), findsNothing, reason: gone);
    }
    expect(find.byType(TextField), findsNothing);

    await tester.tap(find.text('Read aloud'));
    await tester.pumpAndSettle();
    expect(repo.spoken.single.$1, 'Your stop: Café Younes. Home by 5:10 PM with this stop.');

    // Parked: what was open is still there.
    await moves(tester, repo, null);
    expect(find.byType(DrivingScreen), findsNothing);
    expect(find.text('Settings'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('A passenger says so once a drive', (tester) async {
    final repo = FakeRepo(items: day)..running = true;
    await pump(tester, 'en', repo);
    final left = DateTime(2026, 12, 18, 15, 36);
    await moves(tester, repo, left);
    expect(find.text('On the move'), findsOneWidget);
    await tester.tap(find.text('I’m not driving'));
    await tester.pumpAndSettle();
    expect(find.byType(DrivingScreen), findsNothing);
    await moves(tester, repo, left);
    expect(find.byType(DrivingScreen), findsNothing, reason: 'the same drive');
    await tab(tester, 'Ask');
    expect(find.byType(TextField), findsOneWidget);
    await moves(tester, repo, null);
    await moves(tester, repo, DateTime(2026, 12, 18, 18));
    expect(find.byType(DrivingScreen), findsOneWidget, reason: 'the next one');
  });

  testWidgets('While driving, in Arabic and with large text', (tester) async {
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    final repo = FakeRepo(items: day)
      ..running = true
      ..added = stories;
    await pump(tester, 'ar', repo);
    await moves(tester, repo, DateTime(2026, 12, 18, 15, 36));
    expect(find.text('توقفك: مقهى يونس'), findsOneWidget);
    expect(find.text('البيت قبل 5:10 م مع هذا التوقف.'), findsOneWidget);
    await tester.ensureVisible(find.text('لست أنا من يقود'));
    expect(tester.takeException(), isNull);
  });

  testWidgets('Ask: directions to a shop on the way, not to a sample', (tester) async {
    final repo = FakeRepo(items: day)
      ..answerFor = (_) => Answer(
        const Bi('Two.', 'اثنان.'),
        ways: [onRoad('Total')],
        offers: const [
          OfferMatch(studentOffer, atPlace: 2),
          OfferMatch(
            Offer(
              id: 's',
              business: Bi('Made up', 'خيالي'),
              headline: Bi('x', 'x'),
              lat: 0,
              lng: 0,
              sample: true,
            ),
            atPlace: 2,
          ),
        ],
      );
    await pump(tester, 'en', repo);
    await tab(tester, 'Ask');
    await tester.tap(find.text('Why are you quiet?').first);
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Directions to Total'));
    await tester.pumpAndSettle();
    expect(repo.directions, hasLength(1));
    expect(find.byTooltip('Directions to Bean Corner'), findsOneWidget);
    expect(find.byTooltip('Directions to Made up'), findsNothing);
  });

  testWidgets('Privacy lists what the map app got', (tester) async {
    final repo = FakeRepo(items: day)
      ..sentLog = [
        SentRecord(
          at: DateTime(2026, 12, 18, 15, 35),
          service: mapAppService,
          payload: '33.90025,35.57318',
          ok: true,
        ),
      ];
    await pump(tester, 'en', repo);
    await tab(tester, 'Privacy');
    await tester.scrollUntilVisible(find.text('Your map app'), 200);
    expect(find.text('Fri 18/12 · 3:35 PM · got \u206833.90025,35.57318\u2069'), findsOneWidget);
  });

  testWidgets('Study mode: a code, routines checked, and the report shared as shown', (
    tester,
  ) async {
    final repo = FakeRepo(items: day);
    await pump(tester, 'en', repo);
    await tester.tap(find.byTooltip('Settings'));
    await tester.pumpAndSettle();
    final row = find.text('Study mode');
    await tester.ensureVisible(row);
    await tester.pumpAndSettle();
    expect(find.text('Off'), findsOneWidget);
    await tester.tap(row);
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(TextField), 'p3');
    await tester.tap(find.text('Turn on study mode'));
    await tester.pumpAndSettle();
    expect(find.text('Use the code you were given, like P03.'), findsOneWidget);
    expect(repo.study, isNull);
    await tester.enterText(find.byType(TextField), 'p03');
    await tester.tap(find.text('Turn on study mode'));
    await tester.pumpAndSettle();
    expect(repo.study, 'P03');
    expect(find.text('On, as P03'), findsOneWidget);

    await tester.tap(find.text('Make my study report'));
    await tester.pumpAndSettle();
    expect(find.text('Are these your routines?'), findsOneWidget);
    expect(
      find.text('\u2068P03\u2069 · 35 days · 0 drives · 0 suggestions · 1 question'),
      findsOneWidget,
    );
    await tester.tap(find.text('Right').first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Wrong').last);
    await tester.pumpAndSettle();
    final include = find.text('Include my questions');
    await tester.ensureVisible(include);
    await tester.pumpAndSettle();
    await tester.tap(
      find.descendant(
        of: find.ancestor(of: include, matching: find.byType(ListRow)),
        matching: find.byType(AppSwitch),
      ),
    );
    await tester.pumpAndSettle();
    final share = find.text('Share report');
    await tester.ensureVisible(share);
    await tester.pumpAndSettle();
    expect(
      find.textContaining('"routinesRight": 1'),
      findsOneWidget,
      reason: 'shown before sharing',
    );
    await tester.tap(share);
    await tester.pumpAndSettle();
    final shared = jsonDecode(repo.sharedReport!) as Map<String, Object?>;
    expect(shared['participant'], 'P03');
    expect(shared['learning'], containsPair('routinesRight', 1));
    expect(shared['learning'], containsPair('routinesWrong', 1));
    expect(shared['ask'], containsPair('questionsIncluded', true));
    expect(repo.sharedReport, contains('Can I stop at P1 and still be home by T1?'));
    expect(tester.takeException(), isNull);
  });

  testWidgets('The study report in Arabic', (tester) async {
    final repo = FakeRepo(items: day)..study = 'P02';
    await pump(tester, 'ar', repo);
    await tester.tap(find.byTooltip('الإعدادات'));
    await tester.pumpAndSettle();
    final row = find.text('وضع الدراسة');
    await tester.ensureVisible(row);
    await tester.pumpAndSettle();
    expect(find.text('مفعّل، بالرمز P02'), findsOneWidget);
    await tester.tap(row);
    await tester.pumpAndSettle();
    await tester.tap(find.text('إعداد تقرير الدراسة'));
    await tester.pumpAndSettle();
    expect(find.text('هل هذه عاداتك؟'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('In study mode, Ask asks whether the answer helped', (tester) async {
    final repo = FakeRepo(items: day)..study = 'P01';
    await pump(tester, 'en', repo);
    await tab(tester, 'Ask');
    await tester.tap(find.text('Why are you quiet?').first);
    await tester.pumpAndSettle();
    expect(find.text('Did this answer your question?'), findsOneWidget);
    await tester.tap(find.text('No'));
    await tester.pumpAndSettle();
    expect(repo.askRatings, [(1, false)]);
    expect(find.text('Noted. Thank you.'), findsOneWidget);
    expect(find.text('Did this answer your question?'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Read aloud: the suggestion and Ask answers, on tap', (tester) async {
    final repo = FakeRepo(items: day)..cards = SuggestionCards(active: fridayPharmacy());
    await pump(tester, 'en', repo);
    expect(repo.spoken, isEmpty, reason: 'reading on its own is off');
    await tester.tap(find.byTooltip('Read aloud'));
    await tester.pumpAndSettle();
    expect(repo.spoken, [
      ('Place 3 on your way. You can stop at Place 3 and still be home by 5:10 PM.', false),
    ]);

    await tab(tester, 'Ask');
    await tester.tap(find.text('Why are you quiet?').first);
    await tester.pumpAndSettle();
    repo.voiceAvailable = false;
    await tester.tap(
      find.descendant(of: find.byType(AskScreen), matching: find.byTooltip('Read aloud')),
    );
    await tester.pumpAndSettle();
    expect(repo.spoken.last, ('Yes.', false));
    expect(find.textContaining('This phone has no voice for this language.'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('With the setting on, a new suggestion is read aloud once, in Arabic too', (
    tester,
  ) async {
    final repo = FakeRepo(items: day)
      ..readAloudFlag = true
      ..cards = SuggestionCards(active: fridayPharmacy());
    await pump(tester, 'ar', repo);
    expect(repo.spoken, [
      ('مكان 3 على طريقك. يمكنك التوقف عند مكان 3 والوصول إلى البيت قبل 5:10 م.', true),
    ]);
    await tab(tester, 'ما تعلّمه');
    await tab(tester, 'الرئيسية');
    expect(repo.spoken, hasLength(1));
    expect(tester.takeException(), isNull);
  });

  testWidgets('A deferred suggestion waits on Home: it says why, and isn\'t read aloud', (
    tester,
  ) async {
    final repo = FakeRepo(items: day)
      ..readAloudFlag = true
      ..cards = SuggestionCards(active: fridayPharmacy(held: true));
    await pump(tester, 'en', repo);
    expect(find.text('Place 3 on your way'), findsOneWidget);
    expect(
      find.text('No notification for this one: you don’t make this stop every time.'),
      findsOneWidget,
    );
    expect(repo.spoken, isEmpty);
    await tester.ensureVisible(find.text('Go straight home'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Go straight home'));
    await tester.pumpAndSettle();
    expect(repo.answered, [(8, SuggestionResponse.straight)]);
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
    expect(find.textContaining('waits on Home without a notification'), findsOneWidget);
    expect(find.text('Replayed on 35 days: 2 suggestions.'), findsOneWidget);
    expect(
      find.text('You made the stop 2 times and arrived by the promised time 2 times.'),
      findsOneWidget,
    );
    expect(find.text('Trip time with the stop was typically off by 3\u00A0min.'), findsOneWidget);
    expect(find.text('Waited on Home without a notification: 1'), findsOneWidget);
    expect(find.text('Stayed quiet, you rarely made the stop lately: 2'), findsOneWidget);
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
