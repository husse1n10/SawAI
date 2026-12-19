import 'package:material_ui/material_ui.dart';

/// A short piece of text in English and Arabic.
///
/// The prototype keeps both languages side by side so every string
/// (UI labels and mock data) can be checked in one place.
class Bi {
  const Bi(this.en, this.ar);

  /// Same text in both languages (names, numbers, user input).
  const Bi.same(String text) : en = text, ar = text;

  final String en;
  final String ar;

  String of(BuildContext context) => isArabic(context) ? ar : en;
}

bool isArabic(BuildContext context) => Localizations.localeOf(context).languageCode == 'ar';

extension BiContext on BuildContext {
  String tr(Bi text) => text.of(this);
  bool get isAr => isArabic(this);
  bool get isRtl => Directionality.of(this) == TextDirection.rtl;
}

/// Formats minutes-since-midnight as a 12-hour clock, e.g. "5:55".
String clock(int minutes) {
  final h24 = (minutes ~/ 60) % 24;
  final m = minutes % 60;
  final h12 = h24 % 12 == 0 ? 12 : h24 % 12;
  return '$h12:${m.toString().padLeft(2, '0')}';
}

/// "4:35 PM" / "4:35 م".
String clockWithPeriod(BuildContext context, int minutes) =>
    clockFor(minutes, arabic: context.isAr);

/// [clockWithPeriod] without a context, for the recording notification.
String clockFor(int minutes, {required bool arabic}) {
  final pm = (minutes ~/ 60) % 24 >= 12;
  final period = arabic ? (pm ? 'م' : 'ص') : (pm ? 'PM' : 'AM');
  return '${clock(minutes)} $period';
}

/// The same clock time in both languages.
Bi clockBi(int minutes) => Bi(clockFor(minutes, arabic: false), clockFor(minutes, arabic: true));

/// Quotes a phrase: “like this” in English, «هكذا» in Arabic.
String quoted(BuildContext context, String text) => context.isAr ? '«$text»' : '“$text”';
