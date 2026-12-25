import '../l10n/strings.dart';
import '../learn/learned.dart';
import '../learn/places.dart';
import '../stops/money.dart';
import 'local_parser.dart' show isQuestionWord, normalize;

/// A question with the driver's place names, times and amounts of money taken
/// out.
///
/// "Can I stop at Nour Pharmacy and still be home by 6?" becomes
/// "Can I stop at P1 and still be home by T1?". Only [text] may leave the
/// phone; the tokens are turned back into places and times here.
class Redacted {
  const Redacted(this.text, {this.places = const {}, this.times = const {}, this.money = const {}});

  final String text;

  /// "P1" → place id.
  final Map<String, int> places;

  /// "T1" → minutes after midnight.
  final Map<String, int> times;

  /// "M1" → dollars.
  final Map<String, double> money;
}

/// Replaces the driver's own place names ("Nour Pharmacy", "Place 3") with
/// P1, P2…, amounts of money with M1, M2…, clock times with T1, T2…, and any
/// other run of 3+ digits with #.
/// "Home" and "campus" stay: every driver has them, so they say nothing.
///
/// A name also counts without its Arabic marks ("دكان" for "دكّان"), and so does
/// any one word of it that isn't an ordinary one: "Nour" for "Nour Pharmacy".
///
/// A bare hour with no AM or PM is the next time it comes round: "by 6"
/// asked at 3 PM is 6 PM.
Redacted redact(String question, Learned learned, DateTime now) {
  var text = westernDigits(question).replaceAll(RegExp(r'\s+'), ' ').trim();

  // 1. Place names, longest first so "Place 12" goes before "Place 1".
  final aliases = <(String, int)>[];
  for (final p in learned.places.values) {
    final name = p.name?.trim();
    if (name != null && name.length >= 2) aliases.add((name, p.id));
    if (learned.kindOf(p.id) == PlaceKind.other) {
      final n = S.placeN(learned.numberOf(p.id));
      aliases
        ..add((n.en, p.id))
        ..add((n.ar, p.id));
    }
  }
  // Then its words. One that two places share says neither which.
  final words = <String, Set<int>>{};
  for (final (alias, id) in aliases) {
    for (final w in alias.split(RegExp(r'[^\p{L}\p{N}\p{M}]+', unicode: true))) {
      final plain = normalize(w);
      if (plain.length < 3 || w == alias) continue;
      if (_ordinary.contains(plain) || RegExp(r'^\d+$').hasMatch(plain)) continue;
      if (isQuestionWord(plain)) continue;
      (words[plain] ??= {}).add(id);
    }
  }
  aliases.sort((a, b) => b.$1.length.compareTo(a.$1.length));
  final places = <String, int>{};
  String placeToken(int id) {
    for (final e in places.entries) {
      if (e.value == id) return e.key;
    }
    return 'P${places.length + 1}';
  }

  for (final (alias, id) in [
    for (final (alias, id) in aliases) (alias, id as int?),
    for (final MapEntry(key: w, value: ids) in words.entries)
      (w, ids.length == 1 ? ids.single : null),
  ]) {
    // An Arabic name can carry a one-letter prefix: "بصيدلية نور".
    final re = RegExp(
      '(^|[^\\p{L}\\p{N}])([وفبلك]?)(${_anySpelling(alias)})(?![\\p{L}\\p{N}\\p{M}])',
      caseSensitive: false,
      unicode: true,
    );
    text = text.replaceAllMapped(re, (m) {
      if (id == null) return '${m[1]}${m[2]}#';
      final token = placeToken(id);
      places[token] = id;
      return '${m[1]}${m[2]}$token';
    });
  }

  // 2. Money, before times: "under 5" isn't five o'clock.
  final money = <String, double>{};
  text = text.replaceAllMapped(moneyPattern, (m) {
    final amount = dollarsIn(m as RegExpMatch);
    if (amount == null || amount == 0) return m[0]!;
    final token = 'M${money.length + 1}';
    money[token] = amount;
    return '${m[1]}$token';
  });

  // 3. Clock times.
  final times = <String, int>{};
  text = text.replaceAllMapped(_time, (m) {
    final rest = m.input.substring(m.end);
    if (_unit.hasMatch(rest)) return m[0]!; // "20 min" is a length, not a time
    final minutes = _minutes(int.parse(m[2]!), int.parse(m[3] ?? '0'), m[4], now);
    if (minutes == null) return m[0]!;
    final token = 'T${times.length + 1}';
    times[token] = minutes;
    return '${m[1]}$token';
  });

  // 4. Anything else that looks like a number worth hiding: a phone number,
  // a building number, coordinates.
  text = text.replaceAll(RegExp(r'\d[\d.,:]{2,}'), '#');
  return Redacted(text, places: places, times: times, money: money);
}

/// Matches [name] however its Arabic letters are written: with or without
/// marks, أ or ا, ة or ه, ى or ي. The parser reads them as one, too.
String _anySpelling(String name) {
  const same = {'ا': '[اأإآ]', 'ه': '[هة]', 'ي': '[يى]', "'": "['’]"};
  final out = StringBuffer();
  for (final c in normalize(name).runes.map(String.fromCharCode)) {
    out.write(switch (c) {
      ' ' => r'\s+',
      _ => same[c] ?? RegExp.escape(c),
    });
    if (c != ' ') out.write('[\u064B-\u0652\u0640]*');
  }
  return out.toString();
}

/// More words that a question may use for something other than a place, as
/// [normalize] writes them. Taking them out would only garble it.
final _ordinary = {
  ...'the and for from with near next new old big our your place way road street long day night '
          'morning evening open good best first last early before after tomorrow how what will could '
          'should does have get usual spot still there here back one two much many arrive going'
      .split(' '),
  ...'على علي الي من في عند قبل بعد مكان المكان طريق الطريق شارع وقت الوقت الصبح المسا هل كم وصل جديد الجديد'
      .split(' '),
};

/// ٦:٣٠ → 6:30.
String westernDigits(String s) {
  const arabic = '٠١٢٣٤٥٦٧٨٩', persian = '۰۱۲۳۴۵۶۷۸۹';
  final out = StringBuffer();
  for (final c in s.runes) {
    final ch = String.fromCharCode(c);
    final i = arabic.indexOf(ch), j = persian.indexOf(ch);
    out.write(i >= 0 ? '$i' : (j >= 0 ? '$j' : ch));
  }
  return out.toString();
}

final _time = RegExp(
  r'(^|[^\p{L}\p{N}:.])(\d{1,2})(?:[:.](\d{2}))?'
  r'(?:\s*(a\.?m\.?|p\.?m\.?|صباحًا|صباحا|الصبح|مساءً|مساء|المسا|بالليل|العصر|الظهر|ص|م))?'
  r'(?![\p{L}\p{N}])',
  caseSensitive: false,
  unicode: true,
);

final _unit = RegExp(
  r'^\s*(min|mins|minute|minutes|hr|hrs|hour|hours|h|km|kilomet|%|دقيقة|دقائق|دقايق|د|ساعة|ساعات|كم|كيلو)(?![\p{L}])',
  caseSensitive: false,
  unicode: true,
);

int? _minutes(int h, int m, String? suffix, DateTime now) {
  if (h > 23 || m > 59) return null;
  final s = suffix?.toLowerCase().replaceAll('.', '');
  const pm = {'pm', 'م', 'مساء', 'مساءً', 'المسا', 'بالليل', 'العصر', 'الظهر'};
  const am = {'am', 'ص', 'صباحا', 'صباحًا', 'الصبح'};
  if (pm.contains(s)) return (h % 12 + 12) * 60 + m;
  if (am.contains(s)) return (h % 12) * 60 + m;
  if (h >= 13 || h == 0 || h == 12) return h * 60 + m;
  // No AM or PM: the next time it comes round, allowing for half an hour
  // ago ("will I make it by 4?" at 4:10).
  final nowMin = now.hour * 60 + now.minute;
  final morning = h * 60 + m, evening = morning + 12 * 60;
  if (morning >= nowMin - 30) return morning;
  if (evening >= nowMin - 30) return evening;
  return morning;
}
