import 'package:material_ui/material_ui.dart';

import '../theme/app_theme.dart';
import '../widgets/logo_morph.dart';

/// Opening animation: the SawAI wordmark folds into the app icon, then
/// [onDone] is called. A tap skips it. With the phone's "remove animations"
/// setting on, it calls [onDone] straight away.
///
/// One controller drives the whole thing (wordmark held, morph, icon held),
/// with no timers, so tests can play through it with pumpAndSettle.
class SplashScreen extends StatefulWidget {
  const SplashScreen({super.key, required this.onDone});

  final VoidCallback onDone;

  /// Wordmark held 0.3 s, morph 2 s, icon held 0.45 s.
  static const _lead = 300, _tail = 450;
  static final _morph = LogoMorphPainter.duration.inMilliseconds;
  static final duration = Duration(milliseconds: _lead + _morph + _tail);

  @override
  State<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends State<SplashScreen> with SingleTickerProviderStateMixin {
  late final AnimationController _controller =
      AnimationController(vsync: this, duration: SplashScreen.duration)
        ..addStatusListener((status) {
          if (status == AnimationStatus.completed) _finish();
        });

  /// The morph's own 0 → 1, inside the held start and end.
  late final Animation<double> _morph = _controller.drive(
    CurveTween(
      curve: Interval(
        SplashScreen._lead / SplashScreen.duration.inMilliseconds,
        (SplashScreen._lead + SplashScreen._morph) / SplashScreen.duration.inMilliseconds,
      ),
    ),
  );

  bool _started = false, _done = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    if (MediaQuery.disableAnimationsOf(context)) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _finish());
    } else {
      _controller.forward();
    }
  }

  void _finish() {
    if (_done || !mounted) return;
    _done = true;
    widget.onDone();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ColoredBox(
      color: AppColors.card,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: _finish,
        child: Semantics(
          label: 'SawAI',
          image: true,
          child: SizedBox.expand(child: CustomPaint(painter: LogoMorphPainter(_morph))),
        ),
      ),
    );
  }
}
