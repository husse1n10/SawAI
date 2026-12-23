import 'package:flutter/foundation.dart' show debugPrint;

import '../learn/places.dart';
import '../privacy/gate.dart';
import '../privacy/sent.dart';
import '../trips/store.dart';
import 'compare.dart';
import 'history.dart';
import 'route_time.dart';

/// Asks the online services for drive times and stores the answers, so
/// they can be compared with the real drives later.
///
/// Only runs when the user has turned online estimates on. Each request
/// carries two points rounded to about 100 m (place centres, never raw
/// locations), and no name, account or history.
class Estimator {
  Estimator(this._store, this._providers, {this.osrmGap = const Duration(milliseconds: 1100)});

  final TripStore _store;
  final List<RouteProvider> _providers;

  /// OSRM's public server allows one request a second.
  final Duration osrmGap;

  /// Fixed estimates (OSRM, Google without traffic) for every pair of places
  /// driven between that doesn't have one yet. Returns how many were added.
  Future<int> fillTimeless() async {
    final data = await _store.learnData();
    final places = {for (final p in data.places) p.id: p};
    final have = {for (final e in await _store.estimates()) (e.source, e.fromPlace, e.toPlace)};
    final pairs = {
      for (final t in data.trips)
        if (t.fromPlace case final from? when from != t.toPlace) (from, t.toPlace),
    };
    var added = 0;
    for (final provider in _providers.where((p) => p.source.timeless)) {
      for (final (from, to) in pairs) {
        if (have.contains((provider.source, from, to))) continue;
        final a = places[from];
        final b = places[to];
        if (a == null || b == null) continue;
        if (await _ask(provider, a, b, DateTime.now())) added++;
        if (provider.source == DriveSource.osrm) await Future<void>.delayed(osrmGap);
      }
    }
    return added;
  }

  /// Live traffic estimates on leaving the place of stay [stayId], for where
  /// the driver probably goes next. Returns how many were added.
  Future<int> atDeparture(int stayId, DateTime now) async {
    final live = _providers.where((p) => p.source == DriveSource.googleTraffic).firstOrNull;
    if (live == null) return 0;
    final from = await _store.placeOfStay(stayId);
    if (from == null) return 0;
    final data = await _store.learnData();
    final places = {for (final p in data.places) p.id: p};
    var added = 0;
    for (final to in likelyDestinations(data.trips, from, now)) {
      final a = places[from];
      final b = places[to];
      if (a == null || b == null) continue;
      if (await _ask(live, a, b, now)) added++;
    }
    return added;
  }

  Future<bool> _ask(RouteProvider provider, Place from, Place to, DateTime at) async {
    final a = LatLng(from.lat, from.lng);
    final b = LatLng(to.lat, to.lng);
    var ok = false, stopped = false;
    final watch = Stopwatch()..start();
    try {
      final r = await provider.route(a, b);
      watch.stop();
      // An answer, even "no route": the request worked.
      ok = true;
      if (r == null) return false;
      await _store.addEstimate(
        Estimate(
          source: provider.source,
          fromPlace: from.id,
          toPlace: to.id,
          askedAt: at,
          duration: r.duration,
          distanceM: r.distanceM,
        ),
      );
      return true;
    } on PrivateModeOn {
      stopped = true;
      return false;
    } on Object catch (e) {
      // Offline, a server error or a bad key: skip it, try again next time.
      debugPrint('SawAI drive times: ${provider.source.name}: $e');
      return false;
    } finally {
      // Logged whether it worked or not: either way it left the phone,
      // unless private mode stopped it.
      if (!stopped) {
        await _store.logSent(
          SentRecord(
            at: DateTime.now(),
            service: provider.source.name,
            payload: '${a.coarseLat},${a.coarseLng} → ${b.coarseLat},${b.coarseLng}',
            ok: ok,
            fromPlace: from.id,
            toPlace: to.id,
            took: watch.elapsed,
          ),
        );
      }
    }
  }
}
