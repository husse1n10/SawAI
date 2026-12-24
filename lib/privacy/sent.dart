/// [SentRecord.service] for a stop handed to the driver's own map app. SawAI
/// sends nothing then, but the stop's location leaves it.
const mapAppService = 'mapApp';

/// One request that left the phone, kept so the Privacy tab can show
/// exactly what was sent, and to whom.
class SentRecord {
  const SentRecord({
    this.id = 0,
    required this.at,
    required this.service,
    required this.payload,
    required this.ok,
    this.fromPlace,
    this.toPlace,
    this.took,
  });

  final int id;
  final DateTime at;

  /// Who it went to: a `DriveSource` name for drive times.
  final String service;

  /// Everything in the request that came from the phone, besides the
  /// service's address: for drive times, two points rounded to about 100 m.
  final String payload;

  /// False when the request failed. It was still sent.
  final bool ok;

  /// The places the points belong to, for showing names instead of numbers.
  final int? fromPlace;
  final int? toPlace;

  /// Until the answer, or until it failed. Null for requests from before
  /// this was kept.
  final Duration? took;
}
