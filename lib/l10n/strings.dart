import '../stops/money.dart';
import '../stops/poi.dart';
import 'bi.dart';

export 'bi.dart';

/// Every UI string, English + Arabic, grouped by screen.
///
/// Arabic copy uses verbal nouns for buttons and gender-neutral sentences,
/// the usual convention in Arabic interfaces.
abstract final class S {
  // ── Common ──────────────────────────────────────────────────────────
  static const back = Bi('Back', 'رجوع');
  static const cancel = Bi('Cancel', 'إلغاء');
  static const delete = Bi('Delete', 'حذف');
  static const km = Bi('km', 'كم');

  /// "1 h 10 min" / "1 س 10 د", with no-break spaces.
  static Bi duration(Duration d) {
    final minutes = d.inMinutes;
    final h = minutes ~/ 60;
    final m = minutes % 60;
    // No-break spaces: "1 h 10 min" never splits across lines.
    const nb = '\u00A0';
    if (h == 0) return Bi('$m${nb}min', '$m$nbد');
    if (m == 0) return Bi('$h${nb}h', '$h$nbس');
    return Bi('$h${nb}h$nb$m${nb}min', '$h$nbس$nb$m$nbد');
  }

  /// "800 m", "4 km": rounded, for "about".
  static Bi distance(double metres) {
    const nb = '\u00A0';
    final m = (metres / 50).round() * 50;
    if (m < 1000) return Bi('$m${nb}m', '$m$nbم');
    final k = (metres / 1000).round();
    return Bi('$k$nb${km.en}', '$k$nb${km.ar}');
  }

  // ── Trip logger ─────────────────────────────────────────────────────
  static const loggerTitle = Bi('Trip logger', 'مسجّل الرحلات');
  static const loggerSub = Bi(
    'Records where you drive and stop, so SawAI can learn your routines.',
    'يسجّل أين تقود وأين تتوقف، ليتعلّم SawAI روتينك.',
  );
  static const recording = Bi('Recording', 'التسجيل قيد التشغيل');
  static const off = Bi('Off', 'متوقف');
  static const moving = Bi('moving', 'في حركة');
  static const atAStop = Bi('at a stop', 'في توقف');
  static const waitingForGps = Bi('waiting for GPS', 'بانتظار GPS');
  static const locationIsOff = Bi('location is off', 'خدمة الموقع متوقفة');
  static const locationIsUnsure = Bi('location can’t be right', 'الموقع غير صحيح');
  static const startRecording = Bi('Start recording', 'بدء التسجيل');
  static const stopRecording = Bi('Stop', 'إيقاف');
  static Bi lastFix(String t) => Bi('Last location $t', 'آخر موقع $t');
  static Bi todayCounts(int fixes, int stops, int drives) => Bi(
    '$fixes locations · $stops stops · $drives drives today',
    '$fixes موقعًا · $stops توقفات · $drives رحلات اليوم',
  );
  static const today = Bi('Today', 'اليوم');
  static const nothingYet = Bi(
    'Nothing yet. Start recording and go about your day.',
    'لا شيء بعد. ابدأ التسجيل وتابع يومك كالمعتاد.',
  );
  static const stop = Bi('Stop', 'توقف');
  static const stillHere = Bi('still here', 'ما زلت هنا');
  static const drive = Bi('Drive', 'قيادة');
  static const walk = Bi('Walk', 'مشي');
  static const yourData = Bi('Your data', 'بياناتك');
  static const exportData = Bi('Export as CSV', 'تصدير بصيغة CSV');
  static const exportSub = Bi(
    'Locations, stops, drives and estimates',
    'المواقع والتوقفات والرحلات والتقديرات',
  );
  static const deleteAll = Bi('Delete all trip data', 'حذف كل بيانات الرحلات');
  static const deleteConfirmTitle = Bi('Delete all trip data?', 'حذف كل بيانات الرحلات؟');
  static const deleteConfirmBody = Bi(
    'This removes every recorded location, stop and drive, and your class schedule, from this '
        'phone. It can’t be undone.',
    'يحذف هذا كل المواقع والتوقفات والرحلات المسجّلة وجدول محاضراتك من هذا الهاتف. لا يمكن '
        'التراجع عن ذلك.',
  );
  static const deleted = Bi('Trip data deleted', 'تم حذف بيانات الرحلات');
  static const storedHere = Bi(
    'Everything is stored encrypted on this phone. Nothing is uploaded unless you turn on one '
        'of the switches above.',
    'كل شيء محفوظ مشفّرًا على هذا الهاتف. لا يُرفع أي شيء إلا إذا فعّلت أحد الخيارات أعلاه.',
  );
  static const needLocation = Bi(
    'SawAI needs location access to record trips. You can allow it in Settings.',
    'يحتاج SawAI إلى الوصول إلى الموقع لتسجيل الرحلات. يمكنك السماح بذلك من الإعدادات.',
  );
  static const locationOff = Bi(
    'Location is turned off on this phone. Turn it on to record trips.',
    'خدمة الموقع متوقفة على هذا الهاتف. شغّلها لتسجيل الرحلات.',
  );
  static const locationUnsure = Bi(
    'Your phone says it’s somewhere you can’t have driven to. GPS is probably being disturbed, so '
        'SawAI isn’t using it. It goes on by itself when the location makes sense again. If you '
        'did travel, stop recording and start it again.',
    'يقول هاتفك إنه في مكان لا يمكن أن تكون قد وصلت إليه بالسيارة. على الأرجح هناك تشويش على '
        'GPS، لذا لا يستخدمه SawAI. يتابع وحده حين يعود الموقع منطقيًا. إن كنت قد سافرت فعلًا، '
        'فأوقف التسجيل ثم ابدأه من جديد.',
  );
  static const openSettings = Bi('Open Settings', 'فتح الإعدادات');
  static const startFailed = Bi(
    'Recording didn’t start. Try again, or restart the phone.',
    'لم يبدأ التسجيل. حاول مرة أخرى، أو أعد تشغيل الهاتف.',
  );

  // ── Places and routines ─────────────────────────────────────────────
  static const learnedTitle = Bi('What SawAI learned', 'ما تعلّمه SawAI');
  static const learnedSub = Bi(
    'From your recorded trips, on this phone only.',
    'من رحلاتك المسجّلة، على هذا الهاتف فقط.',
  );
  static const learnedEmpty = Bi(
    'Needs about a week of trips',
    'يحتاج إلى أسبوع تقريبًا من الرحلات',
  );
  static Bi learnedCount(int places, int routines) => Bi(
    '${_en(places, 'place')} · ${_en(routines, 'routine')}',
    '${_ar(places, 'مكان واحد', 'مكانان', 'أماكن', 'مكانًا')} · '
        '${_ar(routines, 'عادة واحدة', 'عادتان', 'عادات', 'عادة')}',
  );
  static const routines = Bi('Routines', 'العادات');
  static const routinesAndPlaces = Bi('Routines and places', 'العادات والأماكن');
  static const places = Bi('Places', 'الأماكن');
  static const noRoutines = Bi(
    'No routines yet. SawAI needs about a week of trips to spot them.',
    'لا عادات بعد. يحتاج SawAI إلى أسبوع تقريبًا من الرحلات ليلاحظها.',
  );
  static Bi daysRecorded(int n) => Bi(
    'Recorded on ${_en(n, 'day')} so far.',
    'سُجّل في ${_ar(n, 'يوم واحد', 'يومين', 'أيام', 'يومًا')} حتى الآن.',
  );
  static const noPlaces = Bi('No places yet.', 'لا أماكن بعد.');
  static const home = Bi('Home', 'البيت');
  static const campus = Bi('Campus', 'الجامعة');
  static Bi placeN(int n) => Bi('Place $n', 'مكان $n');
  static Bi visits(int n) =>
      Bi(_en(n, 'visit'), _ar(n, 'زيارة واحدة', 'زيارتان', 'زيارات', 'زيارة'));
  static Bi seenOn(int n) =>
      Bi('Seen on ${_en(n, 'day')}', 'تكرّرت في ${_ar(n, 'يوم واحد', 'يومين', 'أيام', 'يومًا')}');

  /// For a kind of shop: [shops] is at least two.
  static Bi seenAtShops(int n, int shops) => Bi(
    '${seenOn(n).en}, at $shops different ones',
    '${seenOn(n).ar}، في ${_ar(shops, 'مكان واحد', 'مكانين مختلفين', 'أماكن مختلفة', 'مكانًا مختلفًا')}',
  );
  static const everyDay = Bi('Every day', 'كل يوم');
  static const weekdays = Bi('Weekdays', 'أيام الأسبوع');
  static const _dayEn = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
  static const _dayEnLong = [
    'Mondays',
    'Tuesdays',
    'Wednesdays',
    'Thursdays',
    'Fridays',
    'Saturdays',
    'Sundays',
  ];
  static const _dayAr = ['الاثنين', 'الثلاثاء', 'الأربعاء', 'الخميس', 'الجمعة', 'السبت', 'الأحد'];

  /// "Mon" / "الاثنين".
  static Bi weekdayShort(int weekday) => Bi(_dayEn[weekday - 1], _dayAr[weekday - 1]);

  /// Narrow enough for seven in a row: "Mon" / "ن".
  static Bi weekdayTiny(int weekday) =>
      Bi(_dayEn[weekday - 1], const ['ن', 'ث', 'ر', 'خ', 'ج', 'س', 'ح'][weekday - 1]);

  /// "Friday" / "الجمعة".
  static Bi weekdayName(int weekday) => Bi(
    const ['Monday', 'Tuesday', 'Wednesday', 'Thursday', 'Friday', 'Saturday', 'Sunday'][weekday -
        1],
    _dayAr[weekday - 1],
  );

  /// "Weekdays", "Fridays", "Mon, Wed".
  static Bi days(Set<int> weekdays) {
    if (weekdays.length == 7) return everyDay;
    final sorted = weekdays.toList()..sort();
    if (sorted.length == 5 && sorted.first == 1 && sorted.last == 5) return S.weekdays;
    if (sorted.length == 1) {
      return Bi(_dayEnLong[sorted.single - 1], 'أيام ${_dayAr[sorted.single - 1]}');
    }
    return Bi(
      sorted.map((d) => _dayEn[d - 1]).join(', '),
      sorted.map((d) => _dayAr[d - 1]).join('، '),
    );
  }

  static Bi leavesAround(String t) => Bi('leaves around $t', 'الانطلاق نحو $t');
  static Bi around(String t) => Bi('around $t', 'نحو $t');
  static Bi usually(Bi d) => Bi('usually ${d.en}', 'عادةً ${d.ar}');
  static Bi about(Bi d) => Bi('about ${d.en}', 'حوالى ${d.ar}');
  static const onWayHome = Bi('on the way home', 'في الطريق إلى البيت');
  static Bi onWayTo(Bi place) => Bi('on the way to ${place.en}', 'في الطريق إلى ${place.ar}');
  static const rename = Bi('Name this place', 'تسمية المكان');
  static const nameHint = Bi('e.g. Nour Pharmacy', 'مثلًا: صيدلية نور');
  static const nameHelp = Bi('Leave empty to let SawAI name it.', 'اتركه فارغًا ليسمّيه SawAI.');
  static const save = Bi('Save', 'حفظ');
  static const learnedFoot = Bi(
    'Learned on this phone from your own trips. Deleting trip data forgets all of it.',
    'تعلّمه SawAI على هذا الهاتف من رحلاتك. حذف بيانات الرحلات يمحو كل ذلك.',
  );

  // ── Drive times ─────────────────────────────────────────────────────
  static const driveTimes = Bi('Drive times', 'مدة القيادة');
  static const driveTimesRow = Bi('How close each estimate gets', 'مدى دقّة كل تقدير');
  static const driveTimesSub = Bi(
    'How close each estimate came to how long your drives really took.',
    'مدى قرب كل تقدير من المدة الفعلية لرحلاتك.',
  );
  static const accuracy = Bi('Accuracy', 'الدقة');
  static const srcHistory = Bi('Your past drives', 'رحلاتك السابقة');
  static const srcOsrm = Bi('OpenStreetMap', 'OpenStreetMap');
  static const srcGoogle = Bi('Google, without traffic', 'Google، من دون حركة السير');
  static const srcTraffic = Bi('Google, live traffic', 'Google، مع حركة السير');
  static const shortHistory = Bi('Past drives', 'رحلاتك السابقة');
  static const shortOsrm = Bi('OSM', 'OSM');
  static const shortGoogle = Bi('Google', 'Google');
  static const shortTraffic = Bi('Google traffic', 'Google مع السير');
  static Bi offBy(Duration d) => d.inMinutes < 1
      ? const Bi('Typically off by under a minute', 'الفرق المعتاد أقل من دقيقة')
      : Bi('Typically off by ${duration(d).en}', 'الفرق المعتاد ${duration(d).ar}');

  /// Which way a source leans: [bias] is estimate minus the real time.
  static Bi lean(Duration bias) {
    if (bias.inMinutes.abs() < 1) return const Bi('right on average', 'دقيق في المتوسط');
    final d = duration(bias.abs());
    return bias.isNegative
        ? Bi('usually ${d.en} too short', 'أقصر عادةً بـ${d.ar}')
        : Bi('usually ${d.en} too long', 'أطول عادةً بـ${d.ar}');
  }

  static Bi comparedOn(int n) => Bi(
    'Compared on ${_en(n, 'drive')}',
    'قورن على ${_ar(n, 'رحلة واحدة', 'رحلتين', 'رحلات', 'رحلة')}',
  );
  static const needsRepeat = Bi(
    'Needs a drive you’ve made before.',
    'يحتاج إلى رحلة سبق أن قمت بها.',
  );
  static const notComparedYet = Bi('No drives compared yet.', 'لم تُقارن أي رحلة بعد.');
  static const trafficWaiting = Bi(
    'Asked as you leave a place. None compared yet.',
    'يُطلب عند مغادرتك مكانًا. لم تُقارن أي رحلة بعد.',
  );
  static const onlineIsOff = Bi(
    'Off. Turn on the comparison below.',
    'متوقف. فعّل المقارنة أدناه.',
  );
  static const onlineIsPrivate = Bi(
    'Off while private mode is on.',
    'متوقفة ما دام الوضع الخاص مفعّلًا.',
  );
  static const needsKey = Bi(
    'Not set up: this build has no Google API key.',
    'غير مُعدّ: هذا الإصدار بلا مفتاح Google API.',
  );
  static const onlineTitle = Bi('Compare with online maps', 'المقارنة مع الخرائط على الإنترنت');
  static const onlineSub = Bi(
    'Sends the two ends of a drive, rounded to about 100 m. No name, account or history.',
    'يرسل طرفَي الرحلة مقرّبين إلى نحو 100 م، من دون اسم أو حساب أو سجلّ.',
  );
  static const checkingOnline = Bi('Checking online maps…', 'جارٍ التحقق من الخرائط على الإنترنت…');
  static const recentDrives = Bi('Recent drives', 'آخر الرحلات');
  static Bi took(Bi d) => Bi('took ${d.en}', 'استغرقت ${d.ar}');
  static const noEstimates = Bi('No estimates for this drive.', 'لا تقديرات لهذه الرحلة.');
  static const noDrivesYet = Bi(
    'No drives to compare yet. Drive times are compared once you’ve driven between two of your places.',
    'لا رحلات للمقارنة بعد. تُقارن المدة بعد أن تقود بين مكانين من أماكنك.',
  );
  static const driveTimesFoot = Bi(
    'Estimates from your past drives are worked out on this phone and never sent. '
        'Routes © OpenStreetMap contributors, through OSRM.',
    'تُحسب التقديرات من رحلاتك السابقة على هذا الهاتف ولا تُرسل. '
        'المسارات © مساهمو OpenStreetMap، عبر OSRM.',
  );

  // ── Suggestions ─────────────────────────────────────────────────────
  static Bi suggestTitle(Bi stop) => Bi('${stop.en} on your way', '${stop.ar} على طريقك');
  static Bi suggestKindTitle(Bi kind, Bi shop) =>
      Bi('${kind.en} on your way: ${shop.en}', '${kind.ar} على طريقك: ${shop.ar}');

  /// [dest] is null when it's home.
  static Bi suggestMessage(Bi stop, Bi? dest, Bi time) => dest == null
      ? Bi(
          'You can stop at ${stop.en} and still be home by ${time.en}.',
          'يمكنك التوقف عند ${stop.ar} والوصول إلى البيت قبل ${time.ar}.',
        )
      : Bi(
          'You can stop at ${stop.en} and still reach ${dest.en} by ${time.en}.',
          'يمكنك التوقف عند ${stop.ar} والوصول إلى ${dest.ar} قبل ${time.ar}.',
        );

  /// Shorter, for the notification, whose title already names the stop.
  static Bi suggestShort(Bi? dest, Bi time) => dest == null
      ? Bi(
          'You can stop and still be home by ${time.en}.',
          'يمكنك التوقف والوصول إلى البيت قبل ${time.ar}.',
        )
      : Bi(
          'You can stop and still reach ${dest.en} by ${time.en}.',
          'يمكنك التوقف والوصول إلى ${dest.ar} قبل ${time.ar}.',
        );

  /// [kind]: the stop is a habit at this kind of shop, and the one suggested
  /// is [awayM] metres down the road.
  static Bi suggestWhy(Bi days, Duration? extra, Bi leave, {Category? kind, double? awayM}) {
    final Bi usual;
    if (kind == null) {
      usual = Bi('A usual stop: ${days.en}.', 'توقف معتاد: ${days.ar}.');
    } else {
      final a = aCategory(kind), away = awayM == null ? null : distance(awayM);
      usual = Bi(
        'You usually stop at ${a.en}: ${days.en}.'
            '${away == null ? '' : ' This one is about ${away.en} from here.'}',
        'تتوقف عادةً عند ${a.ar}: ${days.ar}.'
            '${away == null ? '' : ' هذا التوقف على بُعد نحو ${away.ar} من هنا.'}',
      );
    }
    if (extra == null || extra.inMinutes < 1) {
      return Bi(
        '${usual.en} Assumes you leave around ${leave.en}.',
        '${usual.ar} على أساس الانطلاق نحو ${leave.ar}.',
      );
    }
    final d = duration(extra);
    return Bi(
      '${usual.en} Adds about ${d.en} if you leave around ${leave.en}.',
      '${usual.ar} يضيف حوالى ${d.ar} إذا انطلقت نحو ${leave.ar}.',
    );
  }

  static const addStop = Bi('Add stop', 'إضافة التوقف');
  static const goStraightHome = Bi('Go straight home', 'إلى البيت مباشرةً');
  static const goStraight = Bi('Go straight', 'مباشرةً');

  /// Another shop on the way, under a suggestion: it has an offer.
  static Bi otherWithOffer(Bi shop, Bi offer, Bi place, Bi time) => Bi(
    'Also on your way: ${shop.en}, ${offer.en}. ${place.en} by ${time.en}.',
    'على طريقك أيضًا: ${shop.ar}، ${offer.ar}. ${place.ar} قبل ${time.ar}.',
  );
  static Bi offerThere(Bi offer) => Bi('Offer there: ${offer.en}.', 'عرض هناك: ${offer.ar}.');

  /// When there's no time for the usual stop.
  static Bi otherFits(Bi shop, Bi place, Bi time) => Bi(
    '${shop.en} is on your way too. With a stop there you’d reach ${place.en} by ${time.en}.',
    '${shop.ar} على طريقك أيضًا. مع التوقف هناك تصل إلى ${place.ar} قبل ${time.ar}.',
  );

  // Settings: what counts when stops are ranked.
  static const stopsSection = Bi('Stops', 'التوقفات');
  static const budget = Bi('Most to spend at a stop', 'أقصى ما تنفقه في توقف');
  static const budgetSub = Bi(
    'Offers that cost more don’t count. This stays on your phone.',
    'لا تُحتسب العروض الأغلى. يبقى هذا على هاتفك.',
  );
  static const noLimit = Bi('No limit', 'بلا حد');
  static Bi aboutPounds(String pounds) => Bi('about $pounds L.L.', 'نحو ${iso(pounds)} ل.ل.');
  static const foods = Bi('Food I like', 'الطعام الذي أفضّله');
  static const foodsSub = Bi(
    'Places known to serve it move up. Most places on the map don’t say what they serve.',
    'تتقدّم الأماكن المعروف أنها تقدّمه. معظم الأماكن على الخريطة لا تذكر ما تقدّمه.',
  );
  static const anyFood = Bi('Any', 'أي نوع');
  static Bi foodCount(int n) => Bi(_en(n, 'kind'), _ar(n, 'نوع واحد', 'نوعان', 'أنواع', 'نوعًا'));
  static const student = Bi('I’m a student', 'أنا طالب أو طالبة');
  static const studentSub = Bi(
    'Student offers count when SawAI ranks stops. This stays on your phone.',
    'تُحتسب عروض الطلاب حين يرتّب SawAI التوقفات. يبقى هذا على هاتفك.',
  );
  static const dontSuggest = Bi('Don’t suggest this place', 'عدم اقتراح هذا المكان');
  static Bi dontSuggestKind(Category c) =>
      Bi('Don’t suggest ${categories(c).en}', 'عدم اقتراح ${categories(c).ar}');
  static Bi stopAdded(Bi time) =>
      Bi('Stop added. Arriving by ${time.en}.', 'أُضيف التوقف. الوصول قبل ${time.ar}.');
  // A stop they added, and the way there.
  static Bi yourStop(Bi stop) => Bi('Your stop: ${stop.en}', 'توقفك: ${stop.ar}');

  /// Null [place]: home.
  static Bi withThisStop(Bi? place, Bi time) => Bi(
    '${place?.en ?? 'Home'} by ${time.en} with this stop.',
    '${place?.ar ?? 'البيت'} قبل ${time.ar} مع هذا التوقف.',
  );
  static const directions = Bi('Directions', 'الاتجاهات');
  static Bi directionsTo(Bi stop) => Bi('Directions to ${stop.en}', 'الاتجاهات إلى ${stop.ar}');
  static const directionsNote = Bi(
    'Opens your map app. It gets this stop’s location and nothing else.',
    'يفتح تطبيق الخرائط لديك. يحصل على موقع هذا التوقف ولا شيء غيره.',
  );
  static const notStopping = Bi('I’m not stopping', 'لن أتوقف');
  static const noMapApp = Bi(
    'No app on this phone can show the way there.',
    'لا يوجد على هذا الهاتف تطبيق يعرض الطريق إلى هناك.',
  );
  static const directionsPrivateTitle = Bi('Private mode is on', 'الوضع الخاص مفعّل');
  static const directionsPrivate = Bi(
    'SawAI itself sends nothing. Your map app would get this stop’s location, and it may go '
        'online.',
    'لا يُرسل SawAI نفسه أي شيء. سيحصل تطبيق الخرائط لديك على موقع هذا التوقف، وقد يتصل '
        'بالإنترنت.',
  );
  static const openMap = Bi('Open the map', 'فتح الخريطة');

  // While driving.
  static const drivingNote = Bi(
    'SawAI waits while you drive. Suggestions and questions come back when you park.',
    'ينتظر SawAI أثناء قيادتك. تعود الاقتراحات والأسئلة حين تركن.',
  );
  static const notDriving = Bi('I’m not driving', 'لست أنا من يقود');
  static const wontSuggest = Bi(
    'SawAI won’t suggest this place again.',
    'لن يقترح SawAI هذا المكان مجددًا.',
  );
  static Bi wontSuggestKind(Category c) => Bi(
    'SawAI won’t suggest ${categories(c).en} again.',
    'لن يقترح SawAI ${categories(c).ar} مجددًا.',
  );
  static Bi usefulQuestion(Bi stop) => Bi(
    'Was the suggestion to stop at ${stop.en} useful?',
    'هل كان اقتراح التوقف عند ${stop.ar} مفيدًا؟',
  );
  static const yes = Bi('Yes', 'نعم');
  static const no = Bi('No', 'لا');
  static const thanks = Bi('Thanks, noted.', 'شكرًا، سُجّل ذلك.');

  static const suggestions = Bi('Suggestions', 'الاقتراحات');
  static const suggestionsRow = Bi('When SawAI speaks, and why', 'متى يتكلّم SawAI ولماذا');
  static const suggestionsSub = Bi(
    'SawAI suggests a stop only while you’re parked, and only when it’s sure of the time.',
    'يقترح SawAI توقفًا فقط وأنت مركون، وفقط عندما يكون متأكدًا من الوقت.',
  );
  static const homeBy = Bi('Be home by', 'الوصول إلى البيت قبل');
  static const noGoal = Bi('No goal', 'بلا هدف');
  static const homeByHelp = Bi(
    'SawAI won’t suggest a stop that gets you home later than this.',
    'لن يقترح SawAI توقفًا يوصلك إلى البيت بعد هذا الوقت.',
  );
  static const removeGoal = Bi('Remove goal', 'إزالة الهدف');

  // ── Class schedule ──────────────────────────────────────────────────
  static const schedule = Bi('Class schedule', 'جدول المحاضرات');
  static const scheduleSub = Bi(
    'Optional. SawAI stays quiet in class and tells you when to leave for it.',
    'اختياري. يصمت SawAI أثناء المحاضرة ويخبرك متى تنطلق إليها.',
  );
  static const noClasses = Bi('None', 'لا شيء');
  static Bi classCount(int n) => Bi(n == 1 ? '1 class' : '$n classes', switch (n) {
    1 => 'محاضرة واحدة',
    2 => 'محاضرتان',
    >= 3 && <= 10 => '$n محاضرات',
    _ => '$n محاضرة',
  });
  static const scheduleIntro = Bi(
    'With your weekly classes, SawAI stays quiet while you’re in class, expects you to leave when '
        'the last one ends, and tells you when to leave to be on time. The schedule stays on this '
        'phone.',
    'بمعرفة محاضراتك الأسبوعية، يصمت SawAI وأنت في المحاضرة، ويتوقّع مغادرتك عند انتهاء آخرها، '
        'ويخبرك متى تنطلق لتصل في الوقت. يبقى الجدول على هذا الهاتف.',
  );
  static const addClass = Bi('Add a class', 'إضافة محاضرة');
  static const editClass = Bi('Change class', 'تعديل المحاضرة');
  static const classDay = Bi('Day', 'اليوم');
  static const classDays = Bi('Days', 'الأيام');
  static const classStarts = Bi('Starts', 'تبدأ');
  static const classEnds = Bi('Ends', 'تنتهي');
  static const classTimesWrong = Bi(
    'The class has to end after it starts.',
    'يجب أن تنتهي المحاضرة بعد بدايتها.',
  );
  static const remove = Bi('Remove', 'إزالة');
  static const removeClass = Bi('Remove class', 'إزالة المحاضرة');
  static const removeClasses = Bi('Remove all classes', 'إزالة كل المحاضرات');
  static const removeClassesTitle = Bi('Remove all classes?', 'إزالة كل المحاضرات؟');
  static const removeClassesBody = Bi(
    'SawAI goes back to what it learns from your drives. Your trips stay.',
    'يعود SawAI إلى ما يتعلّمه من رحلاتك. تبقى رحلاتك محفوظة.',
  );
  static const campusKnown = Bi(
    'SawAI knows which place is your campus, so these count now.',
    'يعرف SawAI أي مكان هو جامعتك، لذا يُحتسب هذا الجدول الآن.',
  );
  static const campusUnknown = Bi(
    'These count once SawAI knows which place is your campus: after it has recorded you at two '
        'classes.',
    'يُحتسب هذا الجدول حين يعرف SawAI أي مكان هو جامعتك: بعد أن يسجّل حضورك محاضرتين.',
  );
  static Bi timeRange(int start, int end) {
    final from = clockBi(start), to = clockBi(end);
    final samePeriod = start < 12 * 60 == end < 12 * 60;
    return Bi('${samePeriod ? clock(start) : from.en} – ${to.en}', 'من ${from.ar} إلى ${to.ar}');
  }

  static const howItDecides = Bi('How SawAI decides', 'كيف يقرّر SawAI');
  static const rules = [
    Bi(
      'You usually leave here at about this time on this day, or your classes just ended.',
      'تغادر عادةً من هنا في مثل هذا الوقت في هذا اليوم، أو انتهت محاضراتك للتو.',
    ),
    Bi(
      'You usually make a short stop on this way on this day, at one place or at one kind of '
          'shop, like a café. Recent weeks count more, and so does turning a suggestion down.',
      'تتوقف عادةً توقفًا قصيرًا على هذا الطريق في هذا اليوم، في مكان واحد أو عند نوع واحد من '
          'المحلات، كالمقاهي. تُحسب الأسابيع الأخيرة أكثر، ويُحسب رفضك لاقتراح سابق.',
    ),
    Bi(
      'Both drives have a known time, plus room for their usual error.',
      'لكلتا الرحلتين مدة معروفة، مع هامش لخطئها المعتاد.',
    ),
    Bi(
      'With the stop, you still arrive before your goal, and before class.',
      'مع التوقف، تصل قبل هدفك وقبل محاضرتك.',
    ),
  ];
  static const otherwiseQuiet = Bi(
    'If you make the stop only some of the time, the suggestion waits on Home without a '
        'notification. Otherwise SawAI says nothing.',
    'إن كنت تتوقف أحيانًا فقط، ينتظر الاقتراح في الرئيسية بلا إشعار. وإلا فلا يقول SawAI شيئًا.',
  );
  static const heldWhy = Bi(
    'No notification for this one: you don’t make this stop every time.',
    'بلا إشعار هذه المرة: لا تتوقف هنا في كل مرة.',
  );
  static const heldShort = Bi('No notification', 'بلا إشعار');
  static const onRecordedDays = Bi('On your recorded days', 'على أيامك المسجّلة');
  static Bi replayed(int days, int suggestions) => Bi(
    'Replayed on ${_en(days, 'day')}: ${_en(suggestions, 'suggestion')}.',
    'أُعيد على ${_ar(days, 'يوم واحد', 'يومين', 'أيام', 'يومًا')}: '
        '${_ar(suggestions, 'اقتراح واحد', 'اقتراحان', 'اقتراحات', 'اقتراحًا')}.',
  );
  static Bi replayKept(int stopped, int kept) => Bi(
    'You made the stop ${_en(stopped, 'time')} and arrived by the promised time '
        '${_en(kept, 'time')}.',
    'توقفت ${_ar(stopped, 'مرة واحدة', 'مرتين', 'مرات', 'مرة')}، ووصلت قبل الوقت الموعود '
        '${_ar(kept, 'مرة واحدة', 'مرتين', 'مرات', 'مرة')}.',
  );
  static Bi replayError(Duration d) => Bi(
    'Trip time with the stop was typically off by ${duration(d).en}.',
    'الفرق المعتاد في مدة الرحلة مع التوقف ${duration(d).ar}.',
  );
  static Bi replayHeld(int n) =>
      Bi('Waited on Home without a notification: $n', 'انتظر في الرئيسية بلا إشعار: $n');
  static Bi quietLowNeed(int n) => Bi(
    'Stayed quiet, you rarely made the stop lately: $n',
    'بقي صامتًا لأنك نادرًا ما توقفت مؤخرًا: $n',
  );
  static Bi quietUnsure(int n) =>
      Bi('Stayed quiet, unsure of a drive time: $n', 'بقي صامتًا لعدم التأكد من مدة قيادة: $n');
  static Bi quietLate(int n) => Bi(
    'Stayed quiet, a stop would have made you late: $n',
    'بقي صامتًا لأن التوقف كان سيؤخّرك: $n',
  );
  static const noSuggestionsYet = Bi(
    'No suggestions yet. SawAI needs the same stop on the same day for about three weeks.',
    'لا اقتراحات بعد. يحتاج SawAI إلى التوقف نفسه في اليوم نفسه لنحو ثلاثة أسابيع.',
  );
  static const recent = Bi('Recent', 'الأخيرة');
  static Bi promisedBy(Bi time) => Bi('Promised by ${time.en}', 'موعود قبل ${time.ar}');
  static const added = Bi('Added', 'أُضيف');
  static const wentStraight = Bi('Went straight', 'مباشرةً');
  static const turnedOff = Bi('Turned off', 'أُوقف');
  static const noAnswer = Bi('No answer', 'بلا إجابة');
  static const useful = Bi('Useful', 'مفيد');
  static const notUseful = Bi('Not useful', 'غير مفيد');
  static const notSuggested = Bi('Not suggested', 'لا يُقترح');
  static const allowAgain = Bi('Tap to allow suggestions again', 'اضغط للسماح بالاقتراح مجددًا');
  static const suggestionsFoot = Bi(
    'Suggestions are worked out on this phone from your own routines. Nothing is sent.',
    'تُحسب الاقتراحات على هذا الهاتف من عاداتك. لا يُرسل شيء.',
  );

  // ── Tabs ────────────────────────────────────────────────────────────
  static const navHome = Bi('Home', 'الرئيسية');
  static const navLearned = Bi('Learned', 'ما تعلّمه');
  static const navPrivacy = Bi('Privacy', 'الخصوصية');
  static const settings = Bi('Settings', 'الإعدادات');

  // ── Home ────────────────────────────────────────────────────────────
  static Bi homeByTitle(Bi t) => Bi('Home by ${t.en}', 'البيت قبل ${t.ar}');
  static Bi atSince(Bi place, Bi t) =>
      Bi('At ${place.en} since ${t.en}', 'في ${place.ar} منذ ${t.ar}');
  static Bi movingSince(Bi t) => Bi('On the move since ${t.en}', 'في الطريق منذ ${t.ar}');
  static const waitingStop = Bi(
    'Recording · waiting for the first stop',
    'التسجيل قيد التشغيل · بانتظار أول توقف',
  );
  static const whereUnsure = Bi('Not sure where you are', 'لا يعرف SawAI أين أنت');
  static const notRecording = Bi('Not recording', 'التسجيل متوقف');
  static const offTitle = Bi('Recording is off', 'التسجيل متوقف');
  static const offBody = Bi(
    'SawAI learns from the drives it records. While it’s off, it can’t learn or suggest stops.',
    'يتعلّم SawAI من الرحلات التي يسجّلها. حين يكون متوقفًا، لا يتعلّم ولا يقترح توقفات.',
  );
  static Bi toPlaceUsually(Bi place, Bi t) => Bi(
    'To ${place.en} · you usually leave at ${t.en}',
    'إلى ${place.ar} · تغادر عادةً عند ${t.ar}',
  );
  static Bi toPlaceAfterClass(Bi place, Bi t) => Bi(
    'To ${place.en} · after class, around ${t.en}',
    'إلى ${place.ar} · بعد المحاضرات، نحو ${t.ar}',
  );
  static Bi toClassAt(Bi place, Bi t) =>
      Bi('To ${place.en} · class at ${t.en}', 'إلى ${place.ar} · المحاضرة عند ${t.ar}');
  static Bi leaveBy(Bi t) => Bi('Leave by ${t.en}', 'انطلق قبل ${t.ar}');
  static Bi usuallyLeaveAt(Bi t) => Bi('You usually leave at ${t.en}', 'تنطلق عادةً عند ${t.ar}');
  static Bi beforeClass(Duration d) =>
      Bi('${duration(d).en} before class', 'قبل المحاضرة بـ ${duration(d).ar}');
  static Bi afterClassStarts(Duration d) =>
      Bi('${duration(d).en} after class starts', 'بعد بدء المحاضرة بـ ${duration(d).ar}');
  static const driveTimeUnknown = Bi('Drive time not known yet', 'مدة القيادة غير معروفة بعد');
  static Bi arriveAround(Bi t) => Bi('Arrive around ${t.en}', 'الوصول نحو ${t.ar}');
  static Bi beforeGoal(Duration d) =>
      Bi('${duration(d).en} before your goal', 'قبل هدفك بـ ${duration(d).ar}');
  static Bi afterGoal(Duration d) =>
      Bi('${duration(d).en} after your goal', 'بعد هدفك بـ ${duration(d).ar}');
  static const noDriveToday = Bi('No usual drive from here today.', 'لا رحلة معتادة من هنا اليوم.');
  static const onTheMove = Bi('On the move', 'في الطريق');
  static Bi timeLeft(Duration d) => Bi('About ${duration(d).en} left', 'بقي نحو ${duration(d).ar}');
  static const arrivingSoon = Bi('Arriving soon', 'الوصول قريبًا');
  static Bi probablyTo(Bi place, Bi t) => Bi(
    'Probably to ${place.en} · arrive around ${t.en}',
    'على الأرجح إلى ${place.ar} · الوصول نحو ${t.ar}',
  );
  static Bi fromLeftAt(Bi place, Bi t) =>
      Bi('From ${place.en} · left at ${t.en}', 'من ${place.ar} · الانطلاق عند ${t.ar}');
  static Bi arrivedAt(Bi t) => Bi('Arrived at ${t.en}', 'وصلت عند ${t.ar}');
  static Bi tookFrom(Duration d, Bi place) =>
      Bi('${duration(d).en} from ${place.en}', '${duration(d).ar} من ${place.ar}');
  static const quietTitle = Bi('Nothing to say right now', 'لا شيء يستحق الكلام الآن');
  static const hushMoving = Bi(
    'You’re on the move. SawAI waits until you park.',
    'أنت في الطريق. ينتظر SawAI حتى تركن.',
  );
  static const hushOff = Bi(
    'Suggestions are off. You can turn them on in Settings.',
    'الاقتراحات متوقفة. يمكنك تشغيلها من الإعدادات.',
  );
  static const hushLearning = Bi(
    'SawAI is still learning your routines. That takes about three weeks of drives.',
    'لا يزال SawAI يتعلّم عاداتك. يحتاج ذلك إلى نحو ثلاثة أسابيع من الرحلات.',
  );
  static const hushNoShop = Bi(
    'You usually stop at a shop on this way, but SawAI knows none that fits this drive.',
    'تتوقف عادةً عند محل على هذا الطريق، لكن SawAI لا يعرف محلًا يناسب هذه الرحلة.',
  );
  static const hushNoPlan = Bi(
    'You don’t usually leave here around now.',
    'لا تغادر من هنا عادةً في مثل هذا الوقت.',
  );
  static const hushNoErrand = Bi(
    'You don’t usually stop on the way on this drive.',
    'لا تتوقف عادةً في الطريق في هذه الرحلة.',
  );
  static const hushTurnedOff = Bi(
    'You turned off suggestions for the usual stop on this drive.',
    'أوقفت الاقتراح للتوقف المعتاد في هذه الرحلة.',
  );
  static const hushSuggested = Bi('Today’s suggestion has been made.', 'قُدّم اقتراح اليوم.');
  static const hushStopped = Bi('You already made today’s stop.', 'توقفت اليوم بالفعل.');
  static const hushLowNeed = Bi(
    'You’ve rarely made your usual stop on this drive lately.',
    'نادرًا ما توقفت في مكانك المعتاد في هذه الرحلة مؤخرًا.',
  );
  static const hushUnsure = Bi(
    'It isn’t sure enough of the drive times yet.',
    'لم يتأكد بعد من مدد القيادة بما يكفي.',
  );
  static const hushLate = Bi(
    'Your usual stop would get you home after your goal.',
    'توقفك المعتاد سيوصلك إلى البيت بعد هدفك.',
  );
  static const hushInClass = Bi(
    'You’re in class. SawAI waits until it ends.',
    'أنت في محاضرة. ينتظر SawAI حتى تنتهي.',
  );
  static const hushLateForClass = Bi(
    'Your usual stop would make you late for class.',
    'توقفك المعتاد سيؤخّرك عن محاضرتك.',
  );

  // ── Privacy ─────────────────────────────────────────────────────────
  static const privacyTitle = Bi('Privacy', 'الخصوصية');
  static const privacySub = Bi(
    'What SawAI keeps on this phone, and what leaves it.',
    'ما يحتفظ به SawAI على هذا الهاتف، وما يخرج منه.',
  );
  static const recordingLabel = Bi('Recording', 'التسجيل');
  static const phoneUse = Bi('Phone use', 'استخدام الهاتف');
  static const phoneUseTitle = Bi('Notice when I open a map', 'ملاحظة فتحي للخريطة');
  static const phoneUseSub = Bi(
    'Opening Google Maps or Waze while parked mostly means you’re about to leave. '
        'SawAI sees only when, not what you look up, and doesn’t keep it.',
    'فتح خرائط Google أو Waze وأنت متوقف يعني غالبًا أنك على وشك المغادرة. '
        'يرى SawAI الوقت فقط، لا ما تبحث عنه، ولا يحتفظ به.',
  );
  static const phoneUseAskTitle = Bi('Android asks too', 'يطلب Android إذنًا أيضًا');
  static const phoneUseAskBody = Bi(
    'Android can only allow this for all apps at once, not just the two maps. '
        'SawAI skips all the others. On the next screen, choose SawAI and allow it.',
    'لا يتيح Android هذا الإذن إلا لكل التطبيقات معًا، لا لتطبيقَي الخرائط وحدهما. '
        'يتجاهل SawAI كل التطبيقات الأخرى. في الشاشة التالية، اختر SawAI واسمح له.',
  );
  static const phoneUseDenied = Bi(
    'Android hasn’t allowed it yet, so this isn’t working.',
    'لم يسمح Android بذلك بعد، لذا لا يعمل هذا الخيار.',
  );
  static const phoneUseRestricted = Bi(
    'Is the switch there greyed out? Open App info, tap the three dots at the top, then '
        '“Allow restricted settings”.',
    'هل الخيار هناك باهت؟ افتح معلومات التطبيق، واضغط النقاط الثلاث في الأعلى، ثم '
        '«السماح بالإعدادات المحظورة».',
  );
  static const appInfo = Bi('App info', 'معلومات التطبيق');
  static const leftPhone = Bi('What left your phone', 'ما خرج من هاتفك');
  static const privateMode = Bi('Private mode', 'الوضع الخاص');
  static const privateModeSub = Bi(
    'SawAI sends and downloads nothing at all, until you turn it off.',
    'لا يُرسل SawAI ولا يُنزّل أي شيء إلى أن توقفه.',
  );
  static const privateModeNote = Bi(
    'Private mode is on, so these stay off. Your choices come back when you turn it off.',
    'الوضع الخاص مفعّل، لذا تبقى هذه الخيارات متوقفة. تعود كما كانت حين توقفه.',
  );
  static const privateModeOnline = Bi(
    'Off while private mode is on. You can change that in Privacy.',
    'متوقفة ما دام الوضع الخاص مفعّلًا. يمكنك تغيير ذلك في الخصوصية.',
  );
  static const serviceMapApp = Bi('Your map app', 'تطبيق الخرائط لديك');
  static Bi gaveWhat(String payload) => Bi('got ${iso(payload)}', 'حصل على ${iso(payload)}');
  static const nothingLeft = Bi('Nothing has left your phone.', 'لم يخرج شيء من هاتفك.');
  static Bi sentWhat(String payload) => Bi('sent ${iso(payload)}', 'أُرسل ${iso(payload)}');
  static const failed = Bi('failed', 'فشل');
  static Bi sentTotal(int n) => Bi(
    '${_en(n, 'request')} in all. Each row shows everything it carried; no name, account or '
        'history went with any of them.',
    '${_ar(n, 'طلب واحد', 'طلبان', 'طلبات', 'طلبًا')} في المجموع. يُظهر كل سطر كل ما حمله، ولم '
        'يُرسل مع أيٍّ منها اسم ولا حساب ولا سجل.',
  );

  // ── Settings ────────────────────────────────────────────────────────
  static const language = Bi('Language', 'اللغة');
  static const languageName = Bi('English', 'العربية');
  static const suggestStops = Bi('Suggest stops', 'اقتراح التوقفات');
  static const suggestStopsSub = Bi(
    'Only while you’re parked, and only when a stop fits your trip.',
    'فقط وأنت مركون، وفقط حين يناسب التوقف رحلتك.',
  );
  static const permissions = Bi('Permissions', 'الأذونات');
  static const permLocation = Bi('Location', 'الموقع');
  static const permLocationWhy = Bi(
    'To record your stops and drives, only while recording is on.',
    'لتسجيل توقفاتك ورحلاتك، فقط حين يكون التسجيل قيد التشغيل.',
  );
  static const permNotifications = Bi('Notifications', 'الإشعارات');
  static const permNotificationsWhy = Bi(
    'Shows that recording is on, and the suggestions.',
    'يُظهر أن التسجيل قيد التشغيل، والاقتراحات.',
  );
  static const permBattery = Bi('Battery', 'البطارية');
  static const permBatteryWhy = Bi(
    'So the phone doesn’t stop the recording in the background.',
    'كي لا يوقف الهاتف التسجيل في الخلفية.',
  );
  static const allowed = Bi('Allowed', 'مسموح');
  static const notAllowed = Bi('Not allowed', 'غير مسموح');
  static const unrestricted = Bi('Not restricted', 'غير مقيّدة');
  static const restricted = Bi('Restricted', 'مقيّدة');
  static const aboutTitle = Bi('About', 'حول');
  static const aboutText = Bi(
    'SawAI · student research prototype. Drive times and shop lists from OpenStreetMap use '
        'data © OpenStreetMap contributors.',
    'SawAI · نموذج بحثي لطالب. تستخدم مدد القيادة ولوائح المحلات من OpenStreetMap بيانات © '
        'مساهمي OpenStreetMap.',
  );

  // ── First run ───────────────────────────────────────────────────────
  static const welcomeTagline = Bi(
    'Your road assistant for everyday trips in Lebanon.',
    'مساعدك على الطريق في رحلاتك اليومية في لبنان.',
  );
  static const welcomeSub = Bi(
    'It learns your routines and speaks up only when it helps.',
    'يتعلّم عاداتك، ولا يتكلم إلا حين يفيدك.',
  );
  static const getStarted = Bi('Get started', 'لنبدأ');
  static const next = Bi('Continue', 'متابعة');
  static const notNow = Bi('Not now', 'ليس الآن');
  static const obHowTitle = Bi('How SawAI helps', 'كيف يساعدك SawAI');
  static const obHow = [
    (
      Bi('It learns your routines', 'يتعلّم عاداتك'),
      Bi(
        'From the drives you already make. Nothing to set up.',
        'من الرحلات التي تقوم بها أصلًا. لا شيء لتضبطه.',
      ),
    ),
    (
      Bi('It speaks when you’re parked', 'يتكلم وأنت مركون'),
      Bi(
        'Never while you drive, and only when a stop still fits your trip.',
        'أبدًا أثناء القيادة، وفقط حين يناسب التوقف رحلتك.',
      ),
    ),
    (
      Bi('Otherwise it stays quiet', 'وإلا يبقى صامتًا'),
      Bi(
        'If it isn’t sure of the time, it says nothing.',
        'إن لم يكن متأكدًا من الوقت، لا يقول شيئًا.',
      ),
    ),
  ];
  static const obDataTitle = Bi('Your data', 'بياناتك');
  static const obData = [
    (
      Bi('Stays on this phone, encrypted', 'يبقى على هذا الهاتف، مشفّرًا'),
      Bi(
        'Where you stop, your drives, and what SawAI learns from them.',
        'أين تتوقف، ورحلاتك، وما يتعلّمه SawAI منها.',
      ),
    ),
    (
      Bi('Leaves only if you allow it', 'لا يخرج إلا بإذنك'),
      Bi(
        'Two points rounded to about 100 m, to compare drive times with online maps. Each request '
            'is listed under Privacy.',
        'نقطتان مقرّبتان إلى نحو 100 م، لمقارنة مدد القيادة مع الخرائط على الإنترنت. يُدرج كل طلب '
            'في الخصوصية.',
      ),
    ),
  ];
  static const obPermTitle = Bi('Three permissions', 'ثلاثة أذونات');
  static const obPermSub = Bi(
    'Android asks for each one when you start recording. Only location is required.',
    'يطلب Android كل إذن عند بدء التسجيل. الموقع وحده مطلوب.',
  );
  static const required = Bi('Required', 'مطلوب');
  static const recommended = Bi('Recommended', 'مستحسن');

  // ── Ask SawAI ───────────────────────────────────────────────────────
  static const navAsk = Bi('Ask', 'اسأل');
  static const askTitle = Bi('Ask SawAI', 'اسأل SawAI');
  static const askSub = Bi(
    'Answered from what’s on this phone.',
    'إجابات مما هو محفوظ على هذا الهاتف.',
  );
  static const askHint = Bi('Ask about your drive…', 'اسأل عن رحلتك…');
  static const askSend = Bi('Send', 'إرسال');
  // ── Study ───────────────────────────────────────────────────────────
  static const studySection = Bi('Study', 'الدراسة');
  static const studyTitle = Bi('Study mode', 'وضع الدراسة');
  static const studyIsOff = Bi('Off', 'متوقف');
  static Bi studyOnAs(String code) => Bi('On, as $code', 'مفعّل، بالرمز $code');
  static const studyIntro = Bi(
    'For drivers taking part in the SawAI study. While it’s on, SawAI also keeps your questions, '
        'with places and times taken out, asks whether each answer helped, and keeps your '
        'phone’s battery level while recording. At the end you '
        'make a report, check everything in it, and share it yourself.',
    'للسائقين المشاركين في دراسة SawAI. أثناء تفعيله، يحتفظ SawAI أيضًا بأسئلتك بعد حذف الأماكن '
        'والأوقات منها، ويسألك إن كانت كل إجابة مفيدة، ويحفظ مستوى بطارية هاتفك أثناء التسجيل. '
        'في النهاية تُعدّ تقريرًا، وتراجع كل ما فيه، '
        'وتشاركه بنفسك.',
  );
  static const studyCode = Bi('Participant code', 'رمز المشارك');
  static const studyCodeBad = Bi(
    'Use the code you were given, like P03.',
    'استخدم الرمز الذي أُعطي لك، مثل P03.',
  );
  static const studyJoin = Bi('Turn on study mode', 'تفعيل وضع الدراسة');
  static const studyLeave = Bi('Turn off study mode', 'إيقاف وضع الدراسة');
  static const makeReport = Bi('Make my study report', 'إعداد تقرير الدراسة');
  static const reportTitle = Bi('Study report', 'تقرير الدراسة');
  static const reportSub = Bi(
    'Check it, then share it with the researcher. It has counts, durations and battery use only: no '
        'locations, place names or times of day.',
    'راجعه، ثم شاركه مع الباحث. فيه أعداد ومُدد واستهلاك البطارية فقط: لا مواقع ولا أسماء أماكن ولا أوقات من اليوم.',
  );

  /// "P03 · 35 days · …". The code is isolated so that in Arabic the number
  /// after it doesn't join it ("35 P03").
  static Bi reportSummary(String code, int days, int drives, int suggestions, int questions) => Bi(
    '${iso(code)} · ${_en(days, 'day')} · ${_en(drives, 'drive')} · '
        '${_en(suggestions, 'suggestion')} · ${_en(questions, 'question')}',
    '${iso(code)} · ${_ar(days, 'يوم واحد', 'يومان', 'أيام', 'يومًا')} · '
        '${_ar(drives, 'رحلة واحدة', 'رحلتان', 'رحلات', 'رحلة')} · '
        '${_ar(suggestions, 'اقتراح واحد', 'اقتراحان', 'اقتراحات', 'اقتراحًا')} · '
        '${_ar(questions, 'سؤال واحد', 'سؤالان', 'أسئلة', 'سؤالًا')}',
  );
  static const checkRoutines = Bi('Are these your routines?', 'هل هذه عاداتك؟');
  static const checkRoutinesSub = Bi(
    'Mark each one. Only how many are right and wrong goes in the report.',
    'حدّد كل واحدة. لا يدخل التقرير إلا عدد الصحيح والخطأ منها.',
  );
  static const right = Bi('Right', 'صحيح');
  static const wrong = Bi('Wrong', 'خطأ');
  static const includeQuestions = Bi('Include my questions', 'تضمين أسئلتي');
  static const includeQuestionsSub = Bi(
    'With places and times taken out, as below.',
    'بعد حذف الأماكن والأوقات منها، كما في الأسفل.',
  );
  static const noQuestions = Bi('No questions asked yet.', 'لم تُطرح أسئلة بعد.');
  static const fileContains = Bi('What the file contains', 'ما يحتويه الملف');
  static const shareReport = Bi('Share report', 'مشاركة التقرير');
  static const didItAnswer = Bi('Did this answer your question?', 'هل أجاب هذا عن سؤالك؟');
  static const noted = Bi('Noted. Thank you.', 'سُجّل. شكرًا.');

  static const readAloud = Bi('Read aloud', 'اقرأ بصوت عالٍ');
  static const noVoice = Bi(
    'This phone has no voice for this language. Add one in Android’s text-to-speech settings.',
    'لا يوجد على هذا الهاتف صوت لهذه اللغة. أضف واحدًا من إعدادات تحويل النص إلى كلام في أندرويد.',
  );
  static const readSuggestions = Bi('Read suggestions aloud', 'قراءة الاقتراحات بصوت عالٍ');
  static const readSuggestionsSub = Bi(
    'When one shows up while the app is open. Uses the voices on this phone; nothing is sent.',
    'عندما يظهر اقتراح والتطبيق مفتوح. يستخدم الأصوات الموجودة على هذا الهاتف، ولا يُرسل شيء.',
  );
  static const askThinking = Bi('Working it out…', 'أحسب الإجابة…');
  static const understoodHere = Bi('Understood on this phone', 'فُهم على هذا الهاتف');
  static Bi sentAs(String text) => Bi('Sent as: ${iso(text)}', 'أُرسل هكذا: ${iso(text)}');
  static const askQuick = [
    Bi('Will I be home on time?', 'هل سأصل إلى البيت في الموعد؟'),
    Bi('When should I leave?', 'متى يجب أن أنطلق؟'),
    Bi('Fuel on the way?', 'محطة وقود على الطريق؟'),
    Bi('Why are you quiet?', 'لماذا أنت صامت؟'),
  ];
  static Bi askLeavingAt(Bi t) => Bi('Leaving at ${t.en}', 'إذا انطلقت عند ${t.ar}');
  static const askOnThisDrive = Bi('On this drive', 'في رحلتك الحالية');
  static Bi askArriveAround(Bi lead, Bi place, Bi t) => Bi(
    '${lead.en}, you’d reach ${place.en} around ${t.en}.',
    '${lead.ar}، تصل إلى ${place.ar} نحو ${t.ar}.',
  );
  static Bi askYes(Bi lead, Bi place, Bi t, Duration spare, Bi goal) => Bi(
    'Yes. ${lead.en}, you’d reach ${place.en} around ${t.en}, '
        '${duration(spare).en} before ${goal.en}.',
    'نعم. ${lead.ar}، تصل إلى ${place.ar} نحو ${t.ar}، قبل ${goal.ar} بـ${duration(spare).ar}.',
  );
  static Bi askClose(Bi lead, Bi place, Bi t, Duration margin, Bi goal) => Bi(
    'It’s close. ${lead.en}, you’d reach ${place.en} around ${t.en}, give or take '
        '${duration(margin).en}. Your goal is ${goal.en}.',
    'الوقت ضيّق. ${lead.ar}، تصل إلى ${place.ar} نحو ${t.ar}، بفارق '
        '${duration(margin).ar} تقريبًا. وموعدك ${goal.ar}.',
  );
  static Bi askNo(Bi lead, Bi place, Bi t, Duration late, Bi goal) => Bi(
    'Probably not. ${lead.en}, you’d reach ${place.en} around ${t.en}, '
        '${duration(late).en} after ${goal.en}.',
    'على الأرجح لا. ${lead.ar}، تصل إلى ${place.ar} نحو ${t.ar}، أي بعد ${goal.ar} '
        'بـ${duration(late).ar}.',
  );
  static const askFromHistory = Bi(
    'Based on your own past drives on this road.',
    'بناءً على رحلاتك السابقة على هذا الطريق.',
  );
  static const askFromOsrm = Bi(
    'Based on OpenStreetMap, corrected by how close it came on your drives.',
    'بناءً على OpenStreetMap، مصحّحًا بحسب دقته في رحلاتك.',
  );
  static const askFromGoogle = Bi(
    'Based on Google, corrected by how close it came on your drives.',
    'بناءً على Google، مصحّحًا بحسب دقته في رحلاتك.',
  );
  static Bi askUnknownDrive(Bi from, Bi to) => Bi(
    'I don’t know the drive from ${from.en} to ${to.en} well enough yet. I need at least '
        'two recorded drives.',
    'لا أعرف الطريق من ${from.ar} إلى ${to.ar} جيدًا بعد. أحتاج إلى رحلتين مسجّلتين على الأقل.',
  );
  static const askWhereAreYou = Bi(
    'I don’t know where you are right now. Ask again once you’re parked at one of your places.',
    'لا أعرف أين أنت الآن. اسأل مجددًا حين تكون مركونًا في أحد أماكنك.',
  );
  static const askNoDest = Bi(
    'I don’t know where you’re heading. Name a place, like “How long to campus?”',
    'لا أعرف إلى أين تتجه. اذكر مكانًا، مثل «كم يلزم إلى الجامعة؟»',
  );
  static Bi askAlreadyThere(Bi place) =>
      Bi('You’re at ${place.en} now.', 'أنت في ${place.ar} الآن.');
  static const askByWhen = Bi(
    'By what time? Try “When should I leave to be home by 6?”',
    'قبل أي ساعة؟ جرّب «متى أنطلق لأصل إلى البيت قبل 6؟»',
  );
  static Bi askLeaveBy(Bi latest, Bi place, Bi goal, Duration d, Duration margin) => Bi(
    'Leave by ${latest.en} to reach ${place.en} by ${goal.en}. The drive usually takes '
        '${duration(d).en}, and this leaves ${duration(margin).en} in case it’s slow.',
    'انطلق قبل ${latest.ar} لتصل إلى ${place.ar} قبل ${goal.ar}. تستغرق القيادة عادةً '
        '${duration(d).ar}، وهذا يترك ${duration(margin).ar} احتياطًا إن كان الطريق بطيئًا.',
  );
  static Bi askLeftAlready(Bi latest, Bi place, Bi t) => Bi(
    'You’d have needed to leave by ${latest.en}. Leaving now, you’d reach ${place.en} '
        'around ${t.en}.',
    'كان عليك الانطلاق قبل ${latest.ar}. إذا انطلقت الآن، تصل إلى ${place.ar} نحو ${t.ar}.',
  );
  static Bi askDriveTime(Bi from, Bi to, Duration d, Duration margin) => Bi(
    '${from.en} to ${to.en} usually takes ${duration(d).en}, give or take '
        '${duration(margin).en}.',
    'من ${from.ar} إلى ${to.ar} تستغرق القيادة عادةً ${duration(d).ar}، بفارق '
        '${duration(margin).ar} تقريبًا.',
  );
  static Bi askTimeLeft(Duration d, Bi place) => Bi(
    'About ${duration(d).en} left to ${place.en}.',
    'بقي نحو ${duration(d).ar} للوصول إلى ${place.ar}.',
  );
  static const askStopWhere = Bi(
    'Stop where? Try “Can I stop at the pharmacy?”',
    'التوقف أين؟ جرّب «هل يمكنني التوقف عند الصيدلية؟»',
  );
  static Bi askStopYes(Bi lead, Bi stop, Bi place, Bi t) => Bi(
    'Yes. ${lead.en}, you can stop at ${stop.en} and still reach ${place.en} by ${t.en}.',
    'نعم. ${lead.ar}، يمكنك التوقف عند ${stop.ar} والوصول إلى ${place.ar} قبل ${t.ar}.',
  );
  static Bi askStopNo(Bi stop, Bi place, Bi t, Bi goal) => Bi(
    'Not by ${goal.en}. With a stop at ${stop.en}, you’d reach ${place.en} by about ${t.en}.',
    'ليس قبل ${goal.ar}. مع التوقف عند ${stop.ar}، تصل إلى ${place.ar} نحو ${t.ar}.',
  );
  static Bi askStopCounts(Duration dwell, Bi stop) => Bi(
    'This counts ${duration(dwell).en} at ${stop.en}.',
    'يشمل ذلك ${duration(dwell).ar} عند ${stop.ar}.',
  );
  static Bi askStopAdds(Duration extra) => Bi(
    'It adds about ${duration(extra).en} compared with going straight.',
    'ويضيف نحو ${duration(extra).ar} مقارنةً بالذهاب مباشرةً.',
  );
  static Bi askTurnOnLists(Category c) => Bi(
    'I don’t have the list of ${categories(c).en} yet. Turn on “Download offers and places” '
        'in Privacy.',
    'ليست لديّ لائحة ${categories(c).ar} بعد. فعّل «تنزيل العروض والأماكن» في الخصوصية.',
  );
  static Bi askNoListPrivate(Category c) => Bi(
    'I don’t have the list of ${categories(c).en}, and private mode is on, so I can’t download it.',
    'ليست لديّ لائحة ${categories(c).ar}، والوضع الخاص مفعّل، فلا يمكنني تنزيلها.',
  );
  static Bi askNoList(Category c) => Bi(
    'I don’t have the list of ${categories(c).en} yet. It downloads when you’re online.',
    'ليست لديّ لائحة ${categories(c).ar} بعد. تُنزَّل حين تكون متصلًا بالإنترنت.',
  );
  static Bi askNoPath(Bi from, Bi to) => Bi(
    'I need one recorded drive from ${from.en} to ${to.en} to know your road.',
    'أحتاج إلى رحلة مسجّلة واحدة من ${from.ar} إلى ${to.ar} لأعرف طريقك.',
  );
  static Bi askNoneOnWay(Category c, Bi place) => Bi(
    'No ${categories(c).en} within 300 m of your usual road to ${place.en}.',
    'لم أجد أيًّا من ${categories(c).ar} على بُعد 300 م من طريقك المعتاد إلى ${place.ar}.',
  );
  static Bi askCatFound(int n, Category c, Bi place, Duration quickest) => Bi(
    n == 1
        ? 'One ${category(c).en.toLowerCase()} on your usual road to ${place.en}. A stop there '
              'adds about ${duration(quickest).en}.'
        : '$n ${categories(c).en} on your usual road to ${place.en}. The quickest stop adds '
              'about ${duration(quickest).en}.',
    'على طريقك المعتاد إلى ${place.ar}، عدد ${categories(c).ar}: $n. '
    '${n == 1 ? 'يضيف التوقف' : 'أسرع توقف يضيف'} نحو ${duration(quickest).ar}.',
  );
  static Bi askCatYes(Bi name, Bi place, Bi t) => Bi(
    'Yes. ${name.en} is on your way, and with a stop there you’d still reach ${place.en} '
        'by ${t.en}.',
    'نعم. ${name.ar} على طريقك، ومع التوقف هناك تصل إلى ${place.ar} قبل ${t.ar}.',
  );
  static Bi askCatNo(Category c, Bi place, Bi goal) => Bi(
    'Not by ${goal.en}. A stop at any of the ${categories(c).en} on your way would get you to '
        '${place.en} later.',
    'ليس قبل ${goal.ar}. التوقف عند أيٍّ من ${categories(c).ar} على طريقك يؤخّر وصولك إلى '
        '${place.ar}.',
  );

  /// "pizza", "something for $5 or less", "pizza for $5 or less": what a
  /// question asked for, inside a sentence.
  static Bi wish(Food? f, double? budget) {
    final what = switch (f) {
      null => const Bi('something', 'شيئًا'),
      Food.lebanese || Food.asian => food(f),
      _ => Bi(food(f).en.toLowerCase(), food(f).ar),
    };
    if (budget == null) return what;
    final most = dollars(budget);
    return Bi('${what.en} for $most or less', '${what.ar} بسعر ${iso(most)} أو أقل');
  }

  static Bi askWithFound(int n, Category c, Bi wish, Bi place, Duration quickest) => Bi(
    n == 1
        ? 'One ${category(c).en.toLowerCase()} with ${wish.en} on your usual road to '
              '${place.en}. A stop there adds about ${duration(quickest).en}.'
        : '$n ${categories(c).en} with ${wish.en} on your usual road to ${place.en}. The '
              'quickest stop adds about ${duration(quickest).en}.',
    'على طريقك المعتاد إلى ${place.ar}، عدد ${categories(c).ar} التي تقدّم ${wish.ar}: $n. '
    '${n == 1 ? 'يضيف التوقف' : 'أسرع توقف يضيف'} نحو ${duration(quickest).ar}.',
  );
  static Bi askNoneWith(Bi wish) =>
      Bi('I don’t know of one with ${wish.en}.', 'لا أعرف إن كان أيٌّ منها يقدّم ${wish.ar}.');
  static Bi askWishLate(Category c, Bi wish, Bi place, Bi goal) => Bi(
    'The ${categories(c).en} with ${wish.en} would get you to ${place.en} after ${goal.en}.',
    '${categories(c).ar} التي تقدّم ${wish.ar} توصلك إلى ${place.ar} بعد ${goal.ar}.',
  );
  static Bi askCatDetail(Duration stop) => Bi(
    'Within 300 m of the road you drove last time. Times include a stop of '
        '${duration(stop).en}.',
    'على بُعد 300 م أو أقل من الطريق الذي سلكته آخر مرة. الأوقات تشمل توقفًا مدته '
        '${duration(stop).ar}.',
  );
  static Bi askCatOrder(Category c) => c == Category.food
      ? const Bi(
          'Ordered by extra time, where you usually stop, the food you like, and verified offers '
              'you can use.',
          'مرتّبة حسب الوقت الإضافي، والمكان الذي تتوقف فيه عادةً، والطعام الذي تحبه، والعروض '
              'الموثّقة التي تناسبك.',
        )
      : const Bi(
          'Ordered by extra time, where you usually stop, and verified offers you can use.',
          'مرتّبة حسب الوقت الإضافي، والمكان الذي تتوقف فيه عادةً، والعروض الموثّقة التي تناسبك.',
        );
  static Bi askNoneAhead(Category c, Bi place) => Bi(
    'No more ${categories(c).en} ahead on your usual road to ${place.en}.',
    'لم يبقَ أيٌّ من ${categories(c).ar} أمامك على طريقك المعتاد إلى ${place.ar}.',
  );
  static Bi askOffRoad(Bi place) => Bi(
    'You’re not on your usual road to ${place.en}, so I can’t tell what’s ahead.',
    'لستَ على طريقك المعتاد إلى ${place.ar}، لذا لا يمكنني معرفة ما أمامك.',
  );
  static Bi stoppedHere(int n) => Bi(
    n == 1 ? 'You’ve stopped here once' : 'You’ve stopped here $n times',
    n == 1
        ? 'توقفت هنا مرة واحدة'
        : n == 2
        ? 'توقفت هنا مرتين'
        : 'عدد توقفاتك هنا: $n',
  );
  static const priceUnknown = Bi('price not known', 'السعر غير معروف');
  static Bi overBudget(double budget) =>
      Bi('over your ${dollars(budget)} budget', 'أعلى من ميزانيتك ${iso(dollars(budget))}');
  static const laterThanGoal = Bi('too late for your plan', 'متأخر عن خطتك');
  static Bi askNoUsual(Bi from, Bi days) => Bi(
    'I haven’t seen a usual drive from ${from.en} on ${days.en} yet.',
    'لم أرَ بعد رحلة معتادة من ${from.ar} في ${days.ar}.',
  );
  static Bi askUsual(Bi days, Bi from, Bi t, Bi to, Duration d) => Bi(
    'On ${days.en} you usually leave ${from.en} around ${t.en} for ${to.en}. The drive takes '
        'about ${duration(d).en}.',
    'في ${days.ar} تغادر ${from.ar} عادةً نحو ${t.ar} إلى ${to.ar}. تستغرق القيادة نحو '
        '${duration(d).ar}.',
  );
  static Bi askUsualStop(Bi stop, Bi t) => Bi(
    'You usually stop at ${stop.en} around ${t.en} on the way.',
    'وعادةً تتوقف عند ${stop.ar} نحو ${t.ar} في الطريق.',
  );
  static const askNothingToday = Bi('Nothing recorded today yet.', 'لم يُسجَّل شيء اليوم بعد.');
  static Bi askToday(int stops, int drives, Duration road) => Bi(
    'Today: $stops stops and $drives drives, ${duration(road).en} on the road.',
    'اليوم: $stops توقفات و$drives رحلات، و${duration(road).ar} على الطريق.',
  );
  static Bi askAtSince(Bi place, Bi t) =>
      Bi('You’ve been at ${place.en} since ${t.en}.', 'أنت في ${place.ar} منذ ${t.ar}.');
  static const askRecordingOff = Bi(
    'Recording is off, so SawAI isn’t following your day. You can turn it on from Home.',
    'التسجيل متوقف، لذا لا يتابع SawAI يومك. يمكنك تشغيله من الرئيسية.',
  );
  static const askHasSuggestion = Bi(
    'SawAI has a suggestion right now. It’s on Home.',
    'لدى SawAI اقتراح الآن، تجده في الرئيسية.',
  );
  static const askWaiting = Bi(
    'SawAI is waiting for your first stop of the day.',
    'ينتظر SawAI توقفك الأول اليوم.',
  );
  static const askUnsure = Bi(
    'Your phone’s location can’t be right at the moment, so I don’t know where you are. I go on '
        'when it makes sense again.',
    'موقع هاتفك غير صحيح الآن، لذا لا أعرف أين أنت. أتابع حين يعود منطقيًا.',
  );
  static const askQuietRule = Bi(
    'SawAI speaks only when you’re parked, about to leave, and a usual stop still fits your '
        'trip.',
    'يتكلم SawAI فقط وأنت مركون وعلى وشك الانطلاق، وحين يناسب توقفٌ معتاد رحلتك.',
  );
  static const askTurnOnOffers = Bi(
    'I don’t have the list of offers yet. Turn on “Download offers and places” in Privacy.',
    'ليست لديّ لائحة العروض بعد. فعّل «تنزيل العروض والأماكن» في الخصوصية.',
  );
  static const askNoOffersPrivate = Bi(
    'I don’t have the list of offers, and private mode is on, so I can’t download it.',
    'ليست لديّ لائحة العروض، والوضع الخاص مفعّل، فلا يمكنني تنزيلها.',
  );
  static const askNoOffersYet = Bi(
    'I don’t have the list of offers yet. It downloads when you’re online.',
    'ليست لديّ لائحة العروض بعد. تُنزَّل حين تكون متصلًا بالإنترنت.',
  );
  static const askNoOffersNear = Bi(
    'No offers near your usual places or drives right now.',
    'لا عروض قرب أماكنك أو رحلاتك المعتادة حاليًا.',
  );
  static Bi askOffers(int n) => Bi(
    n == 1
        ? 'One offer near your usual places and drives.'
        : '$n offers near your usual places and drives.',
    'عدد العروض قرب أماكنك ورحلاتك المعتادة: $n.',
  );
  static Bi askOffersWithin(int n, String price) => Bi(
    n == 1
        ? 'One offer for $price or less near your usual places and drives.'
        : '$n offers for $price or less near your usual places and drives.',
    'عدد العروض بسعر ${iso(price)} أو أقل قرب أماكنك ورحلاتك المعتادة: $n.',
  );
  static Bi askNoOffersWithin(String price) => Bi(
    'No offer with a price of $price or less near your usual places or drives.',
    'لا عروض بسعر ${iso(price)} أو أقل قرب أماكنك أو رحلاتك المعتادة.',
  );
  static const askNothingSent = Bi(
    'Nothing has left your phone. Questions are understood here unless you turn on online '
        'understanding in Privacy.',
    'لم يخرج شيء من هاتفك. تُفهم الأسئلة هنا، إلا إذا فعّلت الفهم عبر الإنترنت في الخصوصية.',
  );
  static Bi askSent(int today, int total) => Bi(
    'Requests that left your phone: $today today, $total in all. Privacy lists each one '
        'with exactly what it carried.',
    'الطلبات التي خرجت من هاتفك: $today اليوم، و$total في المجموع. تجد كلًّا منها في '
        'الخصوصية مع ما حمله بالضبط.',
  );
  static const askHelp = Bi(
    'I answer from what’s on this phone. You can ask:',
    'أجيب مما هو محفوظ على هذا الهاتف. يمكنك أن تسأل:',
  );
  static const askExamples = [
    Bi('Will I be home by 6?', 'هل سأصل إلى البيت قبل 6؟'),
    Bi('When should I leave?', 'متى يجب أن أنطلق؟'),
    Bi('How long to campus?', 'كم يلزم إلى الجامعة؟'),
    Bi('Pharmacy on the way?', 'صيدلية على الطريق؟'),
    Bi('When do I usually leave on Fridays?', 'متى أغادر عادةً أيام الجمعة؟'),
    Bi('Why are you quiet?', 'لماذا أنت صامت؟'),
  ];
  static Bi askAdds(Duration d) => Bi('adds about ${duration(d).en}', 'يضيف نحو ${duration(d).ar}');
  static Bi askReachBy(Bi place, Bi t) => Bi('${place.en} by ${t.en}', '${place.ar} قبل ${t.ar}');

  /// "Pharmacy", "Fuel station".
  static Bi category(Category c) => switch (c) {
    Category.pharmacy => const Bi('Pharmacy', 'صيدلية'),
    Category.fuel => const Bi('Fuel station', 'محطة وقود'),
    Category.bakery => const Bi('Bakery', 'فرن'),
    Category.cafe => const Bi('Café', 'مقهى'),
    Category.atm => const Bi('ATM', 'صرّاف آلي'),
    Category.supermarket => const Bi('Supermarket', 'سوبرماركت'),
    Category.food => const Bi('Place to eat', 'مطعم'),
  };

  /// "a pharmacy", inside a sentence.
  static Bi aCategory(Category c) {
    final name = category(c);
    return Bi(switch (c) {
      Category.atm => 'an ATM',
      _ => 'a ${name.en.toLowerCase()}',
    }, name.ar);
  }

  /// "pharmacies" / "الصيدليات": plural, and definite in Arabic.
  static Bi categories(Category c) => switch (c) {
    Category.pharmacy => const Bi('pharmacies', 'الصيدليات'),
    Category.fuel => const Bi('fuel stations', 'محطات الوقود'),
    Category.bakery => const Bi('bakeries', 'الأفران'),
    Category.cafe => const Bi('cafés', 'المقاهي'),
    Category.atm => const Bi('ATMs', 'الصرّافات الآلية'),
    Category.supermarket => const Bi('supermarkets', 'محلات السوبرماركت'),
    Category.food => const Bi('places to eat', 'المطاعم'),
  };

  static Bi food(Food f) => switch (f) {
    Food.lebanese => const Bi('Lebanese food', 'طعام لبناني'),
    Food.sandwiches => const Bi('Sandwiches and shawarma', 'سندويش وشاورما'),
    Food.burgers => const Bi('Burgers', 'برغر'),
    Food.pizza => const Bi('Pizza', 'بيتزا'),
    Food.chicken => const Bi('Chicken', 'دجاج'),
    Food.seafood => const Bi('Seafood', 'سمك وثمار البحر'),
    Food.asian => const Bi('Asian food', 'طعام آسيوي'),
  };

  // ── Offers ──────────────────────────────────────────────────────────
  static const navOffers = Bi('Offers', 'العروض');
  static const offersTitle = Bi('Offers', 'العروض');
  static const offersSub = Bi(
    'Near your usual places and drives. The whole list is downloaded, and matching happens '
        'on this phone.',
    'قرب أماكنك ورحلاتك المعتادة. تُنزَّل اللائحة كاملة، والمطابقة تتم على هذا الهاتف.',
  );
  static const offersSample = Bi(
    'Sample offers for testing, not real deals.',
    'عروض تجريبية للاختبار، وليست عروضًا حقيقية.',
  );
  static const offersOffTitle = Bi('Offers are off', 'العروض متوقفة');
  static const offersOffBody = Bi(
    'Turn on “Download offers and places” to get the list. It sends nothing about you.',
    'فعّل «تنزيل العروض والأماكن» لتحصل على اللائحة. لا يُرسل ذلك أي شيء عنك.',
  );
  static const turnOn = Bi('Turn on', 'تفعيل');
  static Bi offersOnWay(Bi place, Duration added) => Bi(
    'On your way to ${place.en} · adds about ${duration(added).en}',
    'على طريقك إلى ${place.ar} · يضيف نحو ${duration(added).ar}',
  );
  static Bi offersNear(Bi place) => Bi('Near ${place.en}', 'قرب ${place.ar}');
  static const forStudents = Bi('Students', 'للطلاب');
  static const forEveryone = Bi('Everyone', 'للجميع');
  static const verified = Bi('Verified', 'موثّق');
  static const notVerified = Bi('Not verified yet', 'غير موثّق بعد');
  static Bi until(String date) => Bi('until $date', 'حتى $date');
  static Bi offersElsewhere(int n) => Bi(
    n == 1 ? 'One more elsewhere in Lebanon.' : '$n more elsewhere in Lebanon.',
    'عروض أخرى في أماكن أخرى من لبنان: $n.',
  );

  // ── Privacy: the SawAI server ───────────────────────────────────────
  static const askOnlineTitle = Bi('Understand questions online', 'فهم الأسئلة عبر الإنترنت');
  static const askOnlineSub = Bi(
    'Sends your question with place names, times and amounts taken out. The answer is still worked '
        'out on this phone.',
    'يُرسل سؤالك بعد حذف أسماء الأماكن والأوقات والمبالغ منه. وتبقى الإجابة محسوبة على هذا الهاتف.',
  );
  static const downloadsTitle = Bi('Download offers and places', 'تنزيل العروض والأماكن');
  static const downloadsSub = Bi(
    'Downloads the lists for all of Lebanon. Sends nothing about you.',
    'يُنزّل اللوائح لكل لبنان، ولا يُرسل أي شيء عنك.',
  );
  static const noServer = Bi(
    'This build has no SawAI server set, so these stay off.',
    'لم يُحدَّد خادم SawAI في هذه النسخة، لذا يبقى هذان متوقفين.',
  );
  static const serviceAsk = Bi('SawAI server · question', 'خادم SawAI · سؤال');
  static const serviceList = Bi('SawAI server · list', 'خادم SawAI · لائحة');
  static const offersList = Bi('offers', 'العروض');
  static Bi sentNothing(Bi list) => Bi(
    'sent nothing about you · downloaded ${list.en}',
    'لم يُرسل شيء عنك · نُزّلت لائحة ${list.ar}',
  );

  /// "1 visit", "3 visits".
  /// Keeps text of the other direction (an English question in an Arabic
  /// line, coordinates) in one piece and in its own order.
  static String iso(String s) => '\u2068$s\u2069';

  static String _en(int n, String noun) => n == 1 ? '1 $noun' : '$n ${noun}s';

  /// Arabic counted nouns: 1 and 2 have their own forms, 3–10 take the
  /// plural, 11 and up the singular.
  static String _ar(int n, String one, String two, String few, String many) => switch (n) {
    1 => one,
    2 => two,
    0 || (>= 3 && <= 10) => '$n $few',
    _ => '$n $many',
  };

  // Foreground-service notification (shown while recording).
  static const notifTitle = Bi('SawAI is recording your trips', 'يسجّل SawAI رحلاتك');
  static const notifMoving = Bi('Moving · stays on this phone', 'في حركة · يبقى على هذا الهاتف');
  static const notifStill = Bi('At a stop · stays on this phone', 'في توقف · يبقى على هذا الهاتف');
  static const notifPausedTitle = Bi('Recording is paused', 'التسجيل متوقف مؤقتًا');
  static const notifLocationOff = Bi(
    'It continues when location is back on',
    'يتابع عند تشغيل خدمة الموقع',
  );
  static const notifLocationUnsure = Bi(
    'Your phone’s location can’t be right. It continues when it is.',
    'موقع هاتفك غير صحيح الآن. يتابع التسجيل حين يصبح صحيحًا.',
  );
}
