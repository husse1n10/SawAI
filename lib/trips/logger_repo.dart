import 'package:flutter_foreground_task/flutter_foreground_task.dart';
import 'package:geolocator/geolocator.dart';
import 'package:http/http.dart' as http;
import 'package:share_plus/share_plus.dart';

import '../drive/compare.dart';
import '../drive/estimator.dart';
import '../drive/google_routes.dart';
import '../home/now.dart' as home;
import '../home/views.dart';
import '../learn/learned.dart';
import '../suggest/record.dart';
import '../suggest/replay.dart';
import '../suggest/views.dart';
import 'logger_service.dart';
import 'store.dart';

enum StartResult { ok, locationOff, denied, failed }

/// Everything the screens read and change. Tests pass a fake.
class LoggerRepo {
  Future<bool> isRunning() => LoggerControl.isRunning;

  /// Where the driver is, the next or current drive, why SawAI is quiet,
  /// any suggestion, and today's stops.
  Future<HomeView> homeView() async {
    final now = DateTime.now();
    final midnight = _midnight();
    final store = await TripStore.open();
    final data = await store.learnData();
    final learned = Learned.from(data, now);
    final recent = await store.suggestions(since: now.subtract(const Duration(hours: 24)));
    return HomeView(
      now: home.homeNow(
        now: now,
        running: await isRunning(),
        data: data,
        learned: learned,
        estimates: await store.estimates(),
        homeBy: await homeBy(),
        today: [
          for (final s in recent)
            if (!s.madeAt.isBefore(midnight)) s,
        ],
        suggestionsOn: await suggestionsOn(),
      ),
      learned: learned,
      cards: SuggestionCards(
        active: recent.where((s) => s.activeAt(now)).firstOrNull,
        ask: recent.where((s) => s.askFeedbackAt(now)).firstOrNull,
      ),
      timeline: await store.timeline(midnight),
    );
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
    );
  }

  Future<SettingsView> settingsView() async {
    final location = await Geolocator.checkPermission();
    return SettingsView(
      homeBy: await homeBy(),
      suggestionsOn: await suggestionsOn(),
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
    if (!await onlineEstimates()) return 0;
    final client = http.Client();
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

  Future<void> allowSuggestions(int placeId) async =>
      (await TripStore.open()).allowSuggestions(placeId);

  /// The goal, the last month of suggestions, and a replay of every
  /// recorded day.
  Future<SuggestionsView> suggestionsView() async {
    final store = await TripStore.open();
    final data = await store.learnData();
    final estimates = await store.estimates();
    final goal = await homeBy();
    final now = DateTime.now();
    return SuggestionsView(
      learned: Learned.from(data, now),
      homeBy: goal,
      recent: await store.suggestions(since: now.subtract(const Duration(days: 30))),
      replay: replay(data, estimates, homeBy: goal),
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

  Future<void> openLocationSettings() => Geolocator.openLocationSettings();

  Future<void> openAppSettings() => Geolocator.openAppSettings();

  Future<void> export() async {
    final files = await (await TripStore.open()).exportCsv();
    await SharePlus.instance.share(
      ShareParams(
        files: [for (final f in files) XFile(f.path, mimeType: 'text/csv')],
        subject: 'SawAI trip data',
      ),
    );
  }

  Future<void> deleteAll() async {
    await (await TripStore.open()).deleteAll();
    if (await isRunning()) LoggerControl.reset();
  }

  void listen(DataCallback onData) => FlutterForegroundTask.addTaskDataCallback(onData);

  void unlisten(DataCallback onData) => FlutterForegroundTask.removeTaskDataCallback(onData);

  static DateTime _midnight() {
    final now = DateTime.now();
    return DateTime(now.year, now.month, now.day);
  }
}
