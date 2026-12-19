import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_foreground_task/flutter_foreground_task.dart';
import 'package:geolocator/geolocator.dart';
import 'package:http/http.dart' as http;

import '../drive/estimator.dart';
import '../drive/google_routes.dart';
import '../l10n/strings.dart';
import 'geo.dart';
import 'segmenter.dart';
import 'store.dart';

/// Messages between the UI and the recording service.
abstract final class LoggerMsg {
  /// UI → service: forget the current trip (sent after "Delete all").
  static const reset = 'reset';

  /// Service → UI: {'state': 'moving'|'still'|'waiting', 'lastFix': ms}.
  static const state = 'state';

  /// Saved setting: 'en' or 'ar', so the notification matches the app.
  static const langKey = 'lang';

  /// Saved setting: true when the user allowed online drive-time estimates.
  static const onlineKey = 'online_estimates';
}

/// Starts and stops the recording service from the UI.
abstract final class LoggerControl {
  static const _serviceId = 512;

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
      notificationInitialRoute: '/',
      callback: startLoggerCallback,
    );
  }

  static Future<ServiceRequestResult> stop() => FlutterForegroundTask.stopService();

  static void reset() => FlutterForegroundTask.sendDataToTask(LoggerMsg.reset);
}

@pragma('vm:entry-point')
void startLoggerCallback() {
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

  // Fixes are handled one at a time: each one awaits database writes.
  // A failed job is logged and the queue carries on.
  Future<void> _queue = Future.value();

  void _enqueue(FutureOr<void> Function() job) {
    _queue = _queue.then((_) => job()).catchError((Object e, StackTrace st) {
      debugPrint('SawAI logger: $e\n$st');
    });
  }

  @override
  Future<void> onStart(DateTime timestamp, TaskStarter starter) async {
    WidgetsFlutterBinding.ensureInitialized();
    _arabic = await FlutterForegroundTask.getData<String>(key: LoggerMsg.langKey) == 'ar';
    _store = await TripStore.open();
    // Geolocator binds its helper service asynchronously in this engine;
    // listening before that finishes silently delivers nothing.
    await Future<void>.delayed(const Duration(seconds: 2));
    _subscribe(still: false);
    _sendState();
  }

  /// High accuracy throughout (balanced fixes are too coarse to notice
  /// leaving a stop), but far less often while the phone is still.
  void _subscribe({required bool still}) {
    _sub?.cancel();
    _subscribedStill = still;
    _subscribedAt = DateTime.now();
    final settings = AndroidSettings(
      accuracy: LocationAccuracy.high,
      distanceFilter: 0,
      intervalDuration: Duration(seconds: still ? 30 : 10),
    );
    _sub = Geolocator.getPositionStream(locationSettings: settings).listen(
      (p) => _enqueue(() => _onPosition(p)),
      onError: (Object e) => debugPrint('SawAI logger: location error $e'),
    );
  }

  Future<void> _onPosition(Position p) async {
    final store = _store;
    if (store == null) return;
    final fix = Fix(
      time: p.timestamp.toLocal(),
      lat: p.latitude,
      lng: p.longitude,
      accuracy: p.accuracy,
      // Android reports 0 when it has no speed; let the segmenter derive it.
      speed: p.speed > 0 ? p.speed : -1,
    );
    _lastFixAt = DateTime.now();
    await store.addFix(fix);
    await _apply(_seg.add(fix));
    if (_seg.isStill != _subscribedStill) {
      _subscribe(still: _seg.isStill);
      _updateNotification();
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
        if (e case StayEnded(:final stay)) stay.id,
    ].nonNulls.firstOrNull;
    final drove = events.any((e) => e is TripEnded && e.trip.mode == TripMode.drive);
    if (leftStay == null && !drove) return;
    unawaited(() async {
      if (await FlutterForegroundTask.getData<bool>(key: LoggerMsg.onlineKey) != true) return;
      final client = http.Client();
      try {
        final estimator = Estimator(store, onlineProviders(client));
        if (leftStay != null) await estimator.atDeparture(leftStay, DateTime.now());
        if (drove) await estimator.fillTimeless();
      } on Object catch (e) {
        debugPrint('SawAI drive times: $e');
      } finally {
        client.close();
      }
    }());
  }

  @override
  void onRepeatEvent(DateTime timestamp) {
    _enqueue(() async {
      final now = DateTime.now();
      await _apply(_seg.tick(now));
      if (_seg.isStill != _subscribedStill) {
        _subscribe(still: _seg.isStill);
        _updateNotification();
      }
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

  void _updateNotification() {
    String t(Bi b) => _arabic ? b.ar : b.en;
    FlutterForegroundTask.updateService(
      notificationTitle: t(S.notifTitle),
      notificationText: t(_seg.isStill ? S.notifStill : S.notifMoving),
    );
  }

  void _sendState() {
    final last = _lastFixAt;
    FlutterForegroundTask.sendDataToMain({
      LoggerMsg.state: last == null ? 'waiting' : (_seg.isStill ? 'still' : 'moving'),
      'lastFix': last?.millisecondsSinceEpoch,
    });
  }

  @override
  void onReceiveData(Object data) {
    if (data == LoggerMsg.reset) {
      _enqueue(() {
        _seg = Segmenter();
        _lastFixAt = null;
        _sendState();
      });
    }
  }

  @override
  Future<void> onDestroy(DateTime timestamp, bool isTimeout) async {
    await _sub?.cancel();
    await _queue;
    // Close the open stop at the last fix, so it doesn't read "still here"
    // while recording is off. Restarting at the same place reopens it.
    final stay = _seg.currentStay;
    final store = _store;
    if (stay != null && store != null) {
      await store.closeStay(stay, _lastFixAt ?? timestamp);
    }
  }
}
