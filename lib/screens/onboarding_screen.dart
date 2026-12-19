import 'package:material_ui/material_ui.dart';

import '../l10n/strings.dart';
import '../theme/app_theme.dart';
import '../trips/logger_repo.dart';
import '../widgets/buttons.dart';
import '../widgets/common.dart';
import 'parts.dart';

/// First run: what SawAI does, what happens to the data, then the
/// permissions and the first recording.
class OnboardingScreen extends StatefulWidget {
  const OnboardingScreen({
    super.key,
    required this.repo,
    required this.onDone,
    required this.onToggleLanguage,
  });

  final LoggerRepo repo;

  /// Called once, with the reason recording couldn't start if it didn't.
  /// Null after "Not now" too: Home then shows recording as off.
  final ValueChanged<StartProblem?> onDone;
  final VoidCallback onToggleLanguage;

  @override
  State<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _OnboardingScreenState extends State<OnboardingScreen> {
  int _page = 0;
  bool _busy = false;

  Future<void> _finish({required bool start}) async {
    if (_busy) return;
    setState(() => _busy = true);
    StartProblem? problem;
    if (start) {
      problem = switch (await widget.repo.start(arabic: context.isAr)) {
        StartResult.ok => null,
        StartResult.locationOff => StartProblem.locationOff,
        StartResult.denied => StartProblem.denied,
        StartResult.failed => StartProblem.failed,
      };
    }
    await widget.repo.setOnboarded();
    widget.onDone(problem);
  }

  @override
  Widget build(BuildContext context) {
    final page = switch (_page) {
      0 => const _Welcome(),
      1 => _Points(title: S.obHowTitle, points: S.obHow),
      2 => _Points(title: S.obDataTitle, points: S.obData),
      _ => const _Permissions(),
    };
    return Scaffold(
      backgroundColor: AppColors.bg,
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(Gap.page, Gap.s, Gap.page, Gap.l),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SizedBox(
                height: 48,
                child: Row(
                  children: [
                    if (_page > 0)
                      Transform.translate(
                        offset: Offset(context.isRtl ? 12 : -12, 0),
                        child: CircleIconButton(
                          icon: AppIcons.back,
                          iconSize: 19,
                          tooltip: context.tr(S.back),
                          background: Colors.transparent,
                          onPressed: () => setState(() => _page--),
                        ),
                      ),
                    const Spacer(),
                    LinkButton(
                      label: context.isAr ? 'English' : 'عربي',
                      onPressed: widget.onToggleLanguage,
                    ),
                  ],
                ),
              ),
              Expanded(child: SingleChildScrollView(child: page)),
              const SizedBox(height: Gap.m),
              if (_page < 3)
                SolidButton(
                  label: context.tr(_page == 0 ? S.getStarted : S.next),
                  onPressed: () => setState(() => _page++),
                )
              else ...[
                SolidButton(
                  label: context.tr(S.startRecording),
                  icon: AppIcons.navigation,
                  onPressed: _busy ? null : () => _finish(start: true),
                ),
                const SizedBox(height: Gap.s),
                SoftButton(
                  label: context.tr(S.notNow),
                  onPressed: _busy ? null : () => _finish(start: false),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _Welcome extends StatelessWidget {
  const _Welcome();

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SizedBox(height: Gap.xxl * 2),
        const SawLogo(height: 34),
        const SizedBox(height: Gap.xl),
        Text(context.tr(S.welcomeTagline), style: context.tDisplay),
        const SizedBox(height: Gap.m),
        Text(
          context.tr(S.welcomeSub),
          style: AppText.of(context, 17, color: AppColors.ink2, height: 1.4),
        ),
      ],
    );
  }
}

class _Points extends StatelessWidget {
  const _Points({required this.title, required this.points});

  final Bi title;
  final List<(Bi, Bi)> points;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SizedBox(height: Gap.xl),
        Text(context.tr(title), style: context.tH1),
        const SizedBox(height: Gap.xl),
        for (final (head, body) in points) _Point(head: context.tr(head), body: context.tr(body)),
      ],
    );
  }
}

class _Point extends StatelessWidget {
  const _Point({required this.head, required this.body, this.tag});

  final String head;
  final String body;

  /// "Required" / "Recommended", in plain text after the title.
  final String? tag;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: Gap.l),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text.rich(
            TextSpan(
              children: [
                TextSpan(text: head),
                if (tag != null)
                  TextSpan(
                    text: ' · $tag',
                    style: AppText.of(context, 15, color: AppColors.ink2),
                  ),
              ],
            ),
            style: AppText.of(context, 17, weight: FontWeight.w600, height: 1.3),
          ),
          const SizedBox(height: 4),
          Text(body, style: context.tBody),
        ],
      ),
    );
  }
}

class _Permissions extends StatelessWidget {
  const _Permissions();

  @override
  Widget build(BuildContext context) {
    final required = context.tr(S.required);
    final recommended = context.tr(S.recommended);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SizedBox(height: Gap.xl),
        Text(context.tr(S.obPermTitle), style: context.tH1),
        const SizedBox(height: Gap.xs),
        Text(context.tr(S.obPermSub), style: AppText.of(context, 15, color: AppColors.ink2)),
        const SizedBox(height: Gap.xl),
        _Point(
          head: context.tr(S.permLocation),
          tag: required,
          body: context.tr(S.permLocationWhy),
        ),
        _Point(
          head: context.tr(S.permNotifications),
          tag: recommended,
          body: context.tr(S.permNotificationsWhy),
        ),
        _Point(
          head: context.tr(S.permBattery),
          tag: recommended,
          body: context.tr(S.permBatteryWhy),
        ),
      ],
    );
  }
}
