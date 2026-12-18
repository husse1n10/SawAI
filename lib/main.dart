import 'package:flutter_foreground_task/flutter_foreground_task.dart';
import 'package:material_ui/material_ui.dart';

import 'screens/logger_screen.dart';
import 'theme/app_theme.dart';
import 'trips/logger_repo.dart';
import 'trips/logger_service.dart';

/// SawAI. Milestone 1: the trip logger, which records real trips on this
/// phone so routines can be learned from them later.
void main() {
  WidgetsFlutterBinding.ensureInitialized();
  FlutterForegroundTask.initCommunicationPort();
  LoggerControl.init();
  runApp(SawApp(repo: LoggerRepo()));
}

class SawApp extends StatefulWidget {
  const SawApp({super.key, required this.repo, this.initialLocale});

  final LoggerRepo repo;

  /// Null follows the phone's language (Arabic if it's Arabic, else English).
  final Locale? initialLocale;

  @override
  State<SawApp> createState() => _SawAppState();
}

class _SawAppState extends State<SawApp> {
  late Locale? _locale = widget.initialLocale;

  @override
  void initState() {
    super.initState();
    if (_locale == null) _restoreLanguage();
  }

  Future<void> _restoreLanguage() async {
    final saved = await FlutterForegroundTask.getData<String>(key: LoggerMsg.langKey);
    if (saved != null && mounted) setState(() => _locale = Locale(saved));
  }

  void _toggleLanguage() {
    final arabic = _current.languageCode != 'ar';
    setState(() => _locale = Locale(arabic ? 'ar' : 'en'));
    FlutterForegroundTask.saveData(key: LoggerMsg.langKey, value: arabic ? 'ar' : 'en');
  }

  Locale get _current {
    if (_locale != null) return _locale!;
    final device = WidgetsBinding.instance.platformDispatcher.locale;
    return Locale(device.languageCode == 'ar' ? 'ar' : 'en');
  }

  @override
  Widget build(BuildContext context) {
    final locale = _current;
    return MaterialApp(
      title: 'SawAI',
      debugShowCheckedModeBanner: false,
      locale: locale,
      supportedLocales: const [Locale('en'), Locale('ar')],
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      theme: AppTheme.build(arabic: locale.languageCode == 'ar'),
      home: LoggerScreen(repo: widget.repo, onToggleLanguage: _toggleLanguage),
    );
  }
}
