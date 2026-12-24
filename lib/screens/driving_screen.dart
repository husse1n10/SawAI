import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../ask/answer.dart' show clockOf, suggestedStop;
import '../home/views.dart';
import '../l10n/strings.dart';
import '../learn/places.dart';
import '../theme/app_theme.dart';
import '../trips/logger_repo.dart';
import '../widgets/buttons.dart';
import '../widgets/common.dart';

/// What the app shows while somebody drives: the time left and the stop they
/// added, large, on a dark screen. Nothing to type, scroll or answer; that
/// comes back when they park, or for somebody who isn't the one driving.
class DrivingScreen extends StatefulWidget {
  const DrivingScreen({super.key, required this.repo, required this.onNotDriving});

  final LoggerRepo repo;
  final VoidCallback onNotDriving;

  @override
  State<DrivingScreen> createState() => _DrivingScreenState();
}

class _DrivingScreenState extends State<DrivingScreen> {
  HomeView _v = HomeView.empty;
  Timer? _tick;

  @override
  void initState() {
    super.initState();
    _load();
    _tick = Timer.periodic(const Duration(seconds: 30), (_) => _load());
  }

  @override
  void dispose() {
    _tick?.cancel();
    super.dispose();
  }

  Future<void> _load() async {
    final v = await widget.repo.homeView();
    if (mounted) setState(() => _v = v);
  }

  /// The time left, then where to and by when.
  (Bi, List<Bi>) _lines() {
    final l = _v.learned;
    if (_v.added case final added?) {
      final s = added.suggestion;
      final home = l.kindOf(s.dest) == PlaceKind.home;
      return (
        S.yourStop(suggestedStop(s.stop, s.shop, l)),
        [S.withThisStop(home ? null : l.label(s.dest), clockOf(s.promised))],
      );
    }
    final now = _v.now, drive = now.drive;
    final to = drive?.to, arrive = drive?.arriveAt;
    if (to == null || arrive == null) return (S.onTheMove, const []);
    final left = arrive.difference(DateTime.now());
    final spare = now.spare(to, arrive) ?? now.classSpare(to, arrive);
    final forClass = now.spare(to, arrive) == null;
    return (
      left.isNegative ? S.arrivingSoon : S.timeLeft(left),
      [
        S.probablyTo(l.label(to), clockOf(arrive)),
        if (spare != null)
          spare.isNegative
              ? (forClass ? S.afterClassStarts(-spare) : S.afterGoal(-spare))
              : (forClass ? S.beforeClass(spare) : S.beforeGoal(spare)),
      ],
    );
  }

  Future<void> _speak() async {
    final (head, lines) = _lines();
    final text = [head, ...lines].map(context.tr).join('. ');
    final ok = await widget.repo.speak(text, arabic: context.isAr);
    if (!ok && mounted) showAppSnack(context, context.tr(S.noVoice));
  }

  @override
  Widget build(BuildContext context) {
    final (head, lines) = _lines();
    const soft = Color(0xFFBDBDBD);
    return PopScope(
      canPop: false,
      // Back leaves the app, as it does from Home.
      onPopInvokedWithResult: (popped, _) {
        if (!popped) SystemNavigator.pop();
      },
      child: AnnotatedRegion<SystemUiOverlayStyle>(
        value: SystemUiOverlayStyle.light,
        child: Scaffold(
          backgroundColor: AppColors.ink,
          body: SafeArea(
            child: LayoutBuilder(
              // Scrolls only when the phone's text size leaves no room.
              builder: (context, box) => SingleChildScrollView(
                padding: const EdgeInsets.all(Gap.xxl),
                child: ConstrainedBox(
                  constraints: BoxConstraints(minHeight: box.maxHeight - 2 * Gap.xxl),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const SizedBox(height: Gap.xxl),
                          Text(
                            context.tr(head),
                            style: AppText.of(
                              context,
                              40,
                              weight: FontWeight.w700,
                              color: Colors.white,
                              letterSpacing: -0.8,
                              height: 1.15,
                            ),
                          ),
                          for (final line in lines) ...[
                            const SizedBox(height: Gap.m),
                            Text(
                              context.tr(line),
                              style: AppText.of(context, 22, color: Colors.white, height: 1.35),
                            ),
                          ],
                        ],
                      ),
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          const SizedBox(height: Gap.xxl),
                          SolidButton(
                            label: context.tr(S.readAloud),
                            icon: AppIcons.speaker,
                            color: Colors.white,
                            foreground: AppColors.ink,
                            height: Tap.driving,
                            fontSize: 18,
                            onPressed: _speak,
                          ),
                          const SizedBox(height: Gap.xl),
                          Text(
                            context.tr(S.drivingNote),
                            textAlign: TextAlign.center,
                            style: AppText.of(context, 15, color: soft, height: 1.4),
                          ),
                          Center(
                            child: LinkButton(
                              label: context.tr(S.notDriving),
                              color: Colors.white,
                              onPressed: widget.onNotDriving,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
