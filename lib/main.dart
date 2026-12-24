import 'dart:async';

import 'package:flutter_foreground_task/flutter_foreground_task.dart';
import 'package:material_ui/material_ui.dart';

import 'privacy/log.dart';
import 'privacy/shared_files.dart';
import 'screens/app_shell.dart';
import 'screens/onboarding_screen.dart';
import 'screens/parts.dart';
import 'screens/splash_screen.dart';
import 'theme/app_theme.dart';
import 'trips/logger_repo.dart';
import 'trips/logger_service.dart';

/// SawAI: records your drives on this phone, learns your routines, and
/// suggests a usual stop only when it still fits the trip.
void main() {
  WidgetsFlutterBinding.ensureInitialized();
  guardLog();
  FlutterForegroundTask.initCommunicationPort();
  LoggerControl.init();
  unawaited(clearShared());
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
      home: _Start(repo: widget.repo, onToggleLanguage: _toggleLanguage),
    );
  }
}

/// The opening animation, then the first-run screens once, then the tabs.
/// The animation covers the database opening; if that takes longer, the icon
/// stays up until it's done.
class _Start extends StatefulWidget {
  const _Start({required this.repo, required this.onToggleLanguage});

  final LoggerRepo repo;
  final VoidCallback onToggleLanguage;

  @override
  State<_Start> createState() => _StartState();
}

class _StartState extends State<_Start> {
  bool? _onboarded;
  StartProblem? _problem;
  bool _splashDone = false;

  @override
  void initState() {
    super.initState();
    widget.repo.onboarded().then((v) {
      if (mounted) setState(() => _onboarded = v);
    });
  }

  @override
  Widget build(BuildContext context) => AnimatedSwitcher(
    duration: const Duration(milliseconds: 320),
    child: _splashDone && _onboarded != null
        ? KeyedSubtree(key: const ValueKey('app'), child: _app())
        : SplashScreen(
            key: const ValueKey('splash'),
            onDone: () => setState(() => _splashDone = true),
          ),
  );

  Widget _app() => _onboarded!
      ? AppShell(
          repo: widget.repo,
          onToggleLanguage: widget.onToggleLanguage,
          initialProblem: _problem,
        )
      : OnboardingScreen(
          repo: widget.repo,
          onToggleLanguage: widget.onToggleLanguage,
          onDone: (p) => setState(() {
            _onboarded = true;
            _problem = p;
          }),
        );
}
