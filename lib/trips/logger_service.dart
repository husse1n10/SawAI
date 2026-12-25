import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_foreground_task/flutter_foreground_task.dart';
import 'package:geolocator/geolocator.dart';

import '../drive/estimator.dart';
import '../drive/google_routes.dart';
import '../l10n/strings.dart';
import '../learn/learned.dart';
import '../privacy/gate.dart';
import '../privacy/log.dart';
import '../privacy/shared_files.dart';
import '../stops/poi.dart';
import '../stops/prefs.dart';
import '../study/battery.dart';
import '../suggest/context.dart';
import '../suggest/engine.dart';
import '../suggest/leaving.dart';
import '../suggest/need.dart';
import '../suggest/record.dart';
import 'battery_reader.dart';
import 'geo.dart';
import 'phone_use.dart';
import 'recording_guard.dart';
import 'segmenter.dart';
import 'store.dart';
import 'suggestion_notice.dart';
import 'trust.dart';

/// Messages between the UI and the recording service.
abstract final class LoggerMsg {
  /// UI → service: forget the current trip (sent after "Delete all").
  static const reset = 'reset';

  /// Service → UI: {'state': 'moving'|'still'|'waiting'|[locationOff]|
  /// [locationUnsure], 'lastFix': ms}.
  static const state = 'state';

  /// The [state] while the phone's location is switched off.
  static const locationOff = 'locationOff';

  /// The [state] while the phone's location can't be right.
  static const locationUnsure = 'locationUnsure';

  /// Saved setting: 'en' or 'ar', so the notification matches the app.
  static const langKey = 'lang';

  /// Saved setting: true when the user allowed online drive-time estimates.
  static const onlineKey = 'online_estimates';

  /// Saved setting: the user's "be home by" goal, minutes after midnight.
  static const homeByKey = 'home_by';

  /// Saved setting: false when the user turned suggestions off.
  static const suggestKey = 'suggestions_on';

  /// Saved setting: true once the first-run screens are done.
  static const onboardedKey = 'onboarded';

  /// Ask SawAI may send redacted questions to the server.
  static const askOnlineKey = 'ask_online';

  /// The offers and shop lists may be downloaded.
  static const downloadsKey = 'downloads_on';
  static const readAloudKey = 'read_aloud';

  /// Saved setting: true when student offers count for this driver.
  static const studentKey = 'student';

  /// Saved settings: the most to spend at a stop in dollars, absent for no
  /// limit, and the kinds of food they like ("pizza,burgers").
  static const budgetKey = 'budget', foodsKey = 'foods';

  /// Saved setting: true when opening a map while parked may count as leaving.
  static const phoneUseKey = 'phone_use';

  /// UI → service: [phoneUseKey] was changed.
  static const phoneUseChanged = 'phone_use_changed';

  /// The participant code in study mode (P01 …), absent otherwise.
  static const studyKey = 'study_code';

  /// Service → UI: {'suggestion': id}, a new suggestion was made.
  static const suggestion = 'suggestion';

  /// UI → service: the suggestion was answered in the app.
  static const suggestionHandled = 'suggestion_handled';
}

/// What the driver set about their stops, for the app and the recording service.
Future<StopPrefs> readStopPrefs() async => StopPrefs(
  student: await FlutterForegroundTask.getData<bool>(key: LoggerMsg.studentKey) ?? false,
  budget: await FlutterForegroundTask.getData<double>(key: LoggerMsg.budgetKey),
  foods: foodsFrom(
    (await FlutterForegroundTask.getData<String>(key: LoggerMsg.foodsKey))?.split(','),
  ),
);

/// Starts and stops the recording service from the UI.
abstract final class LoggerControl {
  static const _serviceId = 512;

  /// The manifest entry that points to the icon.
  static const notificationIcon = 'app.sawai.sawai.NOTIFICATION_ICON';

  static void init() {
    FlutterForegroundTask.init(
      androidNotificationOptions: AndroidNotificationOptions(
        channelId: 'trip_recording',
        channelName: 'Trip recording',
        channelDescription: 'Shown while SawAI records your trips.',
        onlyAlertOnce: true,
      ),
      iosNotificationOptions: const IOSNotificationOptions(showNotification: false),
      foregroundTaskOptions: ForegroundTaskOptions(
        // A tick a minute: confirms stops when fixes go quiet, and checks
        // that the location stream is still alive.
        eventAction: ForegroundTaskEventAction.repeat(60000),
        allowWakeLock: true,
      ),
    );
  }

  static Future<bool> get isRunning => FlutterForegroundTask.isRunningService;

  static Future<ServiceRequestResult> start({required bool arabic}) async {
    await FlutterForegroundTask.saveData(key: LoggerMsg.langKey, value: arabic ? 'ar' : 'en');
    String t(Bi b) => arabic ? b.ar : b.en;
    return FlutterForegroundTask.startService(
      serviceId: _serviceId,
      serviceTypes: [ForegroundServiceTypes.location],
      notificationTitle: t(S.notifTitle),
      notificationText: t(S.notifMoving),
      notificationIcon: const NotificationIcon(metaDataName: notificationIcon),
      notificationInitialRoute: '/',
      callback: startLoggerCallback,
    );
  }

  static Future<ServiceRequestResult> stop() => FlutterForegroundTask.stopService();

  static void reset() => FlutterForegroundTask.sendDataToTask(LoggerMsg.reset);

  static void phoneUseChanged() => FlutterForegroundTask.sendDataToTask(LoggerMsg.phoneUseChanged);

  static void suggestionHandled() =>
      FlutterForegroundTask.sendDataToTask(LoggerMsg.suggestionHandled);
}

@pragma('vm:entry-point')
void startLoggerCallback() {
  guardLog();
  FlutterForegroundTask.setTaskHandler(LoggerTaskHandler());
}

/// Runs inside the foreground service, in its own Flutter engine, so it
/// keeps recording when the app is closed.
class LoggerTaskHandler extends TaskHandler {
  TripStore? _store;
  Segmenter _seg = Segmenter();
  StreamSubscription<Position>? _sub;
  bool? _subscribedStill;
  DateTime? _subscribedAt;
  DateTime? _lastFixAt;
  bool _arabic = false;

  // Suggestions: checked every few minutes while parked.
  static const _checkEvery = Duration(minutes: 5);
  DateTime? _lastCheck;
  bool _checking = false;
  int? _shownSuggestion;

  // Optional: notices a map being opened while parked (docs/phone-use.md).
  // Null while the driver hasn't turned it on.
  static const _lookEvery = Duration(seconds: 15);
  Timer? _look;
  final _leaving = LeavingWatch();
  DateTime? _parkedSince;

  // The phone's location is switched off: nothing can be recorded.
  bool _locationOff = false;

  // The phone's location hasn't been right for a while: nothing is recorded
  // from it, and nothing suggested.
  bool _unsure = false;

  // No location yet since asking for them: the first may be an old one.
  bool _first = true;

  /// Locations made up by an app count too: to show the app with a simulated
  /// drive. `--dart-define=SAWAI_ALLOW_MOCK=true`.
  static const _allowMock = bool.fromEnvironment('SAWAI_ALLOW_MOCK');

  // Battery samples, in study mode.
  static const _batteryEvery = Duration(minutes: 5);
  DateTime? _lastBattery;

  // Fixes are handled one at a time: each one awaits database writes.
  // A failed job is logged and the queue carries on.
  Future<void> _queue = Future.value();

  void _enqueue(FutureOr<void> Function() job) {
    _queue = _queue.then((_) => job()).catchError((Object e, StackTrace st) {
      logProblem('logger', e, st);
    });
  }

  @override
  Future<void> onStart(DateTime timestamp, TaskStarter starter) async {
    WidgetsFlutterBinding.ensureInitialized();
    _arabic = await FlutterForegroundTask.getData<String>(key: LoggerMsg.langKey) == 'ar';
    _store = await TripStore.open();
    onSuggestionAnswer(_onAnswer);
    // Brought back by Android: the phone is still about where it was. When the
    // driver starts recording, what the phone says now goes.
    if (starter == TaskStarter.system) _seg = await _store!.goOn(DateTime.now());
    await _store!.startSession(DateTime.now(), bySystem: starter == TaskStarter.system);
    await _sampleBattery(DateTime.now());
    // Geolocator binds its helper service asynchronously in this engine;
    // listening before that finishes silently delivers nothing.
    await Future<void>.delayed(const Duration(seconds: 2));
    _subscribe(still: false);
    _sendState();
    await _watchPhoneUse();
  }

  /// Starts or stops looking for a map being opened, as the driver chose.
  Future<void> _watchPhoneUse() async {
    final on = await FlutterForegroundTask.getData<bool>(key: LoggerMsg.phoneUseKey) ?? false;
    _look?.cancel();
    _look = on ? Timer.periodic(_lookEvery, (_) => unawaited(_lookForMap())) : null;
  }

  Future<void> _lookForMap() async {
    final parked = _parkedSince;
    if (parked == null || _checking) return;
    final opened = await lastMapOpened();
    if (_checking || _look == null) return;
    final now = DateTime.now();
    if (_leaving.leaving(opened: opened, parkedSince: parked, now: now)) {
      _maybeSuggest(now, leaving: true);
    }
  }

  /// High accuracy throughout (balanced fixes are too coarse to notice
  /// leaving a stop), but far less often while the phone is still.
  void _subscribe({required bool still}) {
    _sub?.cancel();
    if (!still) {
      _parkedSince = null;
    } else {
      _parkedSince ??= DateTime.now();
    }
    _subscribedStill = still;
    _subscribedAt = DateTime.now();
    _first = true;
    final settings = AndroidSettings(
      accuracy: LocationAccuracy.high,
      distanceFilter: 0,
      intervalDuration: Duration(seconds: still ? 30 : 10),
    );
    _sub = Geolocator.getPositionStream(locationSettings: settings).listen((p) {
      final now = DateTime.now();
      _enqueue(() => _onPosition(p, now));
    }, onError: (Object e) => logProblem('location', e));
  }

  Future<void> _onPosition(Position p, DateTime now) async {
    final store = _store;
    if (store == null) return;
    final fix = settleTime(
      Fix(
        time: p.timestamp.toLocal(),
        lat: p.latitude,
        lng: p.longitude,
        accuracy: p.accuracy,
        // Android reports 0 when it has no speed; let the segmenter derive it.
        speed: p.speed > 0 ? p.speed : -1,
        mocked: p.isMocked && !_allowMock,
      ),
      now: now,
      first: _first,
    );
    _first = false;
    if (fix == null) return;
    _lastFixAt = now;
    _estimateAfter(store, await store.record(_seg, fix));
    _checkUnsure(now);
    if (_seg.isStill != _subscribedStill) {
      _subscribe(still: _seg.isStill);
      _updateNotification();
      // Parked and moving use different amounts, so split them here.
      await _sampleBattery(DateTime.now());
    }
    _sendState();
  }

  Future<void> _apply(List<SegmentEvent> events) async {
    final store = _store;
    if (store == null) return;
    await store.apply(events);
    _estimateAfter(store, events);
  }

  /// Online drive-time estimates, if the user turned them on: live traffic
  /// for where the driver is probably heading on leaving a place, and fixed
  /// estimates for a pair of places driven between for the first time.
  /// Runs on the side, so a slow network never holds up recording.
  void _estimateAfter(TripStore store, List<SegmentEvent> events) {
    final leftStay = [
      for (final e in events)
        // Not one that ended while locations were missing or wrong.
        if (e case StayEnded(:final stay) || StartLeft(:final stay)
            when DateTime.now().difference(stay.leave!) < Segmenter.longGap)
          stay.id,
    ].nonNulls.firstOrNull;
    final drove = events.any((e) => e is TripEnded && e.trip.mode == TripMode.drive);
    if (leftStay == null && !drove) return;
    unawaited(() async {
      if (await FlutterForegroundTask.getData<bool>(key: LoggerMsg.onlineKey) != true) return;
      if (await privateModeOn()) return;
      final client = PrivacyGate();
      try {
        final estimator = Estimator(store, onlineProviders(client));
        if (leftStay != null) await estimator.atDeparture(leftStay, DateTime.now());
        if (drove) await estimator.fillTimeless();
      } on Object catch (e) {
        logProblem('drive times', e);
      } finally {
        client.close();
      }
    }());
  }

  @override
  void onRepeatEvent(DateTime timestamp) {
    _enqueue(() async {
      final now = DateTime.now();
      await _checkLocation(now);
      if (_locationOff) return _sendState();
      _checkUnsure(now);
      await _apply(_seg.tick(now));
      final changed = _seg.isStill != _subscribedStill;
      if (changed) {
        _subscribe(still: _seg.isStill);
        _updateNotification();
        // An export may still be there, if the app was closed soon after.
        unawaited(clearShared());
      }
      if (changed || now.difference(_lastBattery ?? DateTime(0)) >= _batteryEvery) {
        await _sampleBattery(now);
      }
      _maybeSuggest(now);
      // Watchdog: some phones drop the location stream without an error.
      final quietSince = _lastFixAt ?? _subscribedAt ?? now;
      final subscribedFor = now.difference(_subscribedAt ?? now);
      if (now.difference(quietSince) > const Duration(minutes: 3) &&
          subscribedFor > const Duration(minutes: 2)) {
        _subscribe(still: _seg.isStill);
      }
      _sendState();
    });
  }

  /// Notices that the phone's location hasn't been right for a while, or is
  /// again. Only the recording notification says so, without a sound: there is
  /// nothing the driver has to do.
  void _checkUnsure(DateTime now) {
    final since = _seg.unsureSince;
    final unsure = since != null && now.difference(since) >= unsureAfter;
    if (unsure == _unsure) return;
    _unsure = unsure;
    _updateNotification();
  }

  /// When the phone was last known to be where it is recorded.
  DateTime? get _lastSeenAt => _seg.unsureSince ?? _lastFixAt ?? _seg.lastSeen?.time;

  /// Notices location being switched off, says so, and starts over when it is
  /// back. Without this the silence would become a stop that never happened,
  /// or one drive hours long.
  Future<void> _checkLocation(DateTime now) async {
    final off = !await Geolocator.isLocationServiceEnabled();
    if (off == _locationOff) return;
    if (off) {
      await _sampleBattery(now);
      final stay = _seg.currentStay;
      if (stay != null) await _store?.closeStay(stay, _lastSeenAt ?? now);
      // Turning it off and on again doesn't make a wrong location right.
      _seg = Segmenter(lastSeen: _seg.lastSeen);
      _unsure = false;
    }
    _locationOff = off;
    _updateNotification();
    await tellLocationOff(off);
    if (!off) {
      _lastFixAt = null;
      _subscribe(still: false);
    }
  }

  /// Keeps the battery level, in study mode only. A failure here must never
  /// hold up recording.
  Future<void> _sampleBattery(DateTime now) async {
    _lastBattery = now;
    try {
      if (await FlutterForegroundTask.getData<String>(key: LoggerMsg.studyKey) == null) return;
      final b = await readBattery();
      if (b == null) return;
      await _store?.addBattery(
        BatterySample(at: now, percent: b.percent, plugged: b.plugged, still: _seg.isStill),
      );
    } on Object catch (e) {
      logProblem('battery', e);
    }
  }

  /// Also takes back a suggestion: whatever changed, it no longer applies.
  void _updateNotification() {
    String t(Bi b) => _arabic ? b.ar : b.en;
    _shownSuggestion = null;
    unawaited(hideSuggestionNotice());
    FlutterForegroundTask.updateService(
      notificationTitle: t(_locationOff || _unsure ? S.notifPausedTitle : S.notifTitle),
      notificationText: t(
        _locationOff
            ? S.notifLocationOff
            : _unsure
            ? S.notifLocationUnsure
            : _seg.isStill
            ? S.notifStill
            : S.notifMoving,
      ),
    );
  }

  /// Suggestions are only ever made while parked. [leaving]: the driver just
  /// opened a map, so there is no time to wait for the next check.
  void _maybeSuggest(DateTime now, {bool leaving = false}) {
    final stayId = _seg.currentStay?.id;
    if (!_seg.isStill || stayId == null || _checking) return;
    // It may have left long ago.
    if (_seg.unsureSince != null || _lastFixAt == null) return;
    final last = _lastCheck;
    if (!leaving && last != null && now.difference(last) < _checkEvery) return;
    _lastCheck = now;
    _checking = true;
    unawaited(
      _checkSuggestion(stayId, now, leaving: leaving)
          .catchError((Object e) => logProblem('suggestions', e))
          .whenComplete(() => _checking = false),
    );
  }

  Future<void> _checkSuggestion(int stayId, DateTime now, {required bool leaving}) async {
    final store = _store;
    if (store == null) return;
    if (!(await FlutterForegroundTask.getData<bool>(key: LoggerMsg.suggestKey) ?? true)) return;
    final at = await store.placeOfStay(stayId);
    if (at == null) return;
    final data = await store.learnData();
    final learned = Learned.from(data, now);
    final estimates = await store.estimates();
    final past = await store.suggestions(since: now.subtract(needLookback));
    final homeBy = await FlutterForegroundTask.getData<int>(key: LoggerMsg.homeByKey);
    final decision = decideNow(
      at: at,
      now: now,
      data: data,
      learned: learned,
      estimates: estimates,
      homeBy: homeBy,
      past: past,
      leaving: leaving,
    );
    final (found, held) = switch (decision) {
      Speak(:final suggestion) => (suggestion, false),
      Defer(:final suggestion) => (suggestion, true),
      Quiet() => (null, false),
    };
    final s = found == null
        ? null
        : await store.nameShop(
            found,
            data: data,
            learned: learned,
            estimates: estimates,
            now: now,
            homeBy: homeBy,
            prefs: await readStopPrefs(),
          );
    if (s == null) return;
    // Left while this was being worked out: too late to say it.
    if (_seg.currentStay?.id != stayId || _seg.unsureSince != null) return;
    final id = await store.addSuggestion(s, now, held: held);
    // Checked again after saving: it makes a sound, so never once driving.
    if (!held && _seg.currentStay?.id == stayId && _seg.unsureSince == null) {
      _shownSuggestion = id;
      await showSuggestionNotice(id, s, learned, now: now, arabic: _arabic);
    }
    FlutterForegroundTask.sendDataToMain({LoggerMsg.suggestion: id});
  }

  /// The driver tapped a button on the suggestion's notification.
  void _onAnswer(int id, SuggestionResponse response) => _enqueue(() async {
    await _store?.respondSuggestion(id, response);
    // After "Add stop" it stays, with the way there, until they leave.
    if (_shownSuggestion == id && response != SuggestionResponse.add) _shownSuggestion = null;
    FlutterForegroundTask.sendDataToMain({LoggerMsg.suggestion: id});
  });

  void _sendState() {
    final last = _lastFixAt;
    FlutterForegroundTask.sendDataToMain({
      LoggerMsg.state: _locationOff
          ? LoggerMsg.locationOff
          : _unsure
          ? LoggerMsg.locationUnsure
          : last == null
          ? 'waiting'
          : (_seg.isStill ? 'still' : 'moving'),
      'lastFix': last?.millisecondsSinceEpoch,
    });
  }

  @override
  void onReceiveData(Object data) {
    if (data == LoggerMsg.suggestionHandled) {
      if (_shownSuggestion != null) _updateNotification();
      return;
    }
    if (data == LoggerMsg.phoneUseChanged) {
      unawaited(_watchPhoneUse());
      return;
    }
    if (data == LoggerMsg.reset) {
      _enqueue(() {
        _seg = Segmenter();
        _lastFixAt = null;
        if (_shownSuggestion != null) _updateNotification();
        _checkUnsure(DateTime.now());
        _sendState();
      });
    }
  }

  @override
  Future<void> onDestroy(DateTime timestamp, bool isTimeout) async {
    await _sub?.cancel();
    _look?.cancel();
    onSuggestionAnswer(null);
    await hideSuggestionNotice();
    await _queue;
    // Close the open stop at the last fix, so it doesn't read "still here"
    // while recording is off. Restarting at the same place reopens it.
    final stay = _seg.currentStay;
    final store = _store;
    if (stay != null && store != null) {
      await store.closeStay(stay, _lastSeenAt ?? timestamp);
    }
    await _sampleBattery(DateTime.now());
    await store?.stopSession(DateTime.now());
    if (_locationOff) await tellLocationOff(false);
  }
}
