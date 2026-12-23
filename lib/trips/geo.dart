import 'dart:math' as math;

/// One location reading from the phone.
class Fix {
  const Fix({
    required this.time,
    required this.lat,
    required this.lng,
    required this.accuracy,
    this.speed = -1,
    this.mocked = false,
  });

  final DateTime time;
  final double lat;
  final double lng;

  /// Horizontal accuracy in metres (smaller is better).
  final double accuracy;

  /// Ground speed in m/s from the GPS, or negative when unknown.
  final double speed;

  /// Android says an app made this up. Not stored.
  final bool mocked;

  Map<String, Object> toRow() => {
    't': time.millisecondsSinceEpoch,
    'lat': lat,
    'lng': lng,
    'acc': accuracy,
    'speed': speed,
  };

  factory Fix.fromRow(Map<String, Object?> r) => Fix(
    time: DateTime.fromMillisecondsSinceEpoch(r['t']! as int),
    lat: (r['lat']! as num).toDouble(),
    lng: (r['lng']! as num).toDouble(),
    accuracy: (r['acc']! as num).toDouble(),
    speed: (r['speed']! as num).toDouble(),
  );
}

/// Great-circle distance in metres.
double distanceM(double lat1, double lng1, double lat2, double lng2) {
  const r = 6371000.0;
  double rad(double d) => d * math.pi / 180;
  final dLat = rad(lat2 - lat1);
  final dLng = rad(lng2 - lng1);
  final a =
      math.sin(dLat / 2) * math.sin(dLat / 2) +
      math.cos(rad(lat1)) * math.cos(rad(lat2)) * math.sin(dLng / 2) * math.sin(dLng / 2);
  return 2 * r * math.asin(math.min(1, math.sqrt(a)));
}

double fixDistanceM(Fix a, Fix b) => distanceM(a.lat, a.lng, b.lat, b.lng);
