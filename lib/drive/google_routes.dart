import 'dart:convert';

import 'package:http/http.dart' as http;

import 'osrm.dart';
import 'route_time.dart';

/// The Google Routes API key, given at build time:
/// `flutter run --dart-define=GOOGLE_ROUTES_KEY=...`. Empty means Google is
/// not used. It is never stored in the repository.
const googleRoutesKey = String.fromEnvironment('GOOGLE_ROUTES_KEY');

/// Google Routes `computeRoutes`, with or without live traffic.
///
/// Without traffic it is billed as Essentials; with traffic as Pro, which
/// has a smaller free allowance. Leaving `departureTime` out means "now";
/// Google refuses a past time for driving, so traffic estimates can only be
/// taken live.
class GoogleRoutesProvider implements RouteProvider {
  GoogleRoutesProvider(this._http, this._key, {required this.traffic});

  final http.Client _http;
  final String _key;
  final bool traffic;

  static final _url = Uri.parse('https://routes.googleapis.com/directions/v2:computeRoutes');

  @override
  DriveSource get source => traffic ? DriveSource.googleTraffic : DriveSource.google;

  @override
  Future<RouteTime?> route(LatLng from, LatLng to) async {
    Map<String, Object> point(LatLng p) => {
      'location': {
        'latLng': {'latitude': double.parse(p.coarseLat), 'longitude': double.parse(p.coarseLng)},
      },
    };
    final res = await _http
        .post(
          _url,
          headers: {
            'Content-Type': 'application/json',
            'X-Goog-Api-Key': _key,
            // Required: only what is used, which also keeps the price down.
            'X-Goog-FieldMask': 'routes.duration,routes.distanceMeters',
            'User-Agent': userAgent,
          },
          body: jsonEncode({
            'origin': point(from),
            'destination': point(to),
            'travelMode': 'DRIVE',
            'routingPreference': traffic ? 'TRAFFIC_AWARE' : 'TRAFFIC_UNAWARE',
          }),
        )
        .timeout(requestTimeout);
    final Object? body;
    try {
      body = jsonDecode(res.body);
    } on FormatException {
      throw RouteError('google ${res.statusCode}: not JSON');
    }
    if (res.statusCode != 200 || body is! Map) {
      final error = body is Map ? body['error'] : null;
      final message = error is Map ? error['message'] : null;
      throw RouteError('google ${res.statusCode}: ${message ?? 'error'}');
    }
    // An empty response means no route.
    final routes = body['routes'] as List?;
    if (routes == null || routes.isEmpty) return null;
    final r = routes.first as Map;
    return RouteTime(
      parseGoogleDuration(r['duration'] as String),
      distanceM: (r['distanceMeters'] as num?)?.toDouble(),
    );
  }
}

/// Google writes durations as seconds with an "s": "165s", "3.5s".
Duration parseGoogleDuration(String s) {
  if (!s.endsWith('s')) throw RouteError('google: bad duration "$s"');
  final secs = double.parse(s.substring(0, s.length - 1));
  return Duration(milliseconds: (secs * 1000).round());
}

/// Every online provider this build can use.
List<RouteProvider> onlineProviders(http.Client client, {String key = googleRoutesKey}) => [
  OsrmProvider(client),
  if (key.isNotEmpty) ...[
    GoogleRoutesProvider(client, key, traffic: false),
    GoogleRoutesProvider(client, key, traffic: true),
  ],
];
