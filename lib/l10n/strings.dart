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

  /// "1 h 10 min" / "1 س 10 د".
  static Bi duration(Duration d) {
    final minutes = d.inMinutes;
    final h = minutes ~/ 60;
    final m = minutes % 60;
    if (h == 0) return Bi('$m min', '$m د');
    return Bi('$h h $m min', '$h س $m د');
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

  // Foreground-service notification (shown while recording).
  static const notifTitle = Bi('SawAI is recording your trips', 'يسجّل SawAI رحلاتك');
  static const notifMoving = Bi('Moving · stays on this phone', 'في حركة · يبقى على هذا الهاتف');
  static const notifStill = Bi('At a stop · stays on this phone', 'في توقف · يبقى على هذا الهاتف');
}
