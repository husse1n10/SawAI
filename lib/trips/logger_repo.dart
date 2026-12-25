import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart' show kReleaseMode;
import 'package:flutter_foreground_task/flutter_foreground_task.dart';
import 'package:geolocator/geolocator.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

import '../ask/answer.dart';
import '../ask/local_parser.dart';
import '../ask/question.dart';
import '../ask/redact.dart';
import '../ask/server.dart';
import '../drive/compare.dart';
import '../drive/estimator.dart';
import '../drive/google_routes.dart';
import '../drive/route_time.dart';
import '../home/now.dart' as home;
import '../home/other_stop.dart';
import '../home/views.dart';
import '../learn/learned.dart';
import '../learn/places.dart';
import '../learn/schedule.dart';
import '../learn/shop_habits.dart';
import '../privacy/gate.dart';
import '../privacy/sent.dart';
import '../privacy/shared_files.dart';
import '../stops/offers.dart';
import '../stops/poi.dart';
import '../stops/prefs.dart';
import '../stops/roads.dart';
import '../study/battery.dart';
import '../study/recording.dart';
import '../study/records.dart';
import '../study/report.dart';
import '../suggest/added.dart';
import '../suggest/need.dart';
import '../suggest/record.dart';
import '../suggest/replay.dart';
import '../suggest/views.dart';
import '../voice/voice.dart';
import 'directions.dart' as directions;
import 'logger_service.dart';
import 'phone_use.dart' as usage;
import 'phone_use.dart' show PhoneUseAccess;
import 'recording_guard.dart' as guard;
import 'store.dart';

enum StartResult { ok, locationOff, denied, failed }

/// Everything the screens read and change. Tests pass a fake.
class LoggerRepo {
  Future<bool> isRunning() => LoggerControl.isRunning;

  /// Where the driver is, the next or current drive, why SawAI is quiet,
  /// any suggestion, and today's stops.
  Future<HomeView> homeView() async {
    final now = DateTime.now();
    final store = await TripStore.open();
    // Recording is off, so nothing is "still here".
    if (!await isRunning()) await store.closeOpenStays();
    final data = await store.learnData();
    final learned = Learned.from(data, now);
    final past = await store.suggestions(since: now.subtract(needLookback));
    final homeNow = await _homeNow(store, data, learned, past, now);
    final cards = SuggestionCards.at(now, past);
    return HomeView(
      now: homeNow,
      learned: learned,
      cards: cards,
      other: await _otherStop(store, data, learned, homeNow, cards.active, now),
      added: addedStop(now, past, data),
      timeline: await store.timeline(_midnight()),
      readAloud: await readAloud(),
    );
  }

  /// Since when somebody has been driving, or null. The app waits meanwhile.
  Future<DateTime?> drivingSince() async =>
      await isRunning() ? (await TripStore.open()).drivingSince(DateTime.now()) : null;

  /// Opens the driver's own map app with the way to [at], which is all it gets.
  /// Kept with what left the phone. False when no app can show it.
  Future<bool> openDirections(LatLng at) async {
    if (!await directions.openMapApp(at)) return false;
    await (await TripStore.open()).logSent(
      SentRecord(
        at: DateTime.now(),
        service: mapAppService,
        payload: '${at.lat.toStringAsFixed(5)},${at.lng.toStringAsFixed(5)}',
        ok: true,
      ),
    );
    return true;
  }

  /// The app was opened from "Directions" on a notification. True once.
  Future<bool> takeDirectionsRequest() => directions.takeDirectionsRequest();

  /// Reads the lists only when there is a stop to compare with.
  Future<OtherStop?> _otherStop(
    TripStore store,
    LearnData data,
    Learned learned,
    home.HomeNow homeNow,
    SuggestionRecord? active,
    DateTime now,
  ) async {
    if (active == null && homeNow.late == null) return null;
    final pois = await store.shops();
    if (pois.isEmpty) return null;
    return otherStop(
      active: active,
      home: homeNow,
      data: data,
      learned: learned,
      estimates: await store.estimates(),
      pois: pois,
      paths: await _paths(
        store,
        data,
        learned,
        active?.at ?? homeNow.place,
        to: active?.dest ?? homeNow.late?.dest,
      ),
      offers: await store.offers(),
      now: now,
      prefs: await stopPrefs(),
    );
  }

  Future<home.HomeNow> _homeNow(
    TripStore store,
    LearnData data,
    Learned learned,
    List<SuggestionRecord> past,
    DateTime now,
  ) async {
    final estimates = await store.estimates(), goal = await homeBy();
    final homeNow = home.homeNow(
      now: now,
      running: await isRunning(),
      data: data,
      learned: learned,
      estimates: estimates,
      homeBy: goal,
      past: past,
      departure: await store.departure(),
      suggestionsOn: await suggestionsOn(),
      unsure: await store.locationUnsure(),
    );
    final toName = homeNow.toName;
    if (toName == null) return homeNow;
    final named = await store.nameShop(
      toName,
      data: data,
      learned: learned,
      estimates: estimates,
      now: now,
      homeBy: goal,
      prefs: await stopPrefs(),
    );
    return named == null ? homeNow.noShop() : homeNow;
  }

  /// Answers a question from the data on the phone. With online
  /// understanding on, only the redacted question goes to the server, which
  /// says what kind of question it is; the answer is still worked out here.
  Future<AskReply> ask(String text, {required bool arabic}) async {
    final watch = Stopwatch()..start();
    final now = DateTime.now();
    final midnight = _midnight();
    final store = await TripStore.open();
    final data = await store.learnData();
    final learned = Learned.from(data, now);
    final past = await store.suggestions(since: now.subtract(needLookback));
    final homeNow = await _homeNow(store, data, learned, past, now);

    final r = redact(text, learned, now);
    Map<String, Object?>? parsed;
    String? sent;
    var source = AskSource.local;
    final server = _server;
    final private = await privateMode();
    if (server != null && !private && await askOnline()) {
      parsed = await server.parse(r, lang: arabic ? 'ar' : 'en');
      sent = r.text;
      source = parsed == null ? AskSource.fallback : AskSource.online;
    }
    parsed ??= parseLocally(r, now: now);
    final question = resolve(parsed, r, learned);

    final here = homeNow.place;
    final answered = answer(
      question,
      AskContext(
        now: now,
        home: homeNow,
        learned: learned,
        data: data,
        estimates: await store.estimates(),
        homeBy: await homeBy(),
        timeline: await store.timeline(midnight),
        sentToday: await store.sentCount(since: midnight),
        sentTotal: await store.sentCount(),
        pois: await store.shops(),
        paths: await _paths(store, data, learned, here ?? homeNow.drive?.from, to: question.to),
        offers: await store.offers(),
        downloads: await downloadsOn(),
        privateMode: private,
        position: homeNow.activity == home.Activity.moving ? await store.lastPosition() : null,
        prefs: await stopPrefs(),
      ),
    );
    watch.stop();
    // In study mode, the redacted question, how it was understood, and how
    // long the driver waited.
    final askId = await studyCode() == null
        ? null
        : await store.logAsk(
            AskRecord(
              at: now,
              redacted: r.text,
              ask: question.ask.name,
              source: source,
              took: watch.elapsed,
            ),
          );
    return AskReply(answered, askId: askId, learned: learned, sent: sent);
  }

  /// "Did this answer your question?", in study mode.
  Future<void> rateAnswer(int askId, {required bool helped}) async =>
      (await TripStore.open()).rateAsk(askId, helped: helped);

  // ── Study ───────────────────────────────────────────────────────────

  /// The participant code, or null when not taking part in the study.
  Future<String?> studyCode() => FlutterForegroundTask.getData<String>(key: LoggerMsg.studyKey);

  Future<void> setStudyCode(String? code) => code == null
      ? FlutterForegroundTask.removeData(key: LoggerMsg.studyKey)
      : FlutterForegroundTask.saveData(key: LoggerMsg.studyKey, value: code);

  /// Everything the study report is made from. Only what the participant
  /// shares leaves the phone.
  Future<StudyDraft> studyDraft() async {
    final now = DateTime.now();
    final store = await TripStore.open();
    final data = await store.learnData();
    final estimates = await store.estimates();
    final goal = await homeBy();
    final suggestions = await store.suggestions();
    final sessions = await store.sessions();
    return StudyDraft(
      participant: await studyCode() ?? '',
      platform: Platform.operatingSystem,
      made: now,
      battery: batteryUse(await store.battery(), sessions),
      recording: recordingStats(
        sessions,
        await store.fixTimes(),
        running: await isRunning(),
        now: now,
      ),
      data: data,
      learned: Learned.from(data, now),
      comparison: DriveComparison.from(data.trips, estimates),
      suggestions: suggestions,
      replay: replay(data, estimates, homeBy: goal, past: suggestions),
      asks: await store.asks(),
      sent: await store.sent(limit: null),
      settings: {
        'suggestions': await suggestionsOn(),
        'homeBy': goal != null,
        'schedule': !data.schedule.isEmpty,
        'onlineEstimates': await onlineEstimates(),
        'askOnline': await askOnline(),
        'downloads': await downloadsOn(),
        'privateMode': await privateMode(),
        'phoneUse': await phoneUse() && await phoneUseAccess() == PhoneUseAccess.allowed,
        'readAloud': await readAloud(),
        'budget': (await stopPrefs()).budget != null,
        'foods': (await stopPrefs()).foods.isNotEmpty,
      },
    );
  }

  /// Opens the share sheet with the report the participant reviewed.
  Future<void> shareStudyReport(String json, String participant) async {
    final dir = Directory('${(await getTemporaryDirectory()).path}/$exportFolder');
    await dir.create(recursive: true);
    final file = File('${dir.path}/sawai_study_$participant.json');
    await file.writeAsString(json);
    await _share(
      ShareParams(
        files: [XFile(file.path, mimeType: 'application/json')],
        subject: 'SawAI study report $participant',
      ),
    );
  }

  /// Offers near the driver's places and drives, from the downloaded list.
  Future<OffersView> offersView() async {
    final now = DateTime.now();
    final store = await TripStore.open();
    final data = await store.learnData();
    final learned = Learned.from(data, now);
    final offers = await store.offers();
    final today = DateTime(now.year, now.month, now.day);
    final valid = offers.where((o) => o.until == null || !o.until!.isBefore(today)).length;
    final matches = matchOffers(
      offers,
      places: data.places,
      paths: await _paths(store, data, learned, null),
      now: now,
    );
    return OffersView(
      on: await downloadsOn(),
      hasServer: hasServer,
      learned: learned,
      matches: matches,
      elsewhere: valid - matches.length,
      loaded: await store.pack(TripStore.offersPack) != null,
      privateMode: await privateMode(),
      sample: offers.any((o) => o.sample),
      budget: (await stopPrefs()).budget,
    );
  }

  /// A release build only talks to a server over an encrypted connection.
  bool get hasServer => usableServer(serverUrl, release: kReleaseMode);

  SawaiServer? get _server => hasServer
      ? SawaiServer(serverUrl, log: (r) async => (await TripStore.open()).logSent(r))
      : null;

  /// Stops every request, whatever the other switches say. The gate
  /// ([PrivacyGate]) enforces it; the checks here only save the work.
  Future<bool> privateMode() => privateModeOn();

  Future<void> setPrivateMode(bool on) =>
      FlutterForegroundTask.saveData(key: privateModeKey, value: on);

  /// Opening a map while parked may count as leaving now. Off until the user
  /// turns it on, and it takes Android's permission too ([phoneUseAccess]).
  Future<bool> phoneUse() async =>
      await FlutterForegroundTask.getData<bool>(key: LoggerMsg.phoneUseKey) ?? false;

  Future<void> setPhoneUse(bool on) async {
    await FlutterForegroundTask.saveData(key: LoggerMsg.phoneUseKey, value: on);
    if (await isRunning()) LoggerControl.phoneUseChanged();
  }

  Future<PhoneUseAccess> phoneUseAccess() => usage.phoneUseAccess();

  Future<void> openPhoneUseSettings() => usage.openPhoneUseSettings();

  /// Off until the user turns it on.
  Future<bool> askOnline() async =>
      await FlutterForegroundTask.getData<bool>(key: LoggerMsg.askOnlineKey) ?? false;

  Future<void> setAskOnline(bool on) =>
      FlutterForegroundTask.saveData(key: LoggerMsg.askOnlineKey, value: on);

  /// Off until the user turns it on.
  Future<bool> downloadsOn() async =>
      await FlutterForegroundTask.getData<bool>(key: LoggerMsg.downloadsKey) ?? false;

  Future<void> setDownloadsOn(bool on) =>
      FlutterForegroundTask.saveData(key: LoggerMsg.downloadsKey, value: on);

  /// Downloads the offers and shop lists that are over a day old. They are
  /// the same for everyone, so nothing about the driver is sent. Returns how
  /// many lists changed.
  Future<int> downloadLists() async {
    final server = _server;
    if (server == null || !await downloadsOn() || await privateMode()) return 0;
    final store = await TripStore.open();
    final now = DateTime.now();
    var changed = 0;
    for (final name in [
      TripStore.offersPack,
      for (final c in Category.values) TripStore.shopPack(c),
    ]) {
      final old = await store.pack(name);
      if (old != null && now.difference(old.fetched) < const Duration(days: 1)) continue;
      final got = await server.download(name, etag: old?.etag);
      if (got == null) continue;
      if (got.body == null) {
        await store.touchPack(name, now);
      } else {
        await store.savePack(name, got.body!, etag: got.etag, at: now);
        changed++;
      }
    }
    return changed;
  }

  /// The latest recorded path of each drive that [roadsFor] names. Read from the
  /// phone's own fixes.
  Future<Map<(int, int), List<LatLng>>> _paths(
    TripStore store,
    LearnData data,
    Learned learned,
    int? here, {
    int? to,
  }) async {
    final out = <(int, int), List<LatLng>>{};
    for (final (from, to) in roadsFor(learned, data.trips, here: here, to: to)) {
      final path = await store.roadBetween(data.trips, from, to);
      if (path.length >= 2) out[(from, to)] = path;
    }
    return out;
  }

  /// Today's recording, what left the phone, and the online switch.
  Future<PrivacyView> privacyView() async {
    final store = await TripStore.open();
    return PrivacyView(
      today: await store.summary(_midnight()),
      sent: await store.sent(limit: 20),
      sentTotal: await store.sentCount(),
      online: await onlineEstimates(),
      learned: Learned.from(await store.learnData(), DateTime.now()),
      askOnline: await askOnline(),
      downloads: await downloadsOn(),
      hasServer: hasServer,
      privateMode: await privateMode(),
      phoneUse: await phoneUse(),
      phoneUseAccess: await phoneUseAccess(),
    );
  }

  Future<SettingsView> settingsView() async {
    final location = await Geolocator.checkPermission();
    return SettingsView(
      homeBy: await homeBy(),
      suggestionsOn: await suggestionsOn(),
      readAloud: await readAloud(),
      studyCode: await studyCode(),
      classes: (await (await TripStore.open()).schedule()).classes.length,
      prefs: await stopPrefs(),
      granted: {
        if (location == LocationPermission.whileInUse || location == LocationPermission.always)
          Perm.location,
        if (await FlutterForegroundTask.checkNotificationPermission() ==
            NotificationPermission.granted)
          Perm.notifications,
        if (await FlutterForegroundTask.isIgnoringBatteryOptimizations) Perm.battery,
      },
    );
  }

  Future<ScheduleView> scheduleView() async {
    final data = await (await TripStore.open()).learnData();
    final kinds = Learned.from(data, DateTime.now()).kinds;
    return ScheduleView(
      schedule: data.schedule,
      campusKnown: kinds.containsValue(PlaceKind.campus),
    );
  }

  Future<void> saveClass(ClassTime c) async => (await TripStore.open()).saveClass(c);

  Future<void> removeClass(int id) async => (await TripStore.open()).removeClass(id);

  Future<void> removeClasses() async => (await TripStore.open()).removeClasses();

  /// Asks Android for [p], or opens the app's settings once it can't ask.
  Future<void> askPermission(Perm p) async {
    switch (p) {
      case Perm.location:
        final now = await Geolocator.checkPermission();
        if (now == LocationPermission.deniedForever) {
          await Geolocator.openAppSettings();
        } else {
          await Geolocator.requestPermission();
        }
      case Perm.notifications:
        await FlutterForegroundTask.requestNotificationPermission();
      case Perm.battery:
        await FlutterForegroundTask.requestIgnoreBatteryOptimization();
    }
  }

  /// Off until the user turns it on.
  Future<bool> readAloud() async =>
      await FlutterForegroundTask.getData<bool>(key: LoggerMsg.readAloudKey) ?? false;

  Future<void> setReadAloud(bool on) =>
      FlutterForegroundTask.saveData(key: LoggerMsg.readAloudKey, value: on);

  /// A student or not, the most to spend at a stop, and the food they like.
  Future<StopPrefs> stopPrefs() => readStopPrefs();

  Future<void> setStudent(bool on) =>
      FlutterForegroundTask.saveData(key: LoggerMsg.studentKey, value: on);

  /// [dollars]: null for no limit.
  Future<void> setBudget(double? dollars) => dollars == null
      ? FlutterForegroundTask.removeData(key: LoggerMsg.budgetKey)
      : FlutterForegroundTask.saveData(key: LoggerMsg.budgetKey, value: dollars);

  Future<void> setFoods(Set<Food> foods) => FlutterForegroundTask.saveData(
    key: LoggerMsg.foodsKey,
    value: [for (final f in foods) f.name].join(','),
  );

  /// Reads [text] aloud on the phone. False when there's no voice for it.
  Future<bool> speak(String text, {required bool arabic}) =>
      const Voice().speak(text, arabic: arabic);

  /// On unless the user turned suggestions off.
  Future<bool> suggestionsOn() async =>
      await FlutterForegroundTask.getData<bool>(key: LoggerMsg.suggestKey) ?? true;

  Future<void> setSuggestionsOn(bool on) =>
      FlutterForegroundTask.saveData(key: LoggerMsg.suggestKey, value: on);

  /// True once the first-run screens are done.
  Future<bool> onboarded() async =>
      await FlutterForegroundTask.getData<bool>(key: LoggerMsg.onboardedKey) ?? false;

  Future<void> setOnboarded() =>
      FlutterForegroundTask.saveData(key: LoggerMsg.onboardedKey, value: true);

  /// Places and routines from everything recorded so far.
  Future<Learned> learned() async =>
      Learned.from(await (await TripStore.open()).learnData(), DateTime.now());

  Future<void> renamePlace(int id, String? name) async =>
      (await TripStore.open()).renamePlace(id, name);

  /// Real drive times next to each source's estimates.
  Future<DriveTimes> driveTimes() async {
    final store = await TripStore.open();
    final data = await store.learnData();
    return DriveTimes(
      comparison: DriveComparison.from(data.trips, await store.estimates()),
      learned: Learned.from(data, DateTime.now()),
      online: await onlineEstimates(),
      googleReady: googleRoutesKey.isNotEmpty,
      privateMode: await privateMode(),
    );
  }

  /// Off until the user turns it on.
  Future<bool> onlineEstimates() async =>
      await FlutterForegroundTask.getData<bool>(key: LoggerMsg.onlineKey) ?? false;

  Future<void> setOnlineEstimates(bool on) =>
      FlutterForegroundTask.saveData(key: LoggerMsg.onlineKey, value: on);

  /// Fixed online estimates for past drives that don't have them yet.
  /// Returns how many were added.
  Future<int> fetchEstimates() async {
    if (!await onlineEstimates() || await privateMode()) return 0;
    final client = PrivacyGate();
    try {
      return await Estimator(await TripStore.open(), onlineProviders(client)).fillTimeless();
    } finally {
      client.close();
    }
  }

  Future<void> respondSuggestion(int id, SuggestionResponse response) async {
    await (await TripStore.open()).respondSuggestion(id, response);
    // Take it off the notification too.
    if (await isRunning()) LoggerControl.suggestionHandled();
  }

  Future<void> rateSuggestion(int id, {required bool useful}) async =>
      (await TripStore.open()).rateSuggestion(id, useful: useful);

  /// [stop]: a place, or a kind of shop.
  Future<void> allowSuggestions(int stop) async => (await TripStore.open()).allowSuggestions(stop);

  /// The goal, the last month of suggestions, and a replay of every
  /// recorded day.
  Future<SuggestionsView> suggestionsView() async {
    final store = await TripStore.open();
    final data = await store.learnData();
    final estimates = await store.estimates();
    final goal = await homeBy();
    final now = DateTime.now();
    final suggestions = await store.suggestions();
    final monthAgo = now.subtract(const Duration(days: 30));
    return SuggestionsView(
      learned: Learned.from(data, now),
      homeBy: goal,
      recent: [
        for (final s in suggestions)
          if (!s.madeAt.isBefore(monthAgo)) s,
      ],
      replay: replay(data, estimates, homeBy: goal, past: suggestions),
      kindsOff: [for (final id in data.kindsOff) ?kindOfShop(id)],
    );
  }

  /// The "be home by" goal, minutes after midnight; null when not set.
  Future<int?> homeBy() => FlutterForegroundTask.getData<int>(key: LoggerMsg.homeByKey);

  Future<void> setHomeBy(int? minutes) => minutes == null
      ? FlutterForegroundTask.removeData(key: LoggerMsg.homeByKey)
      : FlutterForegroundTask.saveData(key: LoggerMsg.homeByKey, value: minutes);

  /// Checks location and permissions, then starts the recording service.
  Future<StartResult> start({required bool arabic}) async {
    if (!await Geolocator.isLocationServiceEnabled()) return StartResult.locationOff;
    var perm = await Geolocator.checkPermission();
    if (perm == LocationPermission.denied) perm = await Geolocator.requestPermission();
    if (perm != LocationPermission.whileInUse && perm != LocationPermission.always) {
      return StartResult.denied;
    }
    // Android 13+: without this the recording notification is hidden.
    // Recording still works if the user says no.
    if (await FlutterForegroundTask.checkNotificationPermission() !=
        NotificationPermission.granted) {
      await FlutterForegroundTask.requestNotificationPermission();
    }
    // Phones that kill background apps (common on Xiaomi, Samsung) stop the
    // recording without this. The system shows its own yes/no dialog.
    if (!await FlutterForegroundTask.isIgnoringBatteryOptimizations) {
      await FlutterForegroundTask.requestIgnoreBatteryOptimization();
    }
    // Creates the database key here, before the service needs it.
    await TripStore.open();
    final result = await LoggerControl.start(arabic: arabic);
    return result is ServiceRequestSuccess ? StartResult.ok : StartResult.failed;
  }

  Future<void> stop() => LoggerControl.stop();

  /// Whether the app was opened from the "SawAI isn't recording" reminder.
  Future<bool> takeStartRequest() => guard.takeStartRequest();

  Future<void> openLocationSettings() => Geolocator.openLocationSettings();

  Future<void> openAppSettings() => Geolocator.openAppSettings();

  Future<void> export() async {
    final files = await (await TripStore.open()).exportCsv();
    await _share(
      ShareParams(
        files: [for (final f in files) XFile(f.path, mimeType: 'text/csv')],
        subject: 'SawAI trip data',
      ),
    );
  }

  /// Opens the share sheet, and deletes the files a while after. If the app is
  /// closed before that, the next start does it.
  Future<void> _share(ShareParams params) async {
    await SharePlus.instance.share(params);
    Timer(keepShared + const Duration(minutes: 1), clearShared);
  }

  Future<void> deleteAll() async {
    await (await TripStore.open()).deleteAll();
    await clearShared(all: true);
    if (await isRunning()) LoggerControl.reset();
  }

  void listen(DataCallback onData) => FlutterForegroundTask.addTaskDataCallback(onData);

  void unlisten(DataCallback onData) => FlutterForegroundTask.removeTaskDataCallback(onData);

  static DateTime _midnight() {
    final now = DateTime.now();
    return DateTime(now.year, now.month, now.day);
  }
}
