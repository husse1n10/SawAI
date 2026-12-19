/// Where a drive-time estimate comes from.
enum DriveSource {
  /// The driver's own earlier drives between the same two places. Worked
  /// out on the phone; nothing is sent.
  history,

  /// OpenStreetMap routing through OSRM. Free, no traffic.
  osrm,

  /// Google Routes without traffic.
  google,

  /// Google Routes with live traffic, asked at the moment of leaving.
  googleTraffic;

  /// The same answer whenever it's asked, so one request per pair of places
  /// is enough.
  bool get timeless => this == osrm || this == google;
}

class LatLng {
  const LatLng(this.lat, this.lng);

  final double lat;
  final double lng;

  /// Three decimals, about 100 m. Close enough to route from, and the exact
  /// door is never sent.
  String get coarseLat => lat.toStringAsFixed(3);
  String get coarseLng => lng.toStringAsFixed(3);
}

class RouteTime {
  const RouteTime(this.duration, {this.distanceM});

  final Duration duration;
  final double? distanceM;
}

class RouteError implements Exception {
  RouteError(this.message);

  final String message;

  @override
  String toString() => 'RouteError: $message';
}

/// An online routing service.
abstract interface class RouteProvider {
  DriveSource get source;

  /// Driving time from [from] to [to], leaving now. Null when the service
  /// finds no route. Throws [RouteError] or a network error otherwise.
  Future<RouteTime?> route(LatLng from, LatLng to);
}

/// Identifies the app to the routing servers, as OSRM's usage policy asks.
const userAgent = 'SawAI/0.3 (student research prototype)';

const requestTimeout = Duration(seconds: 15);
