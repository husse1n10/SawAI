import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../l10n/strings.dart';
import '../theme/app_theme.dart';
import '../trips/logger_repo.dart';
import '../trips/logger_service.dart';
import 'ask_screen.dart';
import 'directions.dart';
import 'driving_screen.dart';
import 'home_screen.dart';
import 'learned_screen.dart';
import 'offers_screen.dart';
import 'parts.dart';
import 'privacy_screen.dart';

/// The five tabs, and the recording state they share.
///
/// The shell listens to the recording service and bumps [Live.version]
/// whenever data may have changed; each tab reloads its own data then.
class AppShell extends StatefulWidget {
  const AppShell({
    super.key,
    required this.repo,
    required this.onToggleLanguage,
    this.initialProblem,
  });

  final LoggerRepo repo;
  final VoidCallback onToggleLanguage;

  /// Why recording didn't start at the end of the first run, if it didn't.
  final StartProblem? initialProblem;

  @override
  State<AppShell> createState() => _AppShellState();
}

class _AppShellState extends State<AppShell> with WidgetsBindingObserver {
  int _tab = 0;
  late Live _live = Live(problem: widget.initialProblem);
  Timer? _tick;
  DateTime _lastRefresh = DateTime(0);

  /// The driving screen, over everything else, while somebody drives.
  Route<void>? _driving;

  /// The drive for which they said that they aren't the one driving.
  DateTime? _notDriving;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    widget.repo.listen(_onData);
    _refresh();
    _startIfAsked();
    WidgetsBinding.instance.addPostFrameCallback((_) => _directionsIfAsked());
    // Keeps "still here", the next drive and the quiet reason current.
    _tick = Timer.periodic(const Duration(seconds: 30), (_) => _refresh());
  }

  @override
  void dispose() {
    _tick?.cancel();
    widget.repo.unlisten(_onData);
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed) return;
    _refresh();
    _startIfAsked();
    _directionsIfAsked();
  }

  void _onData(Object data) {
    if (data is! Map) return;
    final s = data[LoggerMsg.state];
    if (s is String && s != _live.state && mounted) {
      final problem = _locationProblem(s);
      _set(state: s, problem: problem, clear: problem == null);
    }
    // A suggestion was made or answered from the notification.
    if (data.containsKey(LoggerMsg.suggestion)) {
      _refresh();
      return;
    }
    // A fix arrives every 10 s while moving; reload at most every 5 s.
    if (DateTime.now().difference(_lastRefresh) > const Duration(seconds: 5)) _refresh();
  }

  /// What keeps a running recording from recording anything.
  static StartProblem? _locationProblem(String state) => switch (state) {
    LoggerMsg.locationOff => StartProblem.locationOff,
    LoggerMsg.locationUnsure => StartProblem.locationUnsure,
    _ => null,
  };

  void _set({bool? running, String? state, bool? busy, StartProblem? problem, bool clear = false}) {
    setState(
      () => _live = Live(
        running: running ?? _live.running,
        state: state ?? _live.state,
        busy: busy ?? _live.busy,
        problem: clear ? null : problem ?? _live.problem,
        version: _live.version + 1,
      ),
    );
  }

  Future<void> _refresh() async {
    _lastRefresh = DateTime.now();
    final running = await widget.repo.isRunning();
    if (!mounted) return;
    // While recording, only a problem with the location is left.
    _set(running: running, clear: running && _locationProblem(_live.state) == null);
    final since = await widget.repo.drivingSince();
    if (mounted) _showDriving(since);
  }

  /// Puts the driving screen up or takes it down. It covers whatever was open,
  /// which is still there afterwards.
  void _showDriving(DateTime? since) {
    final show = since != null && since != _notDriving;
    if (show == (_driving != null)) return;
    final navigator = Navigator.of(context);
    if (_driving case final route?) {
      _driving = null;
      navigator.removeRoute(route);
      return;
    }
    FocusManager.instance.primaryFocus?.unfocus();
    final route = _driving = PageRouteBuilder<void>(
      pageBuilder: (_, _, _) => DrivingScreen(
        repo: widget.repo,
        onNotDriving: () {
          _notDriving = since;
          _showDriving(since);
        },
      ),
      transitionsBuilder: (_, animation, _, child) =>
          FadeTransition(opacity: animation, child: child),
    );
    navigator.push(route);
  }

  /// Opened from "Directions" on the notification of an added stop.
  Future<void> _directionsIfAsked() async {
    if (!await widget.repo.takeDirectionsRequest()) return;
    final added = (await widget.repo.homeView()).added;
    if (added != null && mounted) await openDirections(context, widget.repo, added.at);
  }

  /// Opened from the "SawAI isn't recording" reminder: start again.
  Future<void> _startIfAsked() async {
    if (!await widget.repo.takeStartRequest()) return;
    final running = await widget.repo.isRunning();
    if (!mounted || running) return;
    await _toggle();
  }

  Future<void> _toggle() async {
    if (_live.busy) return;
    _set(busy: true);
    StartProblem? problem;
    if (_live.running) {
      await widget.repo.stop();
    } else {
      problem = switch (await widget.repo.start(arabic: context.isAr)) {
        StartResult.ok => null,
        StartResult.locationOff => StartProblem.locationOff,
        StartResult.denied => StartProblem.denied,
        StartResult.failed => StartProblem.failed,
      };
    }
    final running = await widget.repo.isRunning();
    if (!mounted) return;
    _set(
      running: running,
      busy: false,
      state: running ? null : 'waiting',
      problem: problem,
      clear: problem == null,
    );
  }

  Future<void> _fix() => _live.problem == StartProblem.locationOff
      ? widget.repo.openLocationSettings()
      : widget.repo.openAppSettings();

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.bg,
      body: IndexedStack(
        index: _tab,
        children: [
          HomeScreen(
            repo: widget.repo,
            live: _live,
            onToggle: _toggle,
            onFix: _fix,
            onChanged: _refresh,
            onToggleLanguage: widget.onToggleLanguage,
          ),
          LearnedScreen(repo: widget.repo, version: _live.version, onChanged: _refresh),
          AskScreen(repo: widget.repo),
          OffersScreen(repo: widget.repo, version: _live.version, onChanged: _refresh),
          PrivacyScreen(
            repo: widget.repo,
            live: _live,
            onToggle: _toggle,
            onFix: _fix,
            onChanged: _refresh,
          ),
        ],
      ),
      bottomNavigationBar: _TabBar(index: _tab, onTap: (i) => setState(() => _tab = i)),
    );
  }
}

class _TabBar extends StatelessWidget {
  const _TabBar({required this.index, required this.onTap});

  final int index;
  final ValueChanged<int> onTap;

  @override
  Widget build(BuildContext context) {
    final bottom = MediaQuery.paddingOf(context).bottom;
    Widget item(int i, IconData icon, IconData selected, Bi label) => Expanded(
      child: _TabItem(
        icon: index == i ? selected : icon,
        label: context.tr(label),
        selected: index == i,
        onTap: () => onTap(i),
      ),
    );
    return Container(
      decoration: const BoxDecoration(
        color: AppColors.card,
        border: Border(top: BorderSide(color: AppColors.line, width: 0.8)),
      ),
      padding: EdgeInsets.only(bottom: bottom),
      // The bar keeps its height: with very large text only the labels stop
      // growing, as in Android's own bars.
      child: MediaQuery.withClampedTextScaling(
        maxScaleFactor: 1.3,
        child: SizedBox(
          height: 56,
          child: Row(
            children: [
              // Outline when idle, filled when selected.
              item(0, AppIcons.tabHome, AppIcons.tabHomeFill, S.navHome),
              item(1, AppIcons.learned, AppIcons.learnedFill, S.navLearned),
              item(2, AppIcons.ask, AppIcons.askFill, S.navAsk),
              item(3, AppIcons.offer, AppIcons.offerFill, S.navOffers),
              item(4, AppIcons.privacy, AppIcons.privacyFill, S.navPrivacy),
            ],
          ),
        ),
      ),
    );
  }
}

class _TabItem extends StatelessWidget {
  const _TabItem({
    required this.icon,
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final color = selected ? AppColors.ink : const Color(0xFF9A9A9A);
    return Semantics(
      selected: selected,
      button: true,
      label: label,
      child: InkResponse(
        onTap: onTap,
        radius: 32,
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(icon, color: color, size: 26),
            const SizedBox(height: 3),
            Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: AppText.of(context, 10.5, weight: FontWeight.w500, color: color, height: 1.15),
            ),
          ],
        ),
      ),
    );
  }
}
