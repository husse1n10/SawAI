import 'package:flutter/services.dart';

import '../ask/answer.dart' show suggestedStop, suggestionTitle;
import '../l10n/strings.dart';
import '../learn/learned.dart';
import '../learn/places.dart';
import '../suggest/engine.dart';
import '../suggest/plan.dart';
import '../suggest/record.dart';

/// Set up by `SawaiApp.kt` in the recording service's own engine; the
/// notification itself is in `SuggestionNotice.kt`.
const _channel = MethodChannel('sawai/suggestion');

/// Shows a suggestion as its own notification, with a sound and a pop-up.
/// The recording notification can't do that: Android keeps it silent, and
/// it has to be, as it is there all day.
///
/// It goes away by itself when the suggestion has had its time.
Future<void> showSuggestionNotice(
  int id,
  Suggestion s,
  Learned l, {
  required DateTime now,
  required bool arabic,
}) {
  String t(Bi b) => arabic ? b.ar : b.en;
  final home = l.kindOf(s.dest) == PlaceKind.home;
  final time = clockBi(s.promised.hour * 60 + s.promised.minute);
  return _call('show', {
    'id': id,
    'title': t(suggestionTitle(s.stop, s.shop, l)),
    'text': t(S.suggestShort(home ? null : l.label(s.dest), time)),
    'add': t(S.addStop),
    'straight': t(home ? S.goStraightHome : S.goStraight),
    // What it says after "Add stop".
    'addedTitle': t(S.yourStop(suggestedStop(s.stop, s.shop, l))),
    'addedText': t(S.withThisStop(home ? null : l.label(s.dest), time)),
    'directions': t(S.directions),
    'forMs': s.departAt.add(speakAfter).difference(now).inMilliseconds,
  });
}

/// Takes it back: answered, driving, or recording stopped.
Future<void> hideSuggestionNotice() => _call('hide');

/// [answered] is called when the driver taps a button on the notification.
void onSuggestionAnswer(void Function(int id, SuggestionResponse response)? answered) {
  _channel.setMethodCallHandler(
    answered == null
        ? null
        : (call) async {
            if (call.method != 'answer') return;
            if (call.arguments case {'id': final int id, 'answer': final String answer}) {
              final response = SuggestionResponse.values.asNameMap()[answer];
              if (response != null) answered(id, response);
            }
          },
  );
}

Future<void> _call(String method, [Object? arguments]) async {
  try {
    await _channel.invokeMethod<void>(method, arguments);
  } on MissingPluginException {
    // Not on Android.
  } on PlatformException {
    // The suggestion is on Home all the same.
  }
}
