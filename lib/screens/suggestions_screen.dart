import 'package:material_ui/material_ui.dart';

import '../ask/answer.dart' show suggestedStop;
import '../l10n/strings.dart';
import '../learn/shop_habits.dart';
import '../suggest/engine.dart';
import '../suggest/record.dart';
import '../suggest/views.dart';
import '../theme/app_theme.dart';
import '../trips/logger_repo.dart';
import '../widgets/common.dart';

/// When SawAI speaks and why: the goal, the rules, how the rules did on
/// the recorded days, recent suggestions, and places turned off.
class SuggestionsScreen extends StatefulWidget {
  const SuggestionsScreen({super.key, required this.repo});

  final LoggerRepo repo;

  @override
  State<SuggestionsScreen> createState() => _SuggestionsScreenState();
}

class _SuggestionsScreenState extends State<SuggestionsScreen> {
  SuggestionsView? _view;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final v = await widget.repo.suggestionsView();
    if (mounted) setState(() => _view = v);
  }

  Future<void> _pickGoal(int? current) async {
    final c = current ?? 18 * 60;
    final picked = await showTimePicker(
      context: context,
      initialTime: TimeOfDay(hour: c ~/ 60, minute: c % 60),
    );
    if (picked == null) return;
    await widget.repo.setHomeBy(picked.hour * 60 + picked.minute);
    await _load();
  }

  Future<void> _clearGoal() async {
    await widget.repo.setHomeBy(null);
    await _load();
  }

  /// [stop]: a place, or a kind of shop.
  Future<void> _allow(int stop) async {
    await widget.repo.allowSuggestions(stop);
    await _load();
  }

  @override
  Widget build(BuildContext context) {
    final v = _view;
    return Scaffold(
      backgroundColor: AppColors.bg,
      body: SafeArea(
        child: v == null
            ? const SizedBox.shrink()
            : ListView(
                padding: const EdgeInsets.only(bottom: Gap.xxl),
                children: [
                  PageHeader(
                    title: context.tr(S.suggestions),
                    large: true,
                    subtitle: Padding(
                      padding: const EdgeInsets.only(top: Gap.xs),
                      child: Text(
                        context.tr(S.suggestionsSub),
                        style: AppText.of(context, 15, color: AppColors.ink2),
                      ),
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: Gap.page),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        const SizedBox(height: Gap.l),
                        _goal(context, v),
                        const SizedBox(height: Gap.xxl),
                        SectionLabel(context.tr(S.howItDecides)),
                        _rules(context),
                        const SizedBox(height: Gap.xxl),
                        SectionLabel(context.tr(S.onRecordedDays)),
                        _replay(context, v),
                        if (v.recent.isNotEmpty) ...[
                          const SizedBox(height: Gap.xxl),
                          SectionLabel(context.tr(S.recent)),
                          ListGroup(
                            children: [
                              for (final s in v.recent.take(10)) _RecentRow(s: s, view: v),
                            ],
                          ),
                        ],
                        if (v.kindsOff.isNotEmpty ||
                            v.learned.places.values.any((p) => p.noSuggest)) ...[
                          const SizedBox(height: Gap.xxl),
                          SectionLabel(context.tr(S.notSuggested)),
                          ListGroup(
                            children: [
                              for (final kind in v.kindsOff)
                                ListRow(
                                  title: context.tr(S.category(kind)),
                                  subtitle: context.tr(S.allowAgain),
                                  onTap: () => _allow(anyShop(kind)),
                                  chevron: false,
                                ),
                              for (final p in v.learned.placesByVisits)
                                if (p.noSuggest)
                                  ListRow(
                                    title: context.tr(v.learned.label(p.id)),
                                    subtitle: context.tr(S.allowAgain),
                                    onTap: () => _allow(p.id),
                                    chevron: false,
                                  ),
                            ],
                          ),
                        ],
                        const SizedBox(height: Gap.m),
                        Text(context.tr(S.suggestionsFoot), style: context.tSmall),
                      ],
                    ),
                  ),
                ],
              ),
      ),
    );
  }

  Widget _goal(BuildContext context, SuggestionsView v) {
    final goal = v.homeBy;
    return ListGroup(
      children: [
        ListRow(
          title: context.tr(S.homeBy),
          subtitle: context.tr(S.homeByHelp),
          trailing: Text(
            goal == null ? context.tr(S.noGoal) : clockWithPeriod(context, goal),
            style: AppText.of(context, 16, color: AppColors.ink2),
          ),
          chevron: true,
          onTap: () => _pickGoal(goal),
        ),
        if (goal != null)
          ListRow(title: context.tr(S.removeGoal), onTap: _clearGoal, chevron: false),
      ],
    );
  }

  Widget _rules(BuildContext context) {
    final style = AppText.of(context, 15, height: 1.4);
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final (i, rule) in S.rules.indexed) ...[
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SizedBox(
                  width: 22,
                  child: Text('${i + 1}', style: style.copyWith(color: AppColors.ink2)),
                ),
                Expanded(child: Text(context.tr(rule), style: style)),
              ],
            ),
            const SizedBox(height: Gap.s),
          ],
          Text(context.tr(S.otherwiseQuiet), style: context.tSmall),
        ],
      ),
    );
  }

  Widget _replay(BuildContext context, SuggestionsView v) {
    final r = v.replay;
    final unsure = r.quiet[QuietReason.unsure] ?? 0;
    final late = (r.quiet[QuietReason.wouldBeLate] ?? 0) + (r.quiet[QuietReason.lateForClass] ?? 0);
    final lowNeed = r.quiet[QuietReason.lowNeed] ?? 0;
    final error = r.typicalArrivalError;
    final lines = [
      context.tr(S.replayed(r.days, r.cases.length)),
      if (r.cases.isEmpty)
        context.tr(S.noSuggestionsYet)
      else
        context.tr(S.replayKept(r.stopped, r.kept)),
      if (error != null) context.tr(S.replayError(error)),
      if (r.held.isNotEmpty) context.tr(S.replayHeld(r.held.length)),
      if (lowNeed > 0) context.tr(S.quietLowNeed(lowNeed)),
      if (unsure > 0) context.tr(S.quietUnsure(unsure)),
      if (late > 0) context.tr(S.quietLate(late)),
    ];
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final (i, line) in lines.indexed) ...[
            if (i > 0) const SizedBox(height: Gap.xs),
            Text(line, style: i == 0 ? AppText.of(context, 16, height: 1.4) : context.tBody),
          ],
        ],
      ),
    );
  }
}

class _RecentRow extends StatelessWidget {
  const _RecentRow({required this.s, required this.view});

  final SuggestionRecord s;
  final SuggestionsView view;

  @override
  Widget build(BuildContext context) {
    final made = s.madeAt;
    final when =
        '${context.tr(S.weekdayShort(made.weekday))} ${made.day}/${made.month} · '
        '${clockWithPeriod(context, made.hour * 60 + made.minute)}';
    final answer = switch (s.response) {
      SuggestionResponse.add => S.added,
      SuggestionResponse.straight => S.wentStraight,
      SuggestionResponse.never => S.turnedOff,
      null => S.noAnswer,
    };
    final facts = [
      context.tr(S.promisedBy(clockBi(s.promised.hour * 60 + s.promised.minute))),
      if (s.held) context.tr(S.heldShort),
      context.tr(answer),
      if (s.useful case final u?) context.tr(u ? S.useful : S.notUseful),
    ];
    return ListRow(
      title: '${context.tr(suggestedStop(s.stop, s.shop, view.learned))} · $when',
      subtitle: facts.join(' · '),
    );
  }
}
