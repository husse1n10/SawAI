import '../stops/poi.dart';
import 'question.dart';
import 'redact.dart';

/// Picks the question type on the phone, from keywords in English, Arabic
/// and some Lebanese Arabizi. Used when online understanding is off, and
/// when the server can't be reached. It returns the same shape as the
/// server (see [resolve]).
///
/// It covers the common ways of asking. Free-form or mixed-dialect
/// questions are what the online parser is for.
Map<String, Object?> parseLocally(Redacted r, {required DateTime now}) {
  final t = ' ${normalize(r.text)} ';
  bool has(List<RegExp> words) => words.any((w) => w.hasMatch(t));

  final category = [
    for (final MapEntry(key: c, value: words) in _categories.entries)
      if (has(words)) c,
  ].firstOrNull;

  // Places, as tokens or as "home"/"campus", and their role.
  final tokens = [for (final m in _token.allMatches(t)) 'P${m[1]}'];
  String? cued(RegExp cue) {
    final m = cue.firstMatch(t);
    return m == null ? null : 'P${m[1] ?? m[2]}';
  }

  final destToken = cued(_toToken), fromToken = cued(_fromToken);
  final fromWord = _fromKind.firstMatch(t)?[1];
  final fromKind = fromWord == null ? null : (_isHome(fromWord) ? 'home' : 'campus');
  int at(List<RegExp> words) =>
      [for (final w in words) w.firstMatch(t)?.start ?? 1 << 30].reduce((a, b) => a < b ? a : b);
  final kinds = [
    for (final (k, words) in [('home', _home), ('campus', _campus)])
      if (k != fromKind && at(words) < 1 << 30) (k, at(words)),
  ]..sort((a, b) => a.$2.compareTo(b.$2));
  final kindsInOrder = [for (final (k, _) in kinds) k];
  final others = [
    for (final x in tokens)
      if (x != destToken && x != fromToken) x,
  ];
  final to = destToken ?? kindsInOrder.firstOrNull;
  final from = fromToken ?? fromKind;
  final byMatch = _timeToken.firstMatch(t);
  final by = byMatch == null ? null : 'T${byMatch[1]}';

  Map<String, Object?> q(Ask ask, {String? place, String? dest}) => {
    'ask': ask.name,
    'place': place,
    'to': dest,
    'by': by,
    'category': category?.name,
    'weekday': _weekday(t, now),
  };

  if (has(_sent)) return q(Ask.sent);
  if (has(_why) && has(_quiet)) return q(Ask.whyQuiet);
  if (has(_offers)) return q(Ask.offers);
  if (has(_usual)) {
    // "When do I usually leave campus for home?": the first place named is
    // where from, unless "from" says otherwise.
    final origin = from ?? others.firstOrNull ?? kindsInOrder.firstOrNull;
    final rest = [...kindsInOrder.where((k) => k != origin), ...others.where((x) => x != origin)];
    return q(Ask.usual, place: origin, dest: destToken ?? rest.firstOrNull);
  }
  if ((has(_today) && has(_todayWhat)) || has(_whereWent)) return q(Ask.today);
  if (has(_stop) && (others.isNotEmpty || category != null)) {
    return q(Ask.canStop, place: others.firstOrNull, dest: to);
  }
  if (has(_whenLeave) || (has(_when) && has(_leave))) {
    return q(Ask.whenLeave, dest: to ?? others.firstOrNull);
  }
  if (category != null) return q(Ask.findStop, dest: to);
  if (has(_onTime) || by != null) return q(Ask.onTime, dest: to ?? others.firstOrNull);
  if (has(_howLong)) return q(Ask.driveTime, place: from, dest: to ?? others.firstOrNull);
  return q(Ask.help);
}

/// Lower case, and one spelling for Arabic letters that are often written
/// interchangeably (أ إ آ → ا, ة → ه, ى → ي), without diacritics.
String normalize(String s) => s
    .toLowerCase()
    .replaceAll(RegExp('[\u064B-\u0652\u0640]'), '')
    .replaceAll(RegExp('[أإآ]'), 'ا')
    .replaceAll('ة', 'ه')
    .replaceAll('ى', 'ي')
    .replaceAll('’', "'");

/// English and Arabizi words match whole words; Arabic matches inside words,
/// so prefixes like ال، ب، ل، و still match.
List<RegExp> _w(List<String> words) => [
  for (final w in words)
    RegExp(
      RegExp(r'^[\x00-\x7F]+$').hasMatch(w) ? '(?<![a-z0-9])${RegExp.escape(w)}(?![a-z])' : w,
      unicode: true,
    ),
];

bool _isHome(String w) => _home.any((r) => r.hasMatch(' $w '));

/// The kind of food a question names, or null.
Food? foodIn(String text) {
  final t = ' ${normalize(text)} ';
  for (final MapEntry(key: food, value: words) in _foods.entries) {
    if (words.any((w) => w.hasMatch(t))) return food;
  }
  return null;
}

/// Whether a question needs [word]: it names a kind of shop, home, campus or a
/// day, which every driver has, or it is another word the parser looks for.
bool isQuestionWord(String word) {
  final t = normalize(word);
  return _spoken.contains(t) ||
      _categories.values.any((words) => words.any((w) => w.hasMatch(t))) ||
      _weekday(t, DateTime(2027)) != null;
}

/// Every word of every list the parser looks for.
final _spoken = {
  for (final words in [
    ..._categories.values, _home, _campus, _sent, _why, _quiet, _offers, _usual, _today, //
    _todayWhat, _whereWent, _stop, _whenLeave, _when, _leave, _onTime, _howLong,
  ])
    for (final w in words)
      // What [_w] puts around a word has no three letters in a row.
      for (final m in RegExp(r'[\p{L}\p{N}]{3,}', unicode: true).allMatches(w.pattern)) m[0]!,
};

final _categories = {
  Category.pharmacy: _w([
    'pharmacy', 'pharmacies', 'drugstore', 'chemist', 'medicine', 'meds', //
    'saydaliyye', 'saydalie', 'saydaliye', 'صيدلي', 'دوا',
  ]),
  Category.fuel: _w([
    'fuel', 'gas', 'petrol', 'benzine', 'benzin', 'fill up', 'filling station', //
    'بنزين', 'وقود', 'محطه', 'محروقات',
  ]),
  Category.bakery: _w([
    'bakery', 'bakeries', 'bread', 'manousheh', 'manoushe', 'man2oushe', 'mana2ish', 'furn', //
    'فرن', 'خبز', 'مناقيش', 'منقوشه', 'معجنات',
  ]),
  Category.cafe: _w([
    'coffee', 'cafe', 'café', 'espresso', 'latte', 'ahwe', '2ahwe', //
    'قهوه', 'كافيه', 'مقهي',
  ]),
  Category.atm: _w(['atm', 'cash', 'bank', 'صراف', 'مصرف', 'بنك', 'كاش']),
  Category.supermarket: _w([
    'supermarket', 'grocery', 'groceries', 'market', 'dekkene', //
    'سوبرماركت', 'سوبر ماركت', 'ماركت', 'دكان', 'بقاله',
  ]),
  // The last one: "coffee and something to eat" is a café.
  Category.food: [
    ..._w([
      'food', 'eat', 'eating', 'lunch', 'dinner', 'meal', 'meals', 'restaurant', 'restaurants', //
      'hungry', 'snack', 'takeaway', 'mat3am', 'akel', 'ekol', 'ekel', 'je3an', 'jou3an', 'ghada',
      '3asha', 'مطعم', 'مطاعم', ' اكل', 'الاكل', 'ناكل', 'لاكل', 'باكل', 'جوعان', 'جائع', 'غداء',
      'عشاء', 'وجبه',
    ]),
    for (final words in _foods.values) ...words,
  ],
};

final _foods = {
  Food.pizza: _w(['pizza', 'pizzas', 'pizzeria', 'بيتزا']),
  Food.burgers: _w(['burger', 'burgers', 'hamburger', 'برغر', 'همبرغر', 'برجر']),
  Food.sandwiches: _w([
    'sandwich', 'sandwiches', 'shawarma', 'shawerma', 'falafel', 'wrap', 'wraps', //
    'شاورما', 'فلافل', 'سندويش', 'ساندويش',
  ]),
  Food.chicken: _w(['chicken', 'djej', 'دجاج', 'فروج']),
  Food.seafood: _w(['seafood', 'fish', 'samak', 'سمك']),
  Food.asian: _w(['asian', 'sushi', 'chinese', 'japanese', 'noodles', 'سوشي', 'صيني', 'ياباني']),
  Food.lebanese: _w([
    'lebanese', 'mezze', 'mezza', 'mashewe', 'grill', 'مشاوي', 'مازه', 'لبناني', //
  ]),
};

final _home = _w(['home', 'house', 'beit', 'el beit', 'lbeit', 'بيت', 'منزل']);
final _campus = _w([
  'campus', 'university', 'uni', 'college', 'jem3a', 'jam3a', 'جامعه', 'كليه', //
  'class', 'classes', 'lecture', 'lectures', 'محاضره', 'محاضرتي', 'محاضرات', //
]);

final _token = RegExp(r'(?<![a-z])p(\d)', unicode: true);
final _timeToken = RegExp(r'(?<![a-z])t(\d)', unicode: true);
final _toToken = RegExp(r'(?:\bto|towards|الي|لعند)\s+p(\d)|[لع]p(\d)', unicode: true);
final _fromToken = RegExp(r'(?:\bfrom|من)\s*p(\d)', unicode: true);
final _fromKind = RegExp(
  r'(?:\bfrom (?:the |my )?|من\s*(?:ال)?)(home|house|campus|university|uni|college|بيت|جامعه|كليه)',
  unicode: true,
);

final _sent = _w([
  'what did you send', 'what have you sent', 'sent', 'send', 'upload', 'privacy', 'share my', //
  'my data', 'ارسلت', 'بعتت', 'شو بعت', 'ماذا ارسل', 'خصوصيه', 'بياناتي', 'ترسل', 'ba3att',
]);
final _why = _w(['why', 'lesh', 'leh', 'leish', 'ليش', 'لماذا']);
final _quiet = _w([
  'quiet', 'silent', 'nothing', 'no suggestion', "didn't", 'did not', 'not suggest', //
  'say anything', 'ساكت', 'صامت', 'ما اقترحت', 'لم تقترح', 'ما قلت', 'ولا شي', 'سكوت',
  'ما في اقتراح',
]);
final _offers = _w([
  'offer', 'offers', 'deal', 'deals', 'discount', 'promo', 'coupon', 'sale', //
  'عرض', 'عروض', 'خصم', 'حسم', 'تخفيض', 'تنزيلات',
]);
final _usual = _w(['usually', 'normally', 'typically', 'عاده', 'عادتا', '3adatan', '3ade']);
final _today = _w(['today', 'lyom', 'el yom', 'اليوم']);
final _todayWhat = _w([
  'where', 'went', 'been', 'drove', 'did i', 'stops', 'وين', 'اين', 'رحت', 'ذهبت', 'زرت', //
  'عملت', 'سقت',
]);
final _whereWent = _w(['where did i go', 'where have i been', 'وين رحت', 'اين ذهبت']);
final _stop = _w([
  'can i stop',
  'can i get',
  'and still',
  'stop at',
  'stop by',
  'stop for',
  'time to stop',
  'quick stop',
  'grab', //
  'pick up', 'swing by', 'pass by', 'اتوقف', 'وقف', 'مر علي', 'مر ع', 'امر', 'مرق', 'w2af',
  '2of', 'mer2',
]);
final _whenLeave = _w([
  'when should i leave', 'when do i need to leave', 'when do i have to leave', 'when must i', //
  'what time should i leave', 'when to leave', 'latest i can leave', 'when should i go',
]);
final _when = _w(['متي', 'ايمتي', 'امتي', 'emta', 'aymta', 'imta']);
final _leave = _w(['لازم', 'انطلق', 'اغادر', 'اطلع', 'امشي', 'فل', 'fell', 'tla3', 'emshe']);
final _onTime = _w([
  'on time', 'make it', 'be home by', 'get home by', 'be at', 'arrive by', 'be there by', //
  'in time', 'late', 'بالوقت', 'بالموعد', 'في الموعد', 'بوقتي', 'الحق', 'لحق', 'بوصل', 'اوصل',
  'متاخر', 'اتاخر', 'l7a2', 'wsel', 'علي الوقت', 'عالوقت',
]);
final _howLong = _w([
  'how long', 'how much time', 'how far', 'drive time', 'how many minutes', //
  'قديش',
  'كم يلزم',
  'اديش',
  'كم وقت',
  'كم دقيقه',
  'كم ساعه',
  'بدها',
  'تستغرق',
  'ياخذ',
  'adesh',
  '2adesh',
]);

int? _weekday(String t, DateTime now) {
  const names = [
    ['monday', 'mondays', 'الاثنين', 'tanen'],
    ['tuesday', 'tuesdays', 'الثلاثاء', 'talata'],
    ['wednesday', 'wednesdays', 'الاربعاء', 'arb3a'],
    ['thursday', 'thursdays', 'الخميس', 'khamis'],
    ['friday', 'fridays', 'الجمعه', 'jom3a'],
    ['saturday', 'saturdays', 'السبت', 'sabet'],
    ['sunday', 'sundays', 'الاحد', 'a7ad'],
  ];
  for (final (i, words) in names.indexed) {
    if (_w(words).any((w) => w.hasMatch(t))) return i + 1;
  }
  if (_w(['tomorrow', 'بكره', 'غدا', 'bukra']).any((w) => w.hasMatch(t))) {
    return now.weekday % 7 + 1;
  }
  return null;
}
