import 'dart:convert';

import 'package:http/http.dart' as http;

import '../privacy/sent.dart';
import 'redact.dart';

/// The SawAI server's address, given at build time:
/// `--dart-define=SAWAI_SERVER=https://…`. Empty means there is none, and
/// everything stays on the phone.
const serverUrl = String.fromEnvironment('SAWAI_SERVER');

/// Talks to the SawAI server. Every request is logged on the phone, sent or
/// failed, with exactly what it carried.
class SawaiServer {
  SawaiServer(this.base, {required this.log, http.Client? client})
    : _client = client ?? http.Client();

  final String base;
  final Future<void> Function(SentRecord) log;
  final http.Client _client;

  /// Service names in the log.
  static const askService = 'ask', listService = 'list';

  /// Asks the server which question this is. Sends only the redacted text.
  /// Null when it can't answer; the phone's own parser takes over.
  Future<Map<String, Object?>?> parse(Redacted r, {required String lang}) async {
    var ok = false;
    final watch = Stopwatch()..start();
    try {
      final res = await _client
          .post(
            Uri.parse('$base/v1/parse'),
            headers: {'content-type': 'application/json'},
            body: jsonEncode({'q': r.text, 'lang': lang}),
          )
          .timeout(const Duration(seconds: 10));
      if (res.statusCode != 200) return null;
      final j = jsonDecode(utf8.decode(res.bodyBytes));
      ok = true;
      return j is Map<String, Object?> ? j : null;
    } catch (_) {
      return null;
    } finally {
      await log(
        SentRecord(
          at: DateTime.now(),
          service: askService,
          payload: r.text,
          ok: ok,
          took: watch.elapsed,
        ),
      );
    }
  }

  /// Downloads a list that is the same for everyone ("offers",
  /// "pois/pharmacy"). Sends nothing about the driver. [body] is null when
  /// the list hasn't changed since [etag]; the result is null on failure.
  Future<({String? body, String? etag})?> download(String name, {String? etag}) async {
    var ok = false;
    final watch = Stopwatch()..start();
    try {
      final res = await _client
          .get(Uri.parse('$base/v1/$name'), headers: {'if-none-match': ?etag})
          .timeout(const Duration(seconds: 30));
      ok = res.statusCode == 200 || res.statusCode == 304;
      if (res.statusCode == 304) return (body: null, etag: etag);
      if (res.statusCode != 200) return null;
      return (body: utf8.decode(res.bodyBytes), etag: res.headers['etag']);
    } catch (_) {
      return null;
    } finally {
      await log(
        SentRecord(
          at: DateTime.now(),
          service: listService,
          payload: name,
          ok: ok,
          took: watch.elapsed,
        ),
      );
    }
  }
}
