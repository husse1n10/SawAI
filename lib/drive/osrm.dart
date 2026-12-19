import 'dart:convert';

import 'package:http/http.dart' as http;

import 'route_time.dart';

/// OpenStreetMap routing through OSRM. No key and no traffic.
///
/// The public demo server allows reasonable non-commercial use at no more
/// than one request a second, with no uptime promise. Fine for comparing on
/// one driver's data; a real deployment would run its own server.
class OsrmProvider implements RouteProvider {
  OsrmProvider(this._http, {this.baseUrl = 'https://router.project-osrm.org'});

  final http.Client _http;
  final String baseUrl;

  @override
  DriveSource get source => DriveSource.osrm;

  @override
  Future<RouteTime?> route(LatLng from, LatLng to) async {
    // OSRM takes longitude first.
    final uri = Uri.parse(
      '$baseUrl/route/v1/driving/'
      '${from.coarseLng},${from.coarseLat};${to.coarseLng},${to.coarseLat}'
      '?overview=false',
    );
    final res = await _http.get(uri, headers: {'User-Agent': userAgent}).timeout(requestTimeout);
    final Object? body;
    try {
      body = jsonDecode(res.body);
    } on FormatException {
      throw RouteError('osrm ${res.statusCode}: not JSON');
    }
    final code = body is Map ? body['code'] : null;
    // No road near one of the points, or no road between them.
    if (code == 'NoRoute' || code == 'NoSegment') return null;
    if (res.statusCode != 200 || code != 'Ok' || body is! Map) {
      throw RouteError('osrm ${res.statusCode}: $code');
    }
    final routes = body['routes'] as List;
    if (routes.isEmpty) return null;
    final r = routes.first as Map;
    return RouteTime(
      Duration(milliseconds: ((r['duration'] as num) * 1000).round()),
      distanceM: (r['distance'] as num).toDouble(),
    );
  }
}
