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
    return Bi('$h${nb}h$nb$m${nb}min', '$h$nbس$nb$m$nbد');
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
    'This removes every recorded location, stop and drive from this phone. It can’t be undone.',
    'يحذف هذا كل المواقع والتوقفات والرحلات المسجّلة من هذا الهاتف. لا يمكن التراجع عن ذلك.',
  );
  static const deleted = Bi('Trip data deleted', 'تم حذف بيانات الرحلات');
  static const storedHere = Bi(
    'Everything is stored encrypted on this phone. Nothing is uploaded, unless you turn on '
        'online maps in Drive times.',
    'كل شيء محفوظ مشفّرًا على هذا الهاتف. لا يُرفع أي شيء، إلا إذا فعّلت الخرائط على الإنترنت '
        'في مدة القيادة.',
  );
  static const needLocation = Bi(
    'SawAI needs location access to record trips. You can allow it in Settings.',
    'يحتاج SawAI إلى الوصول إلى الموقع لتسجيل الرحلات. يمكنك السماح بذلك من الإعدادات.',
  );
  static const locationOff = Bi(
    'Location is turned off on this phone. Turn it on to record trips.',
    'خدمة الموقع متوقفة على هذا الهاتف. شغّلها لتسجيل الرحلات.',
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

  static Bi suggestWhy(Bi days, Duration? extra, Bi leave) {
    final usual = Bi('A usual stop: ${days.en}.', 'توقف معتاد: ${days.ar}.');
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
  static const dontSuggest = Bi('Don’t suggest this place', 'عدم اقتراح هذا المكان');
  static Bi stopAdded(Bi time) =>
      Bi('Stop added. Arriving by ${time.en}.', 'أُضيف التوقف. الوصول قبل ${time.ar}.');
  static const wontSuggest = Bi(
    'SawAI won’t suggest this place again.',
    'لن يقترح SawAI هذا المكان مجددًا.',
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
  static const howItDecides = Bi('How SawAI decides', 'كيف يقرّر SawAI');
  static const rules = [
    Bi(
      'You usually leave here at about this time on this day.',
      'تغادر عادةً من هنا في مثل هذا الوقت في هذا اليوم.',
    ),
    Bi(
      'You usually make a short stop on this way on this day.',
      'تتوقف عادةً توقفًا قصيرًا على هذا الطريق في هذا اليوم.',
    ),
    Bi(
      'Both drives have a known time, plus room for their usual error.',
      'لكلتا الرحلتين مدة معروفة، مع هامش لخطئها المعتاد.',
    ),
    Bi('With the stop, you still arrive before your goal.', 'مع التوقف، تصل قبل هدفك.'),
  ];
  static const otherwiseQuiet = Bi('Otherwise it says nothing.', 'وإلا فلا يقول شيئًا.');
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

  /// "1 visit", "3 visits".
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
}
