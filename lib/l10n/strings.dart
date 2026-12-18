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
  static const exportSub = Bi('Locations, stops and drives', 'المواقع والتوقفات والرحلات');
  static const deleteAll = Bi('Delete all trip data', 'حذف كل بيانات الرحلات');
  static const deleteConfirmTitle = Bi('Delete all trip data?', 'حذف كل بيانات الرحلات؟');
  static const deleteConfirmBody = Bi(
    'This removes every recorded location, stop and drive from this phone. It can’t be undone.',
    'يحذف هذا كل المواقع والتوقفات والرحلات المسجّلة من هذا الهاتف. لا يمكن التراجع عن ذلك.',
  );
  static const deleted = Bi('Trip data deleted', 'تم حذف بيانات الرحلات');
  static const storedHere = Bi(
    'Everything is stored encrypted on this phone. Nothing is uploaded.',
    'كل شيء محفوظ مشفّرًا على هذا الهاتف. لا يُرفع أي شيء.',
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
